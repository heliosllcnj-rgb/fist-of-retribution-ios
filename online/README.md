# Fist of Retribution: Project Zero - online play

Working copy only (6 Dec 2026). Nothing here is in the repo or in any build yet.

## What there is

| Piece | Where | State |
|---|---|---|
| ONLINE menu and its screens | `game/external/mods/foronline.lua`, `game/data/forpz/system.def` | seen working |
| Service address | `game/external/script/foronline_cfg.lua` (`url = ''` = rooms, ranked and leaderboard off) | empty until the service is deployed |
| Relay bridge, HTTP calls for scripts | `ikemen-engine/ikemen-go/src/relay.go` + hooks; full engine patch in `online/engine.patch` | seen working on Linux; not built for iOS, Android, Windows or Mac yet |
| Service (Cloudflare Worker, two Durable Objects) | `online/server/` | seen working under `wrangler dev` (the real Workers runtime, run locally); never deployed |
| Service test | `online/test/api_test.mjs` (23 checks) | passes |
| Test engine binary | `online/Ikemen_GO_Relay` (run from `game/` with `LD_LIBRARY_PATH=./lib`) | Linux only |

## How it works

- **Rooms and ranked** go through the relay. Each player opens one WebSocket to `/ws/<code>`; the Worker's `Room`
  object passes every message from one to the other. In the engine a small bridge carries the netplay TCP stream
  and the rollback UDP packets through that WebSocket, so the engine's own rollback netplay runs unchanged and
  neither player needs a reachable address or port forwarding.
- **Ranked**: `/api/queue` pairs two waiting players and gives both the same private room. One match, then both
  sides report. Agreeing reports count at once (Elo, K = 32, start 1000); a lone report counts after 90 seconds;
  disagreeing reports count for nobody. Leaving with Esc or MENU is a loss; if the match ends without the player
  leaving, that player reports a win.
- **Same Wi-Fi** is the engine's direct connection (host shows its address, the other device enters it).
- The boss forms cannot be picked in any netplay mode (seen: the secret input gives base Mars online).

## Seen in the engine (two game instances on one machine, service on localhost)

Room by code; ranked queue to result to leaderboard; a full rollback match through the relay with both screens in
step; host quits with Esc (loss for the host, win for the guest, counted); guest quits with MENU (same, mirrored);
same Wi-Fi host and join; name taken; guest arriving before the host (keeps knocking for 20 seconds).

## Not checked

Two real devices, real internet, real latency. iPhone and Android builds of the patched engine (TLS root
certificates and local-network permission on iOS are the likely trouble spots). The deployed Worker. Sound.
What happens when the app is put in the background mid-match.

## Known limits

- Results are reported by the players. Two friends can feed each other wins; one player alone cannot fake a win
  against someone who reports honestly (disagreement = no result).
- No rate limiting, no name filter beyond letters and numbers, no way to remove a player yet.
- A player profile is a random id and key in `save/online.json` on the device. Reinstalling loses it.
- Measured traffic: about 100 messages a second from each player during a fight. On Cloudflare's free plan
  (100,000 Durable Object requests a day, incoming WebSocket messages counted 20 to 1) that is roughly 2.5 to 3
  hours of total match time a day across all players; the paid plan ($5 a month) removes that ceiling at about
  half a cent per hour of match.

## To switch it on

1. Put `online/server/` in the repo (for example as `server/`) and push.
2. In the Cloudflare dashboard: Workers & Pages, Create, import the Git repository, set the path to the server
   folder. Cloudflare runs `npx wrangler deploy`, which creates the Worker and both Durable Objects from
   `wrangler.jsonc`. No token or password is needed outside Cloudflare's and GitHub's own pages.
3. Copy the Worker's address (`https://for-online.<account>.workers.dev`) into `foronline_cfg.lua`.
4. Replace `patches/engine.patch` in the repo with `online/engine.patch` (it applies cleanly to the pinned engine
   commit 54d4148 and contains the old patch unchanged plus the online parts), copy the changed game files, push.

## Local test

    cd online/server && npm install && npx wrangler dev --port 8787 --ip 127.0.0.1
    node online/test/api_test.mjs
    FOR_ONLINE_URL=http://127.0.0.1:8787  (two game instances, second one with its own save folder)
