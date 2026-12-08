-- Fist of Retribution: 3rd Strike style super gauge, drawn every frame of a fight.
--
-- * Hands each player the Super Art picked at select (start.saPick[playerNo]) through the character map "sa".
-- * Draws, at the bottom of the screen, a gauge whose length follows the art's bar length (as in 3rd Strike:
--   SA II's long bar is drawn longer than SA III's short one), the stock count in a box at the outer edge,
--   the art's numeral, and MAX when every stock is full (steady, no flashing). The engine's own power bar is moved off
--   screen in fight.def.

local U = require('external.script.forui')

local BAR_MAX = 340           -- on-screen width of the longest bar (128 units)
local Y = 660                 -- top of the gauge
local H = 18                  -- bar height

local INSTALL = 420           -- SA III Perfect Harmony lasts 420 frames (map "harmony" counts down)

local function drawGauge(side, sa, stocks, maxStocks, frac, len, frame, left, right, install)
	local w = math.floor(BAR_MAX * len / 128)
	local boxW = 52
	local x0, dir
	if side == 1 then x0, dir = left + 40, 1 else x0, dir = right - 40, -1 end
	-- stock box at the outer edge
	local bx = (dir == 1) and x0 or (x0 - boxW)
	local full = stocks >= maxStocks
	U.box(bx - 2, Y - 14, boxW + 4, H + 30, 255, 255, 255, 230)
	U.box(bx, Y - 12, boxW, H + 26, 12, 18, 48, 255)
	local nc = U.GOLD           -- (no flashing: a full gauge is shown by its steady gold bar and MAX)
	U.text(tostring(stocks), bx + boxW / 2, Y + H + 8, 38, 0, nc[1], nc[2], nc[3], 255, true)
	-- the bar, growing inward from the stock box
	local gx = (dir == 1) and (bx + boxW + 6) or (bx - 6 - w)
	U.box(gx - 2, Y - 2, w + 4, H + 4, 255, 255, 255, 230)
	U.box(gx, Y, w, H, 10, 14, 34, 255)
	-- 40-unit EX marks along the bar
	for u = 40, len - 1, 40 do
		local mx = (dir == 1) and (gx + w * u / len) or (gx + w - w * u / len)
		U.box(math.floor(mx), Y, 1, H, 70, 80, 120, 255)
	end
	local fw = full and w or math.floor(w * frac)
	if install > 0 then
		-- Perfect Harmony active: the bar turns pale blue and drains as the install runs out (3rd Strike style)
		local iw = math.floor(w * install / INSTALL)
		local ix = (dir == 1) and gx or (gx + w - iw)
		U.box(ix, Y, iw, H, 140, 212, 255, 255)
		U.box(ix, Y, iw, math.floor(H / 3), 235, 250, 255, 255)
		fw = 0
	end
	if fw > 0 then
		local fx = (dir == 1) and gx or (gx + w - fw)
		if full then
			U.box(fx, Y, fw, H, 255, 160, 30, 255)
			U.box(fx, Y, fw, math.floor(H / 3), 255, 214, 110, 255)
		else
			U.box(fx, Y, fw, H, U.BLUE[1], U.BLUE[2], U.BLUE[3], 255)
			U.box(fx, Y, fw, math.floor(H / 3), 120, 180, 255, 255)
		end
	end
	-- the art's numeral and MAX above the bar
	local lx = (dir == 1) and gx or (gx + w)
	U.text('SA ' .. (U.ROMAN[sa] or 'I'), lx, Y - 8, 18, dir, 255, 255, 255, 255, true)
	if full then
		local mx = (dir == 1) and (gx + w) or gx
		U.text('MAX', mx, Y - 8, 18, -dir, U.GOLD[1], U.GOLD[2], U.GOLD[3], 255, true)
	end
end

