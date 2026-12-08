// Fist of Retribution: Project Zero - online service.
//
//   /ws/<code>?role=host|join   a room: two WebSockets, every message from one is passed to the other.
//                               The game's own netplay runs through it (see relay.go in the engine patch).
//   /api/...                    player names, the ranked queue, results and the leaderboard.
//
// Nothing here knows about the fight itself. Ranked results are reported by the two players; a result counts
// at once when both agree, after a wait when only one reported, and not at all when they disagree.

import { DurableObject } from "cloudflare:workers";

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/ws/")) {
      const code = url.pathname.slice(4);
      if (!/^[A-Za-z0-9-]{4,48}$/.test(code)) return new Response("bad room code", { status: 400 });
      return env.ROOM.get(env.ROOM.idFromName(code)).fetch(request);
    }
    if (url.pathname.startsWith("/api/")) {
      return env.LOBBY.get(env.LOBBY.idFromName("main")).fetch(request);
    }
    return new Response("Fist of Retribution: Project Zero - online service\n");
  },
};

// ---------------------------------------------------------------- a room

export class Room extends DurableObject {
  async fetch(request) {
    const role = new URL(request.url).searchParams.get("role");
    if (role !== "host" && role !== "join") return new Response("role must be host or join", { status: 400 });
    if (request.headers.get("Upgrade") !== "websocket") return new Response("expected a WebSocket", { status: 426 });
    const host = this.ctx.getWebSockets("host")[0];
    const guest = this.ctx.getWebSockets("join")[0];
    if (role === "host" && host) return new Response("room code in use", { status: 409 });
    if (role === "join" && !host) return new Response("no such room", { status: 404 });
    if (role === "join" && guest) return new Response("room is full", { status: 409 });

    const pair = new WebSocketPair();
    this.ctx.acceptWebSocket(pair[1], [role]);
    if (role === "join") {
      host.send("S:paired");
      pair[1].send("S:paired");
    }
    return new Response(null, { status: 101, webSocket: pair[0] });
  }

  other(ws) {
    const mine = this.ctx.getTags(ws)[0];
    return this.ctx.getWebSockets(mine === "host" ? "join" : "host")[0];
  }

  webSocketMessage(ws, message) {
    const to = this.other(ws);
    if (to) to.send(message);
  }

  webSocketClose(ws) {
    this.drop(ws);
  }

  webSocketError(ws) {
    this.drop(ws);
  }

  drop(ws) {
    const to = this.other(ws);
    try { ws.close(1000, "bye"); } catch {}
    if (to) {
      try { to.send("S:left"); to.close(1000, "the other player left"); } catch {}
    }
  }
}

// ---------------------------------------------------------------- names, ranked queue, results, leaderboard

const START_RATING = 1000;
const K = 32;
const QUEUE_FRESH_MS = 8000;      // a waiting player must have polled this recently
const MATCH_OFFER_MS = 30000;     // how long a made match stays on offer to both players
const SINGLE_REPORT_MS = 90000;   // a one-sided result counts after this long
const cleanName = (s) => String(s || "").toUpperCase().replace(/[^A-Z0-9 _]/g, "").trim().slice(0, 10);
const rid = () => crypto.randomUUID().replace(/-/g, "");

