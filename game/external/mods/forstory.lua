-- Fist of Retribution: Project Zero - arcade openings and endings.
-- A narrated picture story for the player's fighter: the opening plays once, after the fighter is chosen and before the first
-- fight; the ending plays after the last fight is won, in place of the "Congratulations" win screen. Each panel is one picture
-- with the narrator's line as a subtitle. A voiced line (data/forpz/story.snd, same group and index as its picture) is
-- played as the panel fades in and the panel stays up for the length of the reading; an unvoiced one stays for reading time.
-- Any attack button moves to the next panel.
-- Text and panel list: external/script/forstory_data.lua. Pictures: data/forpz/story.sff. Both are written by
-- story/build_story.py; a panel whose picture is not made yet shows the fighter's placeholder card.
-- A fighter with a storyboard of its own in select.def keeps it; fighters with no entry here get the game's usual screens.
local U = require('external.script.forui')
local ok, DATA = pcall(require, 'external.script.forstory_data')
if not ok or type(DATA) ~= 'table' then return end
local SFF = 'data/forpz/story.sff'
local SND = 'data/forpz/story.snd'
local VOICE_AT = 26                            -- frame of a panel on which its line starts
local DUCK = 20                                -- music volume (percent) under the narration
local snd = nil
local FADE = 24                                -- frames of fade at each end of a panel
local CPS = 15                                 -- reading speed, characters a second
local MAXLINE = 58
local SKIP = {'a', 'b', 'c', 'x', 'y', 'z', 's'}  -- any attack button or START                             -- characters on one subtitle line

local function log(s)
	if not os.getenv('FOR_DEBUG') then return end
	local f = io.open('/tmp/forstory.log', 'a')
	if f then f:write(s .. '\n'); f:close() end
end

local function key(ref)
	local d = ref ~= nil and start.f_getCharData(ref) or nil
	local s = tostring(d and d.char or ''):lower():gsub('\\', '/')
	return (s:match('([^/]+)/[^/]+%.def$') or s:match('([^/]+)%.def$') or s)
end

local function me()
	if start.p == nil or start.p[1] == nil or start.p[1].t_selected == nil or start.p[1].t_selected[1] == nil then return nil end
	return key(start.p[1].t_selected[1].ref)
end

local function wrapAt(s, max)
	local lines, cur = {}, ''
	for w in s:gmatch('%S+') do
		if cur == '' then cur = w
		elseif #cur + 1 + #w <= max then cur = cur .. ' ' .. w
		else table.insert(lines, cur); cur = w end
	end
	if cur ~= '' then table.insert(lines, cur) end
	return lines
end

-- as few lines as fit, then evened out so the last line is not a single stray word
local function wrap(s)
	local lines = wrapAt(s, MAXLINE)
	for max = math.ceil(#s / #lines) + 1, MAXLINE do
		local t = wrapAt(s, max)
		if #t <= #lines then return t end
	end
	return lines
end

local function play(who, kind)
	local set = DATA[who] and DATA[who][kind]
	if set == nil or #set == 0 then return false end
	log(string.format('play %s %s (%d panels) matchNo=%s', who, kind, #set, tostring(matchNo())))
	local released = false
	local anyVoice = false
	for _, p in ipairs(set) do anyVoice = anyVoice or ((p.dur or 0) > 0) end
	if anyVoice and main.f_fileExists(SND) then pcall(playBgm, {volume = DUCK}) end      -- whatever music is playing drops under the voice
	for n, p in ipairs(set) do
		local lines = wrap(p.text)
		local total = math.max(300, math.floor(#p.text / CPS * 60) + 150)
		local voiced = (p.dur or 0) > 0 and main.f_fileExists(SND)
		if voiced then
			if snd == nil then snd = sndNew(SND) end
			total = VOICE_AT + math.floor(p.dur * 60) + 55
		end
		for frame = 1, total do
			if voiced and frame == VOICE_AT then sndPlay(snd, p.g, p.i) end
			clearColor(0, 0, 0)
			U.begin('story')
			if p.art then
				U.spr(SFF, p.g, p.i, 0, 0, 4 / 3)
			else
				U.spr(SFF, 900, DATA[who].ph, 0, 0, 1)
			end
			-- heading on the first panel: who, and which part of the story
			if n == 1 then
				local a = math.max(0, math.min(255, (frame - 20) * 8, (total - FADE - frame) * 8))
				if a > 0 then
					U.box(60, 56, 6, 64, 255, 160, 40, a)
					U.text(DATA[who].name, 80, 50, 40, 1, 255, 255, 255, a, true)
					U.text(kind == 'op' and 'PROLOGUE' or 'ENDING', 82, 98, 22, 1, 255, 160, 40, a, true)
				end
			end
			-- subtitle band
			local h = 34 + #lines * 44
			U.box(0, 720 - h - 26, 1280, h + 26, 0, 0, 0, 150)
			local ta = math.max(0, math.min(255, (frame - 14) * 12))
			for i, l in ipairs(lines) do
				U.text(l, 640, 720 - h - 8 + (i - 1) * 44, 34, 0, 255, 255, 255, ta, false)
			end
			-- panel marks, bottom right
			for i = 1, #set do
				local on = i == n
				U.box(1280 - 30 - (#set - i) * 18, 700, 10, 4, on and 255 or 110, on and 160 or 110, on and 40 or 120, 255)
			end
			-- fade in and out
			local f = math.min(frame, total - frame + 1)
			if f < FADE then U.box(0, 0, 1280, 720, 0, 0, 0, math.floor(255 * (1 - f / FADE))) end
			-- any attack button moves on, but only a fresh press, and not in the first half second
			local down = getInput(-1, SKIP)
			if not down then released = true end
			if released and down and frame > 30 and frame < total - FADE and not os.getenv('FOR_AUTOPLAY') then
				released = false
				log(string.format('skip %s %s panel %d at frame %d', who, kind, n, frame))
				total = frame + FADE
				if voiced then sndStop(snd, p.g, p.i) end
			end
			refresh()
		end
	end
	if anyVoice then pcall(playBgm, {volume = 100}) end
	clearColor(0, 0, 0)
	return true
end

forstory = {play = play, data = DATA}      -- for other modules (a story viewer, test tools)

-- default.lua (the arcade path) calls launchStoryboard(intro) before the first fight and launchStoryboard(ending) after the
-- last one, with the fighter's own storyboard path or nil. Ours play when the fighter has none.
local launch = launchStoryboard
function launchStoryboard(path)
	if (path == nil or path == '') and gameMode() == 'arcade' then
		local who = me()
		if who ~= nil and DATA[who] ~= nil then
			local okp, res = pcall(play, who, matchNo() == 1 and 'op' or 'end')
			if not okp then log('error: ' .. tostring(res)) end
			if okp and res then return true end
		end
	end
	return launch(path)
end

-- the last arcade fight of a fighter with an ending does not show the "Congratulations" win screen: the ending follows instead
hook.add("launchFight.data", "forstory", function(data)
	if data == nil or gameMode() ~= 'arcade' or start.t_roster == nil or matchNo() ~= #start.t_roster then return end
	local who = me()
	if who ~= nil and DATA[who] ~= nil and DATA[who]['end'] ~= nil and data.winscreen == nil then
		data.winscreen = false
	end
end)
