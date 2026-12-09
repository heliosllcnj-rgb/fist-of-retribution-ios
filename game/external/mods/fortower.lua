-- Fist of Retribution: Project Zero - the arcade tower.
-- Before every arcade fight a ladder screen shows the whole run as a tower: the opponents stacked from the first fight at the
-- bottom to the boss at the top, the fights already won ticked off, and the player's own face climbing to the next floor.
-- The base fights are in the random order the run was rolled with; Maximus Mars is the top floor, and when the player is Milo
-- there is one more floor above him that stays a question mark until it is reached (corrupted André, forcandre.lua).
-- Art: data/forpz/tower.sff (ui/tower_build.py). Any button skips it. Not shown outside arcade mode.
local U = require('external.script.forui')
local SFF = 'data/forpz/tower.sff'
local FACE = {milo = 0, andre = 1, faye = 2, pagliacci = 3, mars = 4, pzmars = 4, pzmars2 = 4, candre = 5}
local NAME = {milo = 'MILO FOSTER', andre = 'ANDRE BOOKER', faye = 'FAYE DONOVAN', pagliacci = 'PAGLIACCI', mars = 'MAXIMUS MARS',
	pzmars = 'MAXIMUS MARS', pzmars2 = 'MAXIMUS MARS', candre = 'CORRUPTED ANDRE'}
local HOLD, CLIMB, STAY = 40, 50, 95          -- frames: wait, climb, rest on the new floor

local function key(ref)
	local d = ref ~= nil and start.f_getCharData(ref) or nil
	local s = tostring(d and d.char or ''):lower():gsub('\\', '/')
	return (s:match('([^/]+)/[^/]+%.def$') or s:match('([^/]+)%.def$') or s)
end

local function tower()
	local roster = start.t_roster
	local n, cur = #roster, matchNo()
	if n < 2 or cur < 1 or cur > n then return end
	local me = key(start.p[1].t_selected[1].ref)
	local step = math.min(100, math.floor(600 / n))
	local size = math.min(92, step - 8)
	local sc = size / 92
	local cx, base = 760, 690
	local function fy(i) return base - i * step end                 -- top edge of floor i
	local total = HOLD + CLIMB + STAY
	if os.getenv('FOR_DEBUG') then       -- test aid: which floor the run is on
		local f = io.open('/tmp/fortower.log', 'a')
		if f then f:write(string.format('tower %d/%d vs %s\n', cur, n, key(roster[cur][1]))); f:close() end
	end
	local released = false
	for frame = 1, total do
		clearColor(0, 0, 0)
		U.begin('tower')
		U.spr(SFF, 0, 0, 0, 0, 1)
		U.box(40, 36, 420, 4, 255, 160, 40, 255)
		U.text('ARCADE TOWER', 40, 48, 60, 1, 255, 255, 255, 255, true)
		U.text(string.format('FIGHT %d OF %d', cur, n), 42, 118, 32, 1, 255, 160, 40, 255, true)
		for i = 1, n do
			local k = key(roster[i][1])
			local x, y = cx - size / 2, fy(i)
			local hidden = k == 'candre' and i > cur
			local r, g, b = 70, 74, 96
			if i == cur then r, g, b = 255, 160, 40 elseif i < cur then r, g, b = 40, 110, 255 end
			U.box(x - 4, y - 4, size + 8, size + 8, r, g, b, 255)
			U.spr(SFF, 1, hidden and 6 or (FACE[k] or 6), x, y, sc)
			if i < cur then
				U.box(x, y, size, size, 6, 8, 20, 150)
				U.text('WON', cx, y + size / 2 - 12, 22, 0, 120, 170, 255, 255, true)
			elseif i == cur and frame > HOLD + CLIMB then
				U.text(hidden and '???' or (NAME[k] or string.upper(k)), cx + size / 2 + 22, y + size / 2 - 16, 28, 1, 255, 255, 255, 255, true)
			end
			if i == n then U.text('FINAL', cx + size / 2 + 22, y - 2, 16, 1, 255, 160, 40, 255, true) end
		end
		-- the player's face climbs from the floor just won (or the street) to the next one
		local t = math.max(0, math.min(1, (frame - HOLD) / CLIMB))
		t = t * t * (3 - 2 * t)
		local y0 = cur > 1 and fy(cur - 1) or (base + 10 - size)
		local py = y0 + (fy(cur) - y0) * t
		local px = cx - size / 2 - size - 46
		U.box(px - 4, py - 4, size + 8, size + 8, 255, 255, 255, 255)
		U.spr(SFF, 1, FACE[me] or 6, px, py, sc)
		U.text('1P', px + size / 2, py - 30, 20, 0, 255, 255, 255, 255, true)
		U.box(px + size + 6, py + size / 2 - 2, 34, 4, 255, 160, 40, 255)
		-- any button skips, but only a fresh press: the press that confirmed the last screen must be let go first
		local down = getInput(-1, motif.vs_screen.skip.key)
		if not down then released = true end
		if released and frame > 30 and down and not os.getenv('FOR_AUTOPLAY') then
			clearColor(0, 0, 0)
			break
		end
		refresh()
	end
end

local selectVersus = start.f_selectVersus
function start.f_selectVersus(...)
	if gameMode() == 'arcade' and start.t_roster ~= nil and start.p ~= nil and start.p[1] ~= nil and start.p[1].t_selected ~= nil
		and start.p[1].t_selected[1] ~= nil then
		local ok, err = pcall(tower)
		if not ok and os.getenv('FOR_DEBUG') then
			local f = io.open('/tmp/fortower.log', 'a'); if f then f:write(tostring(err) .. '\n'); f:close() end
		end
	end
	return selectVersus(...)
end