export class Lobby extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec(`CREATE TABLE IF NOT EXISTS players (
      id TEXT PRIMARY KEY, key TEXT NOT NULL, name TEXT NOT NULL UNIQUE,
      rating REAL NOT NULL, w INTEGER NOT NULL, l INTEGER NOT NULL, t INTEGER NOT NULL)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS queue (
      id TEXT PRIMARY KEY, t INTEGER NOT NULL, mid TEXT, role TEXT, code TEXT, opp TEXT)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS matches (
      mid TEXT PRIMARY KEY, a TEXT NOT NULL, b TEXT NOT NULL, ra TEXT, rb TEXT, t INTEGER NOT NULL, done INTEGER NOT NULL)`);
  }

  one(q, ...args) {
    const rows = this.sql.exec(q, ...args).toArray();
    return rows.length ? rows[0] : null;
  }

  auth(body) {
    const p = this.one("SELECT * FROM players WHERE id = ?", String(body.id || ""));
    return p && p.key === String(body.key || "") ? p : null;
  }

  pub(p) {
    const rank = this.one("SELECT COUNT(*) AS n FROM players WHERE (w + l) > 0 AND rating > ?", p.rating).n + 1;
    return { name: p.name, rating: Math.round(p.rating), w: p.w, l: p.l, rank: p.w + p.l > 0 ? rank : 0 };
  }

  // count finished matches: both reports in, or one report that has waited long enough
  settle(now) {
    const open = this.sql.exec("SELECT * FROM matches WHERE done = 0").toArray();
    for (const m of open) {
      let winner = null;
      if (m.ra && m.rb) winner = m.ra === m.rb ? m.ra : "void";
      else if ((m.ra || m.rb) && now - m.t > SINGLE_REPORT_MS) winner = m.ra || m.rb;
      else if (now - m.t > 3600000) winner = "void";
      if (!winner) continue;
      if (winner === m.a || winner === m.b) {
        const loser = winner === m.a ? m.b : m.a;
        const pw = this.one("SELECT rating FROM players WHERE id = ?", winner);
        const pl = this.one("SELECT rating FROM players WHERE id = ?", loser);
        if (pw && pl) {
          const gain = K * (1 - 1 / (1 + Math.pow(10, (pl.rating - pw.rating) / 400)));
          this.sql.exec("UPDATE players SET rating = rating + ?, w = w + 1, t = ? WHERE id = ?", gain, now, winner);
          this.sql.exec("UPDATE players SET rating = rating - ?, l = l + 1, t = ? WHERE id = ?", gain, now, loser);
        }
      }
      this.sql.exec("UPDATE matches SET done = 1 WHERE mid = ?", m.mid);
    }
    this.sql.exec("DELETE FROM matches WHERE done = 1 AND t < ?", now - 86400000);
  }

  async fetch(request) {
    const url = new URL(request.url);
    const path = url.pathname.slice(5);
    const now = Date.now();
    let body = {};
    if (request.method === "POST") {
      try { body = await request.json(); } catch { return json({ error: "bad request" }, 400); }
    }

    if (path === "leaderboard") {
      this.settle(now);
      const top = this.sql
        .exec("SELECT name, rating, w, l FROM players WHERE (w + l) > 0 ORDER BY rating DESC, w DESC LIMIT 20")
        .toArray()
        .map((p) => ({ name: p.name, rating: Math.round(p.rating), w: p.w, l: p.l }));
      const me = this.one("SELECT * FROM players WHERE id = ?", url.searchParams.get("id") || "");
      return json({ top, me: me ? this.pub(me) : null });
    }

    if (path === "register") {
      const name = cleanName(body.name);
      if (name.length < 3) return json({ error: "Name needs 3 to 10 letters or numbers" }, 400);
      if (this.one("SELECT id FROM players WHERE name = ?", name)) return json({ error: "That name is taken" }, 409);
      const id = rid(), key = rid();
      this.sql.exec("INSERT INTO players VALUES (?, ?, ?, ?, 0, 0, ?)", id, key, name, START_RATING, now);
      return json({ id, key, name });
    }

    const me = this.auth(body);
    if (!me) return json({ error: "Unknown player" }, 401);

    if (path === "rename") {
      const name = cleanName(body.name);
      if (name.length < 3) return json({ error: "Name needs 3 to 10 letters or numbers" }, 400);
      const taken = this.one("SELECT id FROM players WHERE name = ?", name);
      if (taken && taken.id !== me.id) return json({ error: "That name is taken" }, 409);
      this.sql.exec("UPDATE players SET name = ? WHERE id = ?", name, me.id);
      return json({ name });
    }

    if (path === "me") {
      this.settle(now);
      return json(this.pub(this.one("SELECT * FROM players WHERE id = ?", me.id)));
    }

    if (path === "queue") {
      this.settle(now);
      this.sql.exec("DELETE FROM queue WHERE t < ?", now - MATCH_OFFER_MS);
      const mine = this.one("SELECT * FROM queue WHERE id = ?", me.id);
      if (mine && mine.mid) {
        return json({ mid: mine.mid, code: mine.code, role: mine.role, opp: JSON.parse(mine.opp) });
      }
      const other = this.one(
        "SELECT * FROM queue WHERE mid IS NULL AND id != ? AND t > ? ORDER BY t LIMIT 1", me.id, now - QUEUE_FRESH_MS);
      if (!other) {
        this.sql.exec("INSERT OR REPLACE INTO queue (id, t) VALUES (?, ?)", me.id, now);
        return json({ waiting: true });
      }
      const them = this.one("SELECT * FROM players WHERE id = ?", other.id);
      const mid = rid(), code = "r-" + rid();
      const card = (p) => JSON.stringify({ name: p.name, rating: Math.round(p.rating) });
      this.sql.exec("INSERT INTO matches VALUES (?, ?, ?, NULL, NULL, ?, 0)", mid, other.id, me.id, now);
      this.sql.exec("INSERT OR REPLACE INTO queue VALUES (?, ?, ?, 'host', ?, ?)", other.id, now, mid, code, card(me));
      this.sql.exec("INSERT OR REPLACE INTO queue VALUES (?, ?, ?, 'join', ?, ?)", me.id, now, mid, code, card(them));
      return json({ mid, code, role: "join", opp: JSON.parse(card(them)) });
    }

    if (path === "leave") {
      this.sql.exec("DELETE FROM queue WHERE id = ?", me.id);
      return json({ ok: true });
    }

    if (path === "result") {
      const m = this.one("SELECT * FROM matches WHERE mid = ?", String(body.mid || ""));
      if (!m || (m.a !== me.id && m.b !== me.id)) return json({ error: "Unknown match" }, 404);
      const mine = m.a === me.id ? "ra" : "rb";
      if (!m.done && !m[mine]) {
        const winner = body.won ? me.id : (m.a === me.id ? m.b : m.a);
        this.sql.exec(`UPDATE matches SET ${mine} = ?, t = ? WHERE mid = ?`, winner, now, m.mid);
        this.sql.exec("DELETE FROM queue WHERE id = ?", me.id);
      }
      this.settle(now);
      // pending: the other player's report has not arrived yet, so the numbers below are still the old ones
      const done = this.one("SELECT done FROM matches WHERE mid = ?", m.mid).done;
      return json({ ...this.pub(this.one("SELECT * FROM players WHERE id = ?", me.id)), pending: !done });
    }

    return json({ error: "not found" }, 404);
  }
}