-- 3rd Strike stun gauge: a short bar under each life bar, next to the timer, that FILLS as stun builds
-- (64 points for Milo's class of character; the engine keeps dizzy points counting down, so it is drawn inverted).
local STUN_W, STUN_H, STUN_Y = 214, 9, 60
local hudSff, stunAnim = nil, nil
local function stunSprite()
	if stunAnim == nil then
		hudSff = sffNew('data/forpz/hudfx.sff')
		stunAnim = animNew(hudSff, '1,0, 0,0, -1')
		animSetLocalcoord(stunAnim, U.LW, U.LH)
		animSetLayerno(stunAnim, U.LAYER)
	end
	return stunAnim
end

local function drawStun(side, frac, isDizzy, frame)
	local x = (side == 1) and (572 - STUN_W) or 708
	U.box(x - 2, STUN_Y - 2, STUN_W + 4, STUN_H + 4, 235, 235, 245, 230)
	U.box(x, STUN_Y, STUN_W, STUN_H, 14, 10, 24, 255)
	local fw = math.floor(STUN_W * math.max(0, math.min(1, frac)) + 0.5)
	if isDizzy then fw = STUN_W end
	if fw > 0 then
		local fx = (side == 1) and (x + STUN_W - fw) or x
		local r, g, b, hr, hg, hb = 255, 122, 20, 255, 214, 96
		if isDizzy then
			if math.floor(frame / 4) % 2 == 0 then r, g, b, hr, hg, hb = 255, 255, 255, 255, 255, 255
			else r, g, b, hr, hg, hb = 230, 30, 20, 255, 120, 100 end
		elseif frac >= 0.75 then
			r, g, b, hr, hg, hb = 232, 40, 24, 255, 136, 110
		end
		U.box(fx, STUN_Y, fw, STUN_H, r, g, b, 255)
		U.box(fx, STUN_Y, fw, 3, hr, hg, hb, 255)
	end
	if isDizzy then
		local a = stunSprite()
		local s = 1 + 0.06 * math.sin(frame / 3)
		animSetScale(a, s, s)
		animSetPos(a, x + STUN_W / 2, STUN_Y + 34)
		animUpdate(a)
		animDraw(a)
	end
end

-- Project Zero: the boss difficulty past Difficulty 8 (Options). Saved in save/forpz_projectzero.txt, kept in the
-- global forpz_pz, and handed to every fighter as map "pz" (the CPU code only uses it when that fighter is CPU).
if forpz_pz == nil then
	forpz_pz = 0
	local f = io.open('save/forpz_projectzero.txt', 'r')
	if f then
		if (f:read('*all') or ''):match('1') then forpz_pz = 1 end
		f:close()
	end
end

local frame = 0
hook.add("loop", "forhud", function()
	frame = frame + 1
	U.begin('hud')
	-- nothing over the victory / congratulations / continue / hi-score screens
	for _, st in ipairs({'victoryscreen', 'winscreen', 'continuescreen', 'hiscore'}) do
		if motifState(st) then return end
	end
	for pn = 1, 2 do
		-- the boss team (three forms of Mars, one on screen): the gauge and the stun bar follow the form that is live
		local who = pn
		if pn == 2 and player(2) and map('bz_on') == 1 then
			local live = 2 + 2 * math.floor(map('bz_live') + 0.5)
			if player(live) then who = live end
		end
		if player(who) then
			-- hand over the Super Art picked at select
			local pick = start ~= nil and start.saPick ~= nil and start.saPick[pn] or nil
			if who ~= pn and pick == nil and map('sa') < 1 then pick = 1 end
			if pick ~= nil and map('sa') ~= pick then
				mapSet('sa', pick)
			end
			-- never in netplay: the two devices may have different settings, and the fight must match on both
			local pz = (forpz_pz == 1 and gameMode() ~= 'training' and not netPlay()) and 1 or 0
			if map('pz') ~= pz then
				mapSet('pz', pz)
			end
			local sa = math.floor(map('sa'))
			local pmax = powerMax()
			if sa >= 1 and sa <= 3 and pmax > 0 then
				local len = ({112, 128, 80})[sa]
				local maxStocks = math.floor(pmax / 1000 + 0.5)
				local pw = power()
				local stocks = math.floor(pw / 1000)
				local frac = (pw - stocks * 1000) / 1000
				-- the visible fight area: 4:3 stages are pillarboxed inside the 16:9 window
				local aspect = gameHeight() > 0 and gameWidth() / gameHeight() or 16 / 9
				local visW = math.min(U.LW, U.LH * aspect)
				local left = (U.LW - visW) / 2
				local inst = map('harmony') or 0
				drawGauge(teamSide(), sa, stocks, maxStocks, frac, len, frame, left, U.LW - left, inst)
			end
			local dmax = dizzyPointsMax()
			if dmax > 0 and roundState() >= 1 then
				drawStun(teamSide(), 1 - dizzyPoints() / dmax, dizzy(), frame)
			end
		end
	end
end)
