-- Fist of Retribution: the final boss fight.
--
-- Whenever the CPU's next opponent in a roster mode (Arcade, Time Attack ...) is Maximus Mars on his own, he brings his
-- other two forms: the match becomes one best-of-three fight against the team Maximus Mars / Project Zero Mars / the
-- Collapse form. The three characters carry their own "boss director" code (forproto/boss_director.py) that keeps only
-- one form on screen and moves through them as the player wins rounds; here the match is only set up for it.
--
-- The two boss forms are also playable, MvC1 style: on Maximus Mars' cell hold START for a second (a chime answers),
-- then, still holding it, press any punch (Project Zero Mars) or any kick (the Collapse form). They are in select.def
-- with exclude=1: not on the grid, not in Random Select, never opponents on their own. Not offered in netplay modes.

local BOSS = {'mars', 'pzmars', 'pzmars2'}

local function isMars(v)
	local s = tostring(v or ''):lower():gsub('\\', '/')
	return s == 'mars' or s:match('/mars%.def$') ~= nil or s == 'mars/mars.def'
end

hook.add("launchFight.data", "forboss", function(data)
	if data == nil or data.p2char == nil or #data.p2char ~= 1 or not isMars(data.p2char[1]) then return end
	if main == nil or not main.cpuSide or not main.cpuSide[2] then return end
	for _, c in ipairs(BOSS) do
		if start.f_getCharRef(c) == nil then return end      -- a form is missing from the roster: plain Mars
	end
	data.p2char = {BOSS[1], BOSS[2], BOSS[3]}
	data.p2numchars = 3
	data.p2teammode = 'simul'
	data.p1rounds = 2                                        -- best of three, whatever Options say
	data.p2rounds = 2
	forboss_on = true
end)

-- after the boss fight the opponent side goes back to one fighter (the next run starts from a clean setup)
hook.add("start.f_selectReset", "forboss", function()
	if forboss_on and start ~= nil and start.p ~= nil and start.p[2] ~= nil then
		start.p[2].numChars = 1
		start.p[2].teamMode = 0
	end
	forboss_on = false
end)

-- ---- the secret pick
local HOLD = 60                 -- frames START has to be held on Mars' cell
local held, armed, choice = {0, 0}, {false, false}, {nil, nil}

local function onMars(ref)
	if ref == nil then return false end
	local d = start.f_getCharData(ref)
	return d ~= nil and isMars(d.char)
end

hook.add("start.f_selectReset", "forboss_secret", function()
	held, armed, choice = {0, 0}, {false, false}, {nil, nil}
end)

hook.add("start.f_selectScreen", "forboss_secret", function()
	if tostring(gameMode() or ''):match('netplay') then return end
	for side = 1, 2 do
		local c = start.c ~= nil and start.c[side] or nil
		if c ~= nil and onMars(c.selRef) then
			local cmd = start.f_menuCmd(side)
			if commandGetState(cmd, '/s') then
				held[side] = held[side] + 1
				if armed[side] then                              -- which button comes down while START is still held
					for _, k in ipairs({'x', 'y', 'z'}) do
						if commandGetState(cmd, k) then choice[side] = 'pzmars' end
					end
					for _, k in ipairs({'a', 'b', 'c'}) do
						if commandGetState(cmd, k) then choice[side] = 'pzmars2' end
					end
				end
				if held[side] == HOLD then
					armed[side] = true
					sndPlay(motif.Snd, motif.select_info['p' .. side].swap.snd[1], motif.select_info['p' .. side].swap.snd[2])
				end
			else
				held[side] = 0
			end
		else
			held[side], armed[side], choice[side] = 0, false, nil
		end
	end
end)

-- START was held long enough and a button came down while it was still held: the pick becomes that boss form
hook.add("start.f_selectMenu.selected", "forboss_secret", function(side, member, sel, p, player)
	if sel == nil or not armed[side] or choice[side] == nil or not onMars(sel.ref) then return end
	sel.ref = start.f_getCharRef(choice[side])
	sel.pal = 1
	armed[side], choice[side] = false, nil
end)
