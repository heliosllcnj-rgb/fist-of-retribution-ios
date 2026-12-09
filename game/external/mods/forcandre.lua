-- Fist of Retribution: Project Zero - corrupted André (chars/candre).
-- 1. Arcade: when player 1 is Michael "Milo" Foster, the run does not end with Maximus Mars. One more fight follows:
--    corrupted André, on his own stage (select.def gives him stages/mpcbreach.def). Nobody else meets him in arcade.
-- 2. Secret pick, same idea as the boss forms on Mars' cell (forboss.lua): on André's cell hold START for a second
--    (a chime answers), then with START still held press any attack button = corrupted André. Not in netplay.
-- He is in select.def with order=0 and exclude=1, so he is never on the grid and never a random opponent.

local function isChar(v, name)
	local s = tostring(v or ''):lower():gsub('\\', '/')
	return s == name or s:match('/' .. name .. '%.def$') ~= nil or s == name .. '/' .. name .. '.def'
end

-- ---- the extra arcade fight
local makeRoster = start.f_makeRoster
function start.f_makeRoster(t_ret)
	local fresh = t_ret == nil
	local r = makeRoster(t_ret)
	local ok = pcall(function()
		if not fresh or gameMode() ~= 'arcade' then return end
		local ref = start.f_getCharRef('candre')
		local sel = start.p ~= nil and start.p[1] ~= nil and start.p[1].t_selected ~= nil and start.p[1].t_selected[1] or nil
		if ref == nil or sel == nil then return end
		local d = start.f_getCharData(sel.ref)
		local add = d ~= nil and isChar(d.char, 'milo')
		if add then
			table.insert(r, {ref})
		end
		if os.getenv('FOR_DEBUG') then       -- test aid: what the arcade roster became
			local f = io.open('/tmp/forcandre.log', 'a')
			if f then f:write(string.format('roster made: player=%s matches=%d candre_added=%s\n', tostring(d and d.char), #r, tostring(add))); f:close() end
		end
	end)
	return r
end

-- ---- the secret pick
local HOLD = 60
local held, armed, choice = {0, 0}, {false, false}, {nil, nil}

local function onAndre(ref)
	if ref == nil then return false end
	local d = start.f_getCharData(ref)
	return d ~= nil and isChar(d.char, 'andre')
end

hook.add("start.f_selectReset", "forcandre_secret", function()
	held, armed, choice = {0, 0}, {false, false}, {nil, nil}
end)

hook.add("start.f_selectScreen", "forcandre_secret", function()
	if tostring(gameMode() or ''):match('netplay') then return end
	if start.f_getCharRef('candre') == nil then return end
	for side = 1, 2 do
		local c = start.c ~= nil and start.c[side] or nil
		if c ~= nil and onAndre(c.selRef) then
			local cmd = start.f_menuCmd(side)
			if commandGetState(cmd, '/s') then
				held[side] = held[side] + 1
				if armed[side] then
					for _, k in ipairs({'x', 'y', 'z', 'a', 'b', 'c'}) do
						if commandGetState(cmd, k) then choice[side] = 'candre' end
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

-- while the secret pick is under way, other modules (the Super Art select) see corrupted André instead of André
function forcandre_ref(side, ref)
	if armed[side] and choice[side] ~= nil and onAndre(ref) then
		return start.f_getCharRef(choice[side]) or ref
	end
	return ref
end

hook.add("start.f_selectMenu.selected", "forcandre_secret", function(side, member, sel, p, player)
	if sel == nil or not armed[side] or choice[side] == nil or not onAndre(sel.ref) then return end
	local ref = start.f_getCharRef(choice[side])
	sel.ref = ref
	sel.pal = 1
	-- the select screen built André's portraits and name for this slot: rebuild them so the VS and win screens show him
	local t = p ~= nil and p.t_selTemp ~= nil and p.t_selTemp[member] or nil
	if t ~= nil then
		t.ref = ref
		local pn = 2 * (member - 1) + side
		local pCfg = motif.select_info['p' .. pn] or motif.select_info['p' .. side]
		pcall(function()
			t.face_data = start.f_animGet(ref, side, member, pCfg.face, nil, true, nil)
			t.face2_data = start.f_animGet(ref, side, member, pCfg.face2, nil, true, nil)
		end)
	end
	armed[side], choice[side] = false, nil
end)
