-- tests/lib/play.lua: plays a session of typed commands (tests/play.lua, tests/PLAY.md). A person looks, clicks, types,
-- trades, walks and waits in the same small game the stories use (tests/stories/lib.lua), with the same rules.
local ART
return function(LINES, ALL, DIR)
	local getenv = os.getenv
	do -- the game's own art sizes, when the folder is there: the window then looks as it does in the game
		local art = getenv("HAIL_ART")
		if art == "" then art = nil end
		os.getenv = function(k) if k == "HAIL_ART" then return art end return getenv(k) end
		ART = art
	end
	local H = require("harness")
	local S = H.state
	local T = { H = H, test = function(_, fn) fn() end, clean = function() end,
		eq = function(a, b, what) if a ~= b then error(tostring(what) .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end end,
		ok = function(v, what) if not v then error(what or "false", 2) end end }
	local P = require("stories.lib")(T)
	local prep = require("lib.blizzard_ui")(H)
	local E = require("lib.play_eyes")(H)
	do -- one box has the cursor: the one that had it before loses it, as in the game (the small game leaves both with it)
		local B = H.classes.EditBox
		local focus = B.SetFocus
		B.SetFocus = function(self)
			local was = S[self].client.focusedEdit
			if was and was ~= self and S[was] and S[was].focus then was:ClearFocus() end
			return focus(self)
		end
	end
	local RUNE, WATER, FOOD, SHARD = 17032, 8079, 22895, 6265
	local GIVE = { runes = RUNE, rune = RUNE, water = WATER, food = FOOD, bread = FOOD }

	local SHOOT -- whether a picture is drawn now
	local w -- the world
	local people = {} -- every player, in the order they came: { p = player, bot, log, seen, ids, n }
	local byP = {}
	local t0, settled = nil, false

	---------------------------------------------------------------------------
	-- Mistakes in a command, money, names
	---------------------------------------------------------------------------

	local function no(text, ...) error({ no = select("#", ...) > 0 and text:format(...) or text }, 0) end
	local function money(text)
		text = tostring(text or ""):lower():gsub("%s", "")
		local total, rest = 0, text
		for n, u in text:gmatch("(%d+)([gsc])") do
			total = total + tonumber(n) * (u == "g" and 10000 or u == "s" and 100 or 1)
			rest = rest:gsub("^" .. n .. u, "")
		end
		if text == "0" then return 0 end
		if rest ~= "" or text == "" then no('"%s" is no sum of money: write 50s, 1g or 1g50s', text) end
		return total
	end
	local function cash(v)
		v = math.floor(v or 0)
		local g, s, c = math.floor(v / 10000), math.floor(v % 10000 / 100), v % 100
		local out = {}
		if g > 0 then out[#out + 1] = g .. "g" end
		if s > 0 then out[#out + 1] = s .. "s" end
		if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
		return table.concat(out, " ")
	end
	local function names()
		local out = {}
		for _, x in ipairs(people) do out[#out + 1] = x.p.name .. (x.bot and " (bot)" or "") end
		return #out > 0 and table.concat(out, ", ") or "nobody yet (person <Name Surname> <class> <place>, or world <preset>)"
	end
	-- the person the words begin with (first name, or first name and surname), and the words that are left
	local function find(words, i)
		local a, b = words[i] and words[i]:lower(), words[i + 1] and words[i + 1]:lower()
		if not a then return nil end
		if b then for _, x in ipairs(people) do if x.p.name:lower() == a .. " " .. b then return x, i + 2 end end end
		local hits = {}
		for _, x in ipairs(people) do
			if x.p.name:lower() == a or x.p.first:lower() == a or x.p.name:lower():gsub(" ", "-") == a then hits[#hits + 1] = x end
		end
		if #hits == 1 then return hits[1], i + 1 end
		if #hits > 1 then no("more than one %s: write the surname too", words[i]) end
	end
	local function person(words, i, what)
		local x, at = find(words, i)
		if not x then no("%s: %s. Here are: %s", what or "who", words[i] and ('nobody is called "' .. words[i] .. '"') or "a name is missing", names()) end
		return x, at
	end
	local function client(x) return x.p.client and x.p.client.alive and x.p.client or nil end
	local function screen(x)
		if x.bot then no("%s has no Hailstone (a bot): no screen to look at", x.p.name) end
		return client(x) or no("%s is logged out (login %s)", x.p.name, x.p.first)
	end
	local function rest(words, i) return table.concat(words, " ", i) end

	-- somebody without a window, as the world's functions want a window
	local function hand(x)
		return client(x) or { player = x.p, alive = true, popups = {}, env = {}, fire = function() end, chatEvent = function() end }
	end

	---------------------------------------------------------------------------
	-- Places
	---------------------------------------------------------------------------

	local function flat(t) return (t:lower():gsub("[^%a%d]", "")) end
	local function place(text)
		local k = flat(text)
		if k == "" then no("a place is missing, for example Orgrimmar, Ratchet, Everlook, Booty Bay") end
		for n in pairs(H.SPOTS) do if flat(n) == k then return n end end
		for id, m in pairs(H.MAPS) do if m[2] == 3 and flat(m[1]) == k then return { mapID = id, x = 0.5, y = 0.5, zone = m[1], sub = "" } end end
		for _, x in ipairs(people) do
			local c = client(x)
			local p = c and c.W.FindPlace and c.W.FindPlace(text)
			if p and H.MAPS[p.mapID] then
				return { mapID = p.mapID, x = p.x, y = p.y, zone = H.MAPS[p.mapID][1], sub = H.MAPS[p.mapID][1] ~= p.name and p.name or "" }
			end
		end
		local all = {}
		for n in pairs(H.SPOTS) do all[#all + 1] = n end
		table.sort(all)
		no("no place %s. These work: %s, and any zone", text, table.concat(all, ", "))
	end
	local function at(p) return p.subZone ~= "" and p.subZone ~= p.zone and p.subZone .. ", " .. p.zone or p.zone end
	local function near(a, b) return a.zone == b.zone and a.subZone == b.subZone end

	---------------------------------------------------------------------------
	-- What a person hears and reads: chat, the line in the middle of the screen, sounds
	---------------------------------------------------------------------------

	local function clock()
		local s = math.floor(w.time - (t0 or w.time))
		return ("%d:%02d"):format(math.floor(s / 60), s % 60)
	end
	local function log(p, text)
		local x = byP[p]
		if x then x.log[#x.log + 1] = clock() .. "  " .. E.words(text) end
	end
	local function heard(t, fn) return setmetatable(t, { __newindex = function(l, k, v) rawset(l, k, v) fn(v) end }) end
	local function chat(ev, text, who, _, a4)
		who = E.words(who or "?")
		text = tostring(text)
		if ev == "CHAT_MSG_WHISPER" then return ("[%s] whispers: %s"):format(who, text) end
		if ev == "CHAT_MSG_WHISPER_INFORM" then return ("To [%s]: %s"):format(who, text) end
		if ev == "CHAT_MSG_CHANNEL" then return ("[%s] [%s]: %s"):format(tostring(a4), who, text) end
		if ev == "CHAT_MSG_SAY" then return who .. " says: " .. text end
		if ev == "CHAT_MSG_YELL" then return who .. " yells: " .. text end
		if ev == "CHAT_MSG_SYSTEM" then return text end
		return ("[%s] [%s]: %s"):format(ev:gsub("CHAT_MSG_", ""):gsub("_LEADER", ""):lower(), who, text)
	end

	---------------------------------------------------------------------------
	-- The game's /who
	---------------------------------------------------------------------------

	local function whoList(me, q)
		local low = tostring(q or ""):lower()
		local zone, class, name = low:match('z%-"([^"]*)"') or low:match("z%-(%S+)"), low:match('c%-"([^"]*)"') or low:match("c%-(%S+)"), low:match('n%-"([^"]*)"') or low:match("n%-(%S+)")
		local bare = low:gsub('%a%-"[^"]*"', ""):gsub("%a%-%S+", "")
		local lo, hi = bare:match("(%d+)%s*%-%s*(%d+)")
		if not lo then lo = bare:match("%d+") hi = lo end
		local word = bare:gsub("%d+%s*%-%s*%d+", ""):match("%a[%a ]*")
		word = word and word:gsub("%s+$", "") or nil
		local out = {}
		for _, x in ipairs(people) do
			local p = x.p
			local cls, z, n = p.class:lower(), p.zone:lower(), p.name:lower()
			if p.online and p.faction == me.faction and (not zone or z:find(zone, 1, true)) and (not class or cls:find(class, 1, true)) and (not name or n:find(name, 1, true))
				and (not lo or p.level >= tonumber(lo) and p.level <= tonumber(hi))
				and (not word or z:find(word, 1, true) or n:find(word, 1, true) or cls:find(word, 1, true)) and #out < 50 then
				out[#out + 1] = { fullName = p.name, fullGuildName = p.guild or "", level = p.level, raceStr = "Orc", area = p.zone,
					classStr = p.class:sub(1, 1) .. p.class:sub(2):lower(), filename = p.class, gender = 2 }
			end
		end
		return out
	end
	local function whoLine(r) return ("[%s]: Level %d %s %s - %s"):format(r.fullName, r.level, r.raceStr, r.classStr, r.area) end
	-- the answer comes half a second later; the game takes one question in five seconds and says nothing to a quicker one
	local function sendWho(c, q)
		local x = byP[c.player]
		if x.whoAt and w.time - x.whoAt < 5 then return end
		x.whoAt = w.time
		w:after(0.5, function()
			local list = whoList(c.player, q)
			c.whoList = list
			if c.whoToUi or #list > 3 then
				if not c.whoKept then log(c.player, ("(the game's Who window opens: %d found)"):format(#list)) end
				c:fire("WHO_LIST_UPDATE")
			else
				for _, r in ipairs(list) do H.systemLine(c, whoLine(r)) end
				H.systemLine(c, ("%d %s total"):format(#list, #list == 1 and "player" or "players"))
			end
		end, c, "who")
	end

	-- the parts of the game the small one lacks, before the addon loads; and ears for what is said
	local function dress(c)
		prep(c)
		local api, p = c.api or c.env, c.player
		local x = byP[p]
		c.answersAlert = false
		heard(c.chatLines, function(v) log(p, v) end)
		heard(c.sounds, function() if w.hardware ~= c then log(p, "(a sound)") end end)
		local F = api.C_FriendList or {}
		api.C_FriendList = F
		F.SetWhoToUi = function(on) c.whoToUi = on and true or false end
		F.SendWho = function(q)
			if w.hardware ~= c then
				w.violations[#w.violations + 1] = p.name .. ": C_FriendList.SendWho() without a click"
				return
			end
			c.whoKept = true -- (asked by the addon, which keeps the game's window shut)
			sendWho(c, q)
		end
		F.GetNumWhoResults = function() local n = c.whoList and #c.whoList or 0 return n, n end
		F.GetWhoInfo = function(i) return c.whoList and c.whoList[i] end
		local tell = function(name) c.chatBox = "/w " .. tostring(name):gsub(" ", "-") .. " " end
		api.ChatFrame_SendTell = tell
		if type(api.ChatFrameUtil) == "table" then api.ChatFrameUtil.SendTell = tell end
		c.chatEvent = function(self, ev, ...)
			local n = #self.chatShown
			self.telling = true
			H.Client.chatEvent(self, ev, ...)
			self.telling = false
			if #self.chatShown > n then log(p, chat(ev, ...)) end
		end
	end
	-- once it is loaded: what the game writes in the middle of the screen, and its own chat lines
	local function listen(c)
		local p = c.player
		heard(c.said_, function(v) log(p, "(middle of the screen) " .. tostring(v)) end)
		local fire = c.fire
		c.fire = function(self, ev, ...)
			if ev == "CHAT_MSG_SYSTEM" and not self.telling then log(p, chat(ev, ...)) end
			if ev == "UNIT_SPELLCAST_START" and (...) == "player" then
				local id = select(3, ...)
				byP[p].casting = w.time + (id == 698 and 0.5 or (id == 5504 or id == 587) and 3 or 10)
			elseif ev:find("^UNIT_SPELLCAST_[SFI][UAN]") and (...) == "player" then byP[p].casting = nil end
			if ev == "UI_INFO_MESSAGE" or ev == "UI_ERROR_MESSAGE" then log(p, "(middle of the screen) " .. tostring((select(2, ...)))) end
			return fire(self, ev, ...)
		end
	end

	---------------------------------------------------------------------------
	-- The game's own boxes: an invite, a summon, a question, the trade, a right-click menu, the open chat line
	---------------------------------------------------------------------------

	local function click(c, fn, ...) if type(fn) == "function" then c:asClick(fn, ...) end end
	local function tradeOf(x) local t = x.p.trade return t, t and (t.a == x.p and t.b or t.a) end

	local function boxes(x)
		local c, p, out = client(x), x.p, {}
		if not c then return out end
		local function box(id, text, ...) out[#out + 1] = { id = id, text = text, buttons = { ... } } end
		if c.popups.PARTY_INVITE and p.pendingInvite then
			box("invite", p.pendingInvite.name .. " invites you to a group.",
				{ "Accept", function() c.popups.PARTY_INVITE = nil click(c, c.env.AcceptGroup) end },
				{ "Decline", function() c.popups.PARTY_INVITE = nil click(c, c.env.DeclineGroup) end })
		end
		if c.popups.CONFIRM_SUMMON and p.pendingSummon then
			local s = p.pendingSummon
			box("summon", ("%s wants to summon you to %s. The spell will be cancelled in %d seconds."):format(s.by.name, s.sub ~= "" and s.sub or s.zone, math.max(0, 120 - (w.time - s.at))),
				{ "Accept", function() click(c, c.env.C_SummonInfo.ConfirmSummon) end, not p.combat },
				{ "Cancel", function() click(c, c.env.C_SummonInfo.CancelSummon) end })
		end
		if c.popups.CONVERT_TO_RAID then
			box("raid", "Your party is full. Convert it to a raid?", { "Accept", function() w:answerConvert(c, true) end }, { "Cancel", function() w:answerConvert(c, false) end })
		end
		local more = {}
		for which in pairs(c.popups) do if type(c.env.StaticPopupDialogs[which]) == "table" then more[#more + 1] = which end end
		table.sort(more)
		for _, which in ipairs(more) do
			local d, data = c.env.StaticPopupDialogs[which], c.popups[which].data
			local b = {}
			for i, on in ipairs({ "OnAccept", "OnCancel" }) do
				if d["button" .. i] then b[i] = { d["button" .. i], function() c.popups[which] = nil click(c, d[on], {}, data, "clicked") end } end
			end
			box(which, E.words(d.text or ""), unpack(b))
		end
		local t, other = tradeOf(x)
		if t then
			local function side(q)
				local s = cash(t.money[q.name])
				for i = 1, 6 do
					local it = t.items and t.items[q.name] and t.items[q.name][i]
					if it then s = s .. ", " .. it.count .. " " .. (H.CONJURED[it.id] or "item " .. it.id) end
				end
				return s .. (t.accepted[q.name] == 1 and " (pressed Trade)" or "")
			end
			box("trade", ("TRADE WINDOW with %s. You give: %s. %s gives: %s"):format(other.name, side(p), other.first, side(other)),
				{ "Trade", function() click(c, c.env.AcceptTrade) end }, { "Cancel", function() click(c, c.env.CancelTrade) end },
				{ "your gold", nil, true, "money" })
		end
		if x.menu then
			local b = {}
			for i, it in ipairs(x.menu.items) do b[i] = { E.words(it[1]), function() x.menu = nil click(c, it[2]) end } end
			box("menu", "MENU" .. (x.menu.title and " " .. E.words(x.menu.title) or ""), unpack(b))
		end
		if c.chatBox and c.chatBox ~= "" then out[#out + 1] = { id = "chat", text = ('The chat line is open: "%s_"  (enter %s <words>)'):format(c.chatBox, p.first), buttons = {} } end
		return out
	end

	---------------------------------------------------------------------------
	-- Looking
	---------------------------------------------------------------------------

	local function number(x, key)
		if not x.ids[key] then x.n = x.n + 1 x.ids[key] = x.n x.what[x.n] = key end
		return x.ids[key]
	end
	local function tipLines(c)
		local g = S[c.env.GameTooltip]
		if not g.shown then return nil end
		local out = {}
		for _, l in ipairs(g.tipLines or {}) do out[#out + 1] = E.words(l) end
		return #out > 0 and table.concat(out, " / ") or nil
	end
	-- what a picture button says when the mouse rests on it (not while another tooltip is up; then what it said last)
	local function tips(c, sc)
		for _, it in ipairs(sc.things) do
			if #it.texts == 0 and not it.box and it.r.w > 16 then
				c.tips = c.tips or {}
				local g = c.env.GameTooltip
				if it.s.scripts.OnEnter and not S[g].shown then
					H.runScript(it.f, "OnEnter", true)
					c.tips[it.f] = tipLines(c)
					H.runScript(it.f, "OnLeave", true)
					if S[g].shown then g:Hide() end
				end
				it.tip = c.tips[it.f]
			end
		end
	end
	-- the screen now, every clickable thing numbered; a thing keeps its number as long as it lives
	local function scan(x)
		local c = client(x)
		local sc = E.scan(c)
		tips(c, sc)
		local bx = boxes(x)
		for _, b in ipairs(bx) do for i, it in ipairs(b.buttons) do it.id = number(x, b.id .. ":" .. (it[1] or i)) end end
		for _, it in ipairs(sc.things) do it.id = number(x, it.f) end
		sc.boxes = bx
		return sc
	end

	local function worldLines(x)
		local p, out = x.p, {}
		for _, r in pairs(w.rituals or {}) do
			if r.caster.zone == p.zone then
				local n = 0
				for _ in pairs(r.clicks) do n = n + 1 end
				local mine = p.group and p.group == r.caster.group
				if r.stage ~= "channel" then out[#out + 1] = (r.caster == p and "You are" or r.caster.name .. " is") .. " casting Ritual of Summoning (" .. r.target.name .. ")"
				else out[#out + 1] = ("A summoning portal by %s stands here, %d of 2 clicking%s"):format(r.caster == p and "you" or r.caster.name, n, r.caster ~= p and mine and not r.clicks[p.name] and " (portal " .. p.first .. ")" or r.clicks[p.name] and " (you are clicking)" or "") end
			end
		end
		table.sort(out)
		if p.travelCast or x.casting and x.casting > w.time then out[#out + 1] = ("You are casting, %d s left"):format(math.ceil((x.casting or w.time) - w.time)) end
		for _, q in ipairs(w.portals) do
			if q.till > w.time and q.zone == p.zone then
				out[#out + 1] = ("A portal to %s by %s stands here for %d s more%s"):format(q.to, q.by == p and "you" or q.by.name, q.till - w.time, p.group and q.by.group == p.group and " (portal " .. p.first .. " " .. q.to .. ")" or "")
			end
		end
		return out
	end
	local function class(p) return p.class:sub(1, 1) .. p.class:sub(2):lower() end
	local function about(x)
		local p, out = x.p, {}
		out[1] = ("=== %s, %s %d, in %s. %s in the purse. %s ==="):format(p.name, class(p), p.level, at(p), cash(p.money), clock())
		if not p.online then out[1] = ("=== %s is logged out ==="):format(p.name) return out end
		local bag = {}
		if p.class == "WARLOCK" then bag[#bag + 1] = (p.shards or 0) .. " Soul Shards" end
		for _, b in ipairs({ { RUNE, "Rune of Portals" }, { WATER, H.CONJURED[WATER] }, { FOOD, H.CONJURED[FOOD] } }) do
			local n = p.bag and p.bag[b[1]] or 0
			if n > 0 then bag[#bag + 1] = n .. " " .. b[2] end
		end
		if #bag > 0 then out[#out + 1] = "Bags: " .. table.concat(bag, ", ") end
		if p.combat then out[#out + 1] = "YOU ARE IN COMBAT" end
		if p.afk then out[#out + 1] = "You are marked Away" end
		if p.group then
			local m = {}
			for _, n in ipairs(p.group.members) do
				local q = w:player(n)
				m[#m + 1] = n .. (n == p.group.leader and " (leader)" or "") .. (q.online and "" or " (offline)")
			end
			out[#out + 1] = (p.group.raid and "Raid: " or "Group: ") .. table.concat(m, ", ")
		else out[#out + 1] = "No group" end
		local here = {}
		for _, q in ipairs(people) do if q ~= x and q.p.online and near(p, q.p) then here[#here + 1] = q.p.name .. " (" .. class(q.p) .. (q.p.trade and ", trading" or "") .. ")" end end
		if #here > 0 then out[#out + 1] = "Standing here: " .. table.concat(here, ", ") end
		for _, l in ipairs(worldLines(x)) do out[#out + 1] = l end
		return out
	end
	local function news(x, most)
		local out, n = {}, #x.log
		local from = math.max(1, (most and n - most + 1) or x.seen + 1)
		for i = from, n do out[#out + 1] = "  " .. x.log[i] .. (most and i > x.seen and "   <- new" or "") end
		x.seen = n
		return out
	end
	local function look(x)
		local out = about(x)
		local function add(l) out[#out + 1] = l end
		if client(x) then
			local c, sc = client(x), scan(x)
			for _, b in ipairs(sc.boxes) do
				if b.id ~= "chat" then
					local t = {}
					for _, it in ipairs(b.buttons) do
						t[#t + 1] = it[4] == "money" and ('[%d number box, %s]'):format(it.id, it[1]) or ("[%d %s]%s"):format(it.id, it[1], it[3] == false and " (grey)" or "")
					end
					add(("-- %s --"):format(b.id == "menu" and "RIGHT-CLICK MENU" or "THE GAME'S OWN BOX"))
					add("  " .. b.text .. "   " .. table.concat(t, " "))
				else add("-- CHAT LINE --") add("  " .. b.text) end
			end
			for _, l in ipairs(E.windows(c, sc)) do add(l) end
			local tip = tipLines(c)
			if tip then add("-- TOOLTIP --") add("  " .. tip) end
		end
		local ch = news(x, 10)
		if #ch > 0 then add("-- CHAT AND MESSAGES (last 10) --") for _, l in ipairs(ch) do add(l) end end
		return table.concat(out, "\n")
	end

	---------------------------------------------------------------------------
	-- Finding what a number or some words mean
	---------------------------------------------------------------------------

	local function choices(sc, covers)
		local out = {}
		for _, b in ipairs(sc.boxes) do for _, it in ipairs(b.buttons) do out[#out + 1] = ("[%d] %s"):format(it.id, it[1]) end end
		for _, it in ipairs(sc.things) do
			if not E.hidden(covers, it.f) and not (#it.texts == 0 and it.r.w <= 16 and not it.box) then
				out[#out + 1] = ("[%d] %s"):format(it.id, it.box and E.boxText(it) or it.label ~= "" and it.label or E.face(it))
			end
		end
		return #out > 0 and table.concat(out, ", ") or "nothing"
	end
	-- a widget thing { f = ... } or a button of a game box { [1] = words, [2] = what it does }
	local function target(x, text, boxesOnly)
		local sc = scan(x)
		local c = client(x)
		local covers = E.covers(c)
		text = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
		if text == "" then no("say what: a number or its words. There is: %s", choices(sc, covers)) end
		local id = tonumber(text:match("^%[?(%d+)%]?$"))
		local all = {}
		for _, b in ipairs(sc.boxes) do for _, it in ipairs(b.buttons) do all[#all + 1] = it end end
		for _, it in ipairs(sc.things) do all[#all + 1] = it end
		if id then
			for _, it in ipairs(all) do if it.id == id then return it, sc end end
			if x.what[id] then no("[%d] is not on the screen any more. There is: %s", id, choices(sc, covers)) end
		end
		local low = text:lower()
		local best, rank = {}, 9
		for _, it in ipairs(all) do
			if not (it.f and E.hidden(covers, it.f)) and not (boxesOnly and it.f and not it.box) then
				local r = 9
				local function try(t)
					t = t:lower()
					if t == low then r = math.min(r, 1) elseif t:sub(1, #low) == low then r = math.min(r, 2) elseif t:find(low, 1, true) then r = math.min(r, 3) end
				end
				if it.f then
					try(it.label)
					for _, t in ipairs(it.texts) do try(t.full) end
					if it.tip then try(it.tip) end
					for _, n in ipairs(it.art) do try(n) end
				else try(it[1]) end
				if r < rank then best, rank = { it }, r elseif r == rank and r < 9 then best[#best + 1] = it end
			end
		end
		if #best == 1 then return best[1], sc end
		if #best > 1 then
			local l = {}
			for _, it in ipairs(best) do l[#l + 1] = ("[%d] %s"):format(it.id, it.f and (it.label ~= "" and it.label or E.face(it)) .. ", " .. E.where(it.r, H.rect(c.env.UIParent)) or it[1] .. " in the game's own box") end
			no('"%s" is there %d times, use the number: %s', text, #best, table.concat(l, "; "))
		end
		for _, t in ipairs(sc.texts) do
			if t.full:lower():find(low, 1, true) then no('"%s" is only words on the screen, nothing to click. There is: %s', t.full, choices(sc, covers)) end
		end
		no('%s sees no "%s". There is: %s', x.p.first, text, choices(sc, covers))
	end
	local function called(it)
		if not it.f then return ('[%d] "%s" (the game\'s own box)'):format(it.id, it[1]) end
		return ("[%d] %s"):format(it.id, it.box and E.boxText(it) or it.label ~= "" and '"' .. it.label .. '"' .. (it.tick and " (tick)" or "") or E.face(it))
	end

	---------------------------------------------------------------------------
	-- Hands
	---------------------------------------------------------------------------

	local function pass(s) w:advance(s) end
	-- whoever walks, fights or leaves casts no longer
	local function stopCast(x)
		if w.rituals and w.rituals[x.p.name] then w:cancelRitual(x.p.name) end
		w:releasePortal(client(x) or x.p.name)
		for _, t in ipairs(w.timers) do
			if t.where == "mage cast" and client(x) and t.client == client(x) and not t.cancelled then
				t.cancelled = true
				client(x):fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-M", 0)
			end
		end
	end
	-- the mouse goes to the thing; false and why when a click there would reach something else
	local function mouse(x, it)
		local c = client(x)
		c:hoverOn(it.f)
		pass(0.3)
		if not client(x) then return false, "the screen is gone" end
		if not S[it.f] or not H.visible(it.f) then return false, "it went away under the mouse" end
		local over = P.cover(c, it.f)
		if over then
			local l = {}
			for _, o in ipairs(c.widgets) do if S[o].otype == "FontString" and E.under(o, over) and H.visible(o) and S[o].text ~= "" then l[#l + 1] = E.words(S[o].text or "") end end
			return false, ("something lies over it (%s): the click would land on that"):format(#l > 0 and table.concat(l, " ") or "no words, " .. (over:GetName() or "a frame without a name"))
		end
		return true
	end
	local function press(x, it, button)
		local c = client(x)
		if not it.f then
			if it[4] == "money" then no("that is the box for your gold: gold %s 50s", x.p.first) end
			if it[3] == false then return called(it) .. " is grey: nothing happens" end
			it[2]()
			pass(1)
			return "clicked " .. called(it)
		end
		local good, why = mouse(x, it)
		if not good then w.violations[#w.violations + 1] = called(it) .. ": " .. why return "not clicked" end
		x.menu = nil
		local n = #c.menus
		local name, was = called(it), it.enabled and S[it.f].enabled ~= false
		local ok, hit = pcall(c.clickOn, c, it.f, button)
		w.hardware = nil
		if not ok then w.violations[#w.violations + 1] = name .. ": " .. tostring(hit) end
		if #c.menus > n then x.menu = c.menus[#c.menus] end
		pass(0.7)
		if not ok then return "not clicked" end
		if ok and hit ~= it.f and not S[hit].secure and not E.under(hit, it.f) then name = name .. " (the click fell on what holds it)" end
		return (button == "RightButton" and "right-clicked " or "clicked ") .. name .. (was and "" or ": it is grey, nothing happens")
	end

	---------------------------------------------------------------------------
	-- The world
	---------------------------------------------------------------------------

	local function begin(fn)
		P.story("play", function(world)
			w = world
			local add = w.addClient -- (the stories' own, with its rules)
			w.addClient = function(self, name, o)
				o.prepare = function(_, c) dress(c) end
				local c = add(self, name, o)
				listen(c)
				return c
			end
			fn()
		end)
	end

	local CLASSES = { warlock = 1, mage = 1, priest = 1, warrior = 1, druid = 1, rogue = 1, hunter = 1, paladin = 1, shaman = 1 }
	local function join(name, cls, spot, o)
		cls = cls:upper()
		if not name:find("^%S+ %S+$") then no('"%s": people here have two names, for example Kaelin Reed', name) end
		if w:player(name) then no("%s is here already", name) end
		local x = { bot = o.bot, log = {}, seen = 0, ids = {}, what = {}, n = 0 }
		local later
		if type(spot) == "string" and not o.bot and #people == 0 then -- (the first one knows the way to places the game has no spot for)
			local ok, v = pcall(place, spot)
			if ok then spot = v else later, spot = spot, "Orgrimmar" end
		else spot = place(spot) end
		local p = w:addBot(name, { spot = spot, class = cls, level = o.level, money = o.money, declines = o.declines, acceptsInvites = not o.declines })
		x.p = p
		people[#people + 1], byP[p] = x, x
		if cls == "WARLOCK" then p.knowsRitual = true end
		p.shards = o.shards or (cls == "WARLOCK" and 10 or 0)
		if cls == "MAGE" then p.bag = { [RUNE] = o.runes or 5 } end
		if not o.bot then
			local c = w:addClient(name, { class = cls, spells = cls == "MAGE" and P.MAGE or nil, shards = p.shards })
			if o.read then c.W.db.helpSeen = { Ride = true, Drive = true, Food = true } end
			if later then w:move(name, place(later)) end
		end
		if settled then pass(8) end
		return x
	end
	local function settle() -- the game's channels come up after the login
		if settled then return end
		settled = true
		if #people == 0 then return end
		pass(20)
		t0 = w.time
		for _, x in ipairs(people) do for i, l in ipairs(x.log) do x.log[i] = l:gsub("^%S+", "0:00") end end
	end

	local PRESETS = {
		empty = "nobody",
		summon = "Kaelin Reed (Warrior) in Orgrimmar; Nyx Hollow (Warlock) at Everlook, in a group with the bots Bob Helper and Cam Helper",
		hire = "Kaelin Reed in Orgrimmar; Nyx Hollow (Warlock) alone at Ratchet; Bob Stone (Priest) and Ana Smith (Rogue) at Ratchet with Hailstone",
		mage = "Kaelin Reed and Mira Sol (Mage, 5 runes) in Orgrimmar",
		mages = "Kaelin Reed in Orgrimmar, the only one with Hailstone; the bots Selwyn Frost (Mage 60), Pim Cogwhistle (Mage 52), Tam Ridley (Mage 31) there",
		group = "Kaelin Reed at Blackrock Mountain leading Bob Helper (bot, there) and Cam Helper (in Orgrimmar); Nyx Hollow, a Warlock bot, stands at the mountain",
	}
	local function preset(name)
		local K = { read = false }
		local function b(n, c, s, lvl) return join(n, c, s, { bot = true, level = lvl }) end
		if name == "empty" then return
		elseif name == "summon" then
			join("Kaelin Reed", "warrior", "Orgrimmar", { money = 500000 })
			join("Nyx Hollow", "warlock", "Everlook", { money = 500000 })
			b("Bob Helper", "priest", "Everlook") b("Cam Helper", "druid", "Everlook")
			w:group({ "Nyx Hollow", "Bob Helper", "Cam Helper" })
		elseif name == "hire" then
			join("Kaelin Reed", "warrior", "Orgrimmar", { money = 500000 })
			join("Nyx Hollow", "warlock", "Ratchet", { money = 500000 })
			join("Bob Stone", "priest", "Ratchet", { money = 500000 })
			join("Ana Smith", "rogue", "Ratchet", { money = 500000 })
		elseif name == "mage" then
			join("Kaelin Reed", "warrior", "Orgrimmar", { money = 500000 })
			join("Mira Sol", "mage", "Orgrimmar", { money = 500000 })
		elseif name == "mages" then
			join("Kaelin Reed", "warrior", "Orgrimmar", { money = 500000 })
			b("Selwyn Frost", "mage", "Orgrimmar", 60) b("Pim Cogwhistle", "mage", "Orgrimmar", 52) b("Tam Ridley", "mage", "Orgrimmar", 31)
		elseif name == "group" then
			join("Kaelin Reed", "warrior", "Blackrock Mountain", { money = 500000 })
			b("Bob Helper", "priest", "Blackrock Mountain")
			join("Cam Helper", "druid", "Orgrimmar", { money = 500000 })
			b("Nyx Hollow", "warlock", "Blackrock Mountain")
			w:group({ "Kaelin Reed", "Bob Helper", "Cam Helper" })
		end
		return K
	end

	---------------------------------------------------------------------------
	-- Commands. Each gives the words of its result, and the person whose screen it was about.
	---------------------------------------------------------------------------

	local DO, HELP, order = {}, {}, {}
	local function command(names_, usage, fn, setup)
		local first
		for n in names_:gmatch("%S+") do
			first = first or n
			DO[n] = { fn = fn, setup = setup, usage = usage, name = first }
		end
		order[#order + 1], HELP[first] = first, usage
	end

	command("world", "world <preset>: " .. "empty, summon, hire, mage, mages, group", function(a)
		if #people > 0 then no("world goes on the first line") end
		local k = (a[1] or ""):lower()
		if not PRESETS[k] then
			local l = {}
			for n, t in pairs(PRESETS) do l[#l + 1] = "  " .. n .. ": " .. t end
			table.sort(l)
			no("world <preset>, one of:\n%s", table.concat(l, "\n"))
		end
		preset(k)
		return PRESETS[k]
	end, true)

	command("person", "person <Name Surname> <class> <place> [money=50g] [level=60] [shards=10] [runes=5] [bot] [declines] [read]", function(a)
		local i
		for n, v in ipairs(a) do if CLASSES[v:lower()] then i = n break end end
		if not i or i < 2 then no("person <Name Surname> <class> <place>. Classes: warlock, mage, priest, warrior, druid, rogue, hunter, paladin, shaman") end
		local o, spot = { money = 500000 }, {}
		for n = i + 1, #a do
			local k, v = a[n]:match("^(%a+)=(.+)$")
			local word = a[n]:lower()
			if k == "money" then o.money = money(v) elseif k == "level" or k == "shards" or k == "runes" then o[k] = tonumber(v) or no("%s=<number>", k)
			elseif k then no("person knows money=, level=, shards= and runes=, not %s=", k)
			elseif word == "bot" or word == "declines" or word == "read" then o[word] = true
			else spot[#spot + 1] = a[n] end
		end
		local x = join(table.concat(a, " ", 1, i - 1), a[i], table.concat(spot, " "), o)
		return ("%s, %s %d, stands in %s%s"):format(x.p.name, class(x.p), x.p.level, at(x.p), o.bot and " (a bot: no Hailstone)" or "")
	end, true)

	command("group", "group A, B, C (the first leads)", function(a)
		local list = {}
		for part in (rest(a, 1) .. ","):gmatch("%s*(.-)%s*,") do
			if part ~= "" then
				local words = {}
				for v in part:gmatch("%S+") do words[#words + 1] = v end
				local x = person(words, 1, "group")
				if x.p.group then no("%s is in a group already", x.p.name) end
				list[#list + 1] = x.p.name
			end
		end
		if #list < 2 then no("group A, B, C: at least two") end
		w:group(list)
		if settled then pass(1) end
		return table.concat(list, ", ") .. " are in a group; " .. list[1] .. " leads"
	end, true)

	command("look l", "look <who> (without a name: everyone)", function(a)
		if a[1] then
			local x = person(a, 1)
			return look(x), nil, true
		end
		local out = {}
		for _, x in ipairs(people) do if not x.bot then out[#out + 1] = look(x) end end
		return table.concat(out, "\n\n"), nil, true
	end)

	local function onThing(button) return function(a)
		local x, i = person(a, 1)
		screen(x)
		return x.p.first .. " " .. press(x, (target(x, rest(a, i))), button), x
	end end
	command("click c", "click <who> <number or words>", onThing("LeftButton"))
	command("rightclick rc", "rightclick <who> <number or words>", onThing("RightButton"))

	command("hover h", "hover <who> <number or words>", function(a)
		local x, i = person(a, 1)
		screen(x)
		local it = target(x, rest(a, i))
		if not it.f then return "the mouse is on " .. called(it), x end
		local good, why = mouse(x, it)
		pass(0.5)
		if not good then w.violations[#w.violations + 1] = called(it) .. ": " .. why end
		return x.p.first .. "'s mouse is on " .. called(it), x
	end)

	command("type t", "type <who> <number of the box, or gold | silver> <words> (replaces what is in the box; Enter is a command of its own)", function(a)
		local x, i = person(a, 1)
		local c = screen(x)
		local it, sc
		local words = rest(a, i + 1)
		local typing = false -- (a number alone goes into the box with the cursor)
		if a[i] and not a[i + 1] then for _, o in ipairs(scan(x).things) do typing = typing or o.box and S[o.f].focus == true end end
		if not typing and tonumber((a[i] or ""):match("^%[?(%d+)%]?$")) then it, sc = target(x, a[i]) else
			-- no number: a box by its own words or its coin (gold, silver), else the box with the cursor, else the only one
			sc = scan(x)
			local all, l, said = {}, {}, {}
			for _, t in ipairs(sc.things) do
				if t.box then
					all[#all + 1] = t
					l[#l + 1] = ("[%d] %s"):format(t.id, E.boxText(t))
					if t.s.focus then it = t end
					if a[i + 1] and E.boxText(t):lower():gsub('".-"', "", 1):find((a[i] or ""):lower(), 1, true) then said[#said + 1] = t end
				end
			end
			if #said > 1 then no('more than one box says "%s", use the number: %s', a[i], table.concat(l, ", ")) end
			words = rest(a, #said == 1 and i + 1 or i)
			it = said[1] or it or #all == 1 and all[1] or nil
			if not it then no("which box? type %s <number> <words>. Boxes: %s", x.p.first, #l > 0 and table.concat(l, ", ") or "none on the screen") end
		end
		if it[4] == "money" then return DO.gold.fn({ x.p.first, x.p.surname, words }) end
		if not it.box then no("%s is no box to type in", called(it)) end
		words = words:gsub('^"(.*)"$', "%1")
		local good, why = mouse(x, it)
		if not good then w.violations[#w.violations + 1] = called(it) .. ": " .. why return "not typed", x end
		local ok, err = pcall(c.clickOn, c, it.f)
		w.hardware = nil
		if not ok then w.violations[#w.violations + 1] = called(it) .. ": " .. tostring(err) return "not typed", x end
		local text = words
		if it.s.numeric then text = text:gsub("%D", "") end
		if (it.s.maxLetters or 0) > 0 then text = text:sub(1, it.s.maxLetters) end
		-- one letter after the other, as fingers do it
		c:type(it.f, "", false)
		for n = 1, #text do
			if not client(x) or not S[it.f] or not S[it.f].focus then break end
			c:type(it.f, text:sub(1, n), false)
			pass(0.05)
		end
		pass(0.5)
		return ('%s typed "%s" into [%d]%s'):format(x.p.first, text, it.id, text ~= words and ("; the box did not take all of \"" .. words .. '"') or ""), x
	end)

	command("enter", "enter <who> [words]: the Enter key; with an open chat line it sends it, with the words added", function(a)
		local x, i = person(a, 1)
		local c = screen(x)
		if c.chatBox and c.chatBox ~= "" then
			c.chatBox = c.chatBox .. rest(a, i)
			local line = c.chatBox
			if not c:enter() then return "the game does not take that line: " .. line, x end
			pass(1)
			return x.p.first .. " sent: " .. line, x
		end
		local f = c.focusedEdit
		if not (f and S[f] and S[f].focus and H.visible(f)) then no("no box has the cursor. Type into one first; to say something: whisper, say") end
		w.hardware = c
		H.runScript(f, "OnEnterPressed")
		w.hardware = nil
		pass(0.7)
		return x.p.first .. " pressed Enter", x
	end)
	command("tab", "tab <who>: the Tab key, to the next box", function(a)
		local x = person(a, 1)
		local c = screen(x)
		local f = c.focusedEdit
		if not (f and S[f] and S[f].focus and H.visible(f)) then no("no box has the cursor") end
		w.hardware = c
		H.runScript(f, "OnTabPressed")
		w.hardware = nil
		pass(0.3)
		return x.p.first .. " pressed Tab", x
	end)
	command("esc escape", "esc <who>: the Escape key", function(a)
		local x = person(a, 1)
		local c = screen(x)
		if x.menu then x.menu = nil return "the menu is shut", x end
		if c.chatBox then c.chatBox = nil return "the chat line is shut", x end
		local f = c.focusedEdit
		if f and S[f] and S[f].focus and H.visible(f) then
			w.hardware = c
			H.runScript(f, "OnEscapePressed")
			w.hardware = nil
		elseif x.p.trade then click(c, c.env.CancelTrade)
		else c:pressEscape() end
		pass(0.5)
		return x.p.first .. " pressed Escape", x
	end)

	command("pick", "pick <who> <line of the open right-click menu>", function(a)
		local x, i = person(a, 1)
		screen(x)
		if not x.menu then no("no menu is open: rightclick (or click) something that has one") end
		local low, l = rest(a, i):lower(), {}
		for _, b in ipairs(boxes(x)) do
			if b.id == "menu" then
				for _, exact in ipairs({ true, false }) do
					for _, it in ipairs(b.buttons) do
						if exact and it[1]:lower() == low or not exact and low ~= "" and it[1]:lower():find(low, 1, true) then
							it[2]()
							pass(1)
							return x.p.first .. ' picked "' .. it[1] .. '"', x
						end
						if exact then l[#l + 1] = it[1] end
					end
				end
			end
		end
		no("the menu has: %s", table.concat(l, ", "))
	end)

	command("scroll", "scroll <who> up|down [notches] [number or words of something in the list]", function(a)
		local x, i = person(a, 1)
		local c = screen(x)
		local dir = (a[i] or ""):lower()
		if dir ~= "up" and dir ~= "down" then no("scroll %s up|down [notches] [what is in the list]", x.p.first) end
		local n = tonumber(a[i + 1])
		local what = rest(a, n and i + 2 or i + 1)
		local on
		if what ~= "" then on = target(x, what).f else
			local sc = scan(x)
			for _, b in ipairs(sc.bars) do
				local lo, hi = b.f:GetMinMaxValues()
				if hi > lo then
					if on then no("more than one list can scroll: scroll %s %s %d <something in the list>", x.p.first, dir, n or 3) end
					on = S[b.f].parent and H.rect(S[b.f].parent).w > 40 and S[b.f].parent or b.f
				end
			end
			if not on then no("no list here can scroll") end
		end
		if not on then no("nothing to scroll there") end
		for _ = 1, math.min(100, n or 3) do
			w.hardware = c
			local got = c:wheelOn(on, dir == "up" and 1 or -1)
			w.hardware = nil
			if not got then no("nothing there takes the mouse wheel") end
			pass(0.1)
		end
		pass(0.4)
		return x.p.first .. " scrolled " .. dir, x
	end)

	command("slash", "slash <who> /hail", function(a)
		local x, i = person(a, 1)
		local c = screen(x)
		local line = rest(a, i)
		if line:sub(1, 1) ~= "/" then line = "/" .. line end
		local cmd, arg = line:match("^(/%S+)%s*(.*)$")
		cmd = cmd and cmd:lower()
		if cmd == "/reload" then return DO.reload.fn({ x.p.first, x.p.surname }) end
		if cmd == "/who" then return DO.who.fn({ x.p.first, x.p.surname, arg }) end
		if cmd == "/w" or cmd == "/whisper" or cmd == "/t" or cmd == "/tell" then
			local to, text = arg:match("^(%S+)%s+(.+)$")
			if not to then no("/w Name-Surname words") end
			return DO.whisper.fn({ x.p.first, x.p.surname, (to:gsub("%-.*", "")), text })
		end
		local n = #c.menus
		local ok, err = pcall(c.slash, c, line)
		w.hardware = nil
		if not ok then no("the game knows no %s", tostring(line)) end
		if #c.menus > n then x.menu = c.menus[#c.menus] end
		pass(1)
		return x.p.first .. " typed " .. line, x
	end)

	command("wait", "wait <seconds> [<who> <words>] (with words: at most that long, until they are on the screen)", function(a)
		local n = tonumber(((a[1] or ""):gsub("s$", "")))
		if not n or n < 0 or n > 7200 then no("wait <seconds>, for example wait 30") end
		if a[2] then
			local x, i = person(a, 2)
			screen(x)
			if (a[i] or ""):lower() == "sees" then i = i + 1 end
			local low = rest(a, i):lower()
			if low == "" then no("wait <seconds> <who> <words to wait for>") end
			for s = 0, n do
				local c = client(x)
				if c then
					local sc = scan(x)
					for _, t in ipairs(sc.texts) do if t.full:lower():find(low, 1, true) then return ('after %d s %s sees "%s"'):format(s, x.p.first, t.full), x end end
					for _, b in ipairs(sc.boxes) do if b.text:lower():find(low, 1, true) then return ("after %d s %s sees: %s"):format(s, x.p.first, b.text), x end end
				end
				if s < n then pass(1) end
			end
			return ('%s still sees no "%s" after %d s'):format(x.p.first, rest(a, i), n), x
		end
		pass(n)
		local out = { ("%g s pass (%s)"):format(n, clock()) }
		for _, x in ipairs(people) do
			if not x.bot then
				local l = news(x)
				if #l > 0 then out[#out + 1] = x.p.name .. " heard:" for _, v in ipairs(l) do out[#out + 1] = v end end
			end
		end
		return table.concat(out, "\n")
	end)

	command("move", "move <who> <place>", function(a)
		local x, i = person(a, 1)
		local to = place(rest(a, i))
		stopCast(x)
		if x.p.trade then w:tradeCancel(x.p) end
		w:move(x.p.name, to)
		pass(1)
		return ("%s is in %s now"):format(x.p.name, at(x.p)), x
	end)

	command("reload", "reload <who>", function(a)
		local x = person(a, 1)
		screen(x)
		stopCast(x)
		w:reload(screen(x))
		x.menu = nil
		pass(3)
		return x.p.first .. " reloaded", x
	end)
	command("logout", "logout <who>", function(a)
		local x = person(a, 1)
		if not x.p.online then no("%s is logged out already", x.p.name) end
		stopCast(x)
		if client(x) then w:logout(client(x)) else x.p.online = false if x.p.trade then w:tradeCancel(x.p) end end
		x.menu, x.gone = nil, x.p.group
		if x.p.group then
			w:unitEvent(x.p, "UNIT_CONNECTION", false)
			w:rosterChanged(x.p.group)
		end
		pass(1)
		return x.p.first .. " is logged out"
	end)
	command("login", "login <who>", function(a)
		local x = person(a, 1)
		if x.p.online then no("%s is online", x.p.name) end
		x.p.online = true
		if not x.bot then w:addClient(x.p.name, { saved = w.savedOf and w.savedOf[x.p.name], class = x.p.class }) end
		if x.p.group then
			w:unitEvent(x.p, "UNIT_CONNECTION", true)
			w:rosterChanged(x.p.group)
		end
		pass(8)
		return x.p.first .. " is back", x
	end)
	local function onOff(v, now)
		v = (v or ""):lower()
		if v == "on" then return true elseif v == "off" then return false elseif v == "" then return not now end
		no("on or off")
	end
	command("combat", "combat <who> on|off", function(a)
		local x, i = person(a, 1)
		local on = onOff(a[i], x.p.combat)
		if on ~= x.p.combat then
			if client(x) then if on then w:enterCombat(client(x)) else w:leaveCombat(client(x)) end else x.p.combat = on end
			if on then stopCast(x) end
		end
		pass(1)
		return x.p.first .. (on and " is in combat" or " is out of combat"), x
	end)
	command("afk", "afk <who> on|off", function(a)
		local x, i = person(a, 1)
		x.p.afk = onOff(a[i], x.p.afk) or nil
		if client(x) then client(x):fire("PLAYER_FLAGS_CHANGED", "player") end
		pass(1)
		return x.p.first .. (x.p.afk and " is Away" or " is no longer Away"), x
	end)

	---------------------------------------------------------------------------
	-- What people do in the game itself
	---------------------------------------------------------------------------

	command("invite", "invite <who> <whom>: the game's own /invite", function(a)
		local x, i = person(a, 1)
		local y = person(a, i, "whom")
		w:invite(hand(x), y.p.name)
		pass(1.5)
		return x.p.first .. " invited " .. y.p.name, x
	end)
	local function answer(yes) return function(a)
		local x, i = person(a, 1)
		local what = (a[i] or ""):lower()
		local p, has = x.p, {}
		if p.pendingInvite then has[#has + 1] = "invite" end
		if p.pendingSummon then has[#has + 1] = "summon" end
		if p.trade then has[#has + 1] = "trade" end
		if client(x) and client(x).popups.CONVERT_TO_RAID then has[#has + 1] = "raid" end
		if what == "" then
			if #has == 0 then no("nothing waits for an answer from %s", p.first) end
			if #has > 1 then no("%s has more than one thing open: %s %s %s", p.first, yes and "accept" or "decline", p.first, table.concat(has, " | ")) end
			what = has[1]
		end
		local there = false
		for _, h in ipairs(has) do if h == what then there = true end end
		if not there then no("%s has no %s to answer. Open: %s", p.first, what, #has > 0 and table.concat(has, ", ") or "nothing") end
		local c = client(x)
		if what == "trade" then
			if yes then
				if c then click(c, c.env.AcceptTrade) else w:tradeAccept(p) end
			elseif c then click(c, c.env.CancelTrade) else w:tradeCancel(p) end
		elseif c then
			local done
			for _, b in ipairs(boxes(x)) do
				if b.id == what then
					local it = b.buttons[yes and 1 or 2]
					if it[3] == false then no("Accept is grey: %s is in combat", p.first) end
					it[2]()
					done = true
				end
			end
			if not done then no("the game shows %s no %s box now (Hailstone has answered it?)", p.first, what) end
		elseif what == "summon" then w:answerSummon(p.name, yes)
		else no("bots answer by themselves") end
		pass(what == "summon" and yes and 5 or 1.5)
		local more = what == "summon" and yes and ", and is in " .. at(p) or ""
		return ("%s %s the %s%s"):format(p.first, yes and "accepted" or "declined", what, more), x
	end end
	command("accept", "accept <who> [invite|summon|trade|raid]", answer(true))
	command("decline", "decline <who> [invite|summon|trade|raid]", answer(false))

	command("portal", "portal <who> [city]: clicks the Warlock's portal, or walks through a Mage's", function(a)
		local x, i = person(a, 1)
		local p, city = x.p, rest(a, i):lower()
		if city == "" then
			for _, r in pairs(w.rituals or {}) do
				if r.stage == "channel" and r.caster.zone == p.zone then
					if r.caster == p then no("%s holds that portal: two others have to click it", p.first) end
					if not p.group or p.group ~= r.caster.group then no("%s is not in %s's group: the game does not let them click", p.first, r.caster.first) end
					if r.clicks[p.name] then no("%s is clicking already", p.first) end
					w:clickPortal(client(x) or p.name)
					pass(1)
					return p.first .. " clicked the summoning portal", x
				end
			end
		end
		local other
		for _, q in ipairs(w.portals) do
			if q.till > w.time and q.zone == p.zone and (city == "" or q.to:lower():find(city, 1, true)) then
				if p.group and q.by.group == p.group then
					w:move(p.name, q.to)
					pass(3)
					return p.first .. " went through the portal and is in " .. at(p), x
				end
				other = q
			end
		end
		no(other and "that portal is for %s's group only" or "no portal stands where %s is" , other and other.by.first or p.first)
	end)
	command("cast", "cast <who> summon <name>, or cast <who> portal <city>: the spell from the game's own bars", function(a)
		local x, i = person(a, 1)
		local p, kind = x.p, (a[i] or ""):lower()
		if kind == "summon" then
			local y = person(a, i + 1, "whom")
			if p.class ~= "WARLOCK" then no("%s is no Warlock", p.first) end
			local n = w.casts
			w:botCast(p.name, y.p.name)
			pass(1)
			return w.casts > n and p.first .. " summons " .. y.p.name .. ": two others have to click the portal" or "the cast fails (same group? shards? combat? already here?)", x
		elseif kind == "portal" then
			if p.class ~= "MAGE" then no("%s is no Mage", p.first) end
			local city
			for _, n in ipairs({ "Orgrimmar", "Undercity", "Thunder Bluff" }) do if n:lower():find(rest(a, i + 1):lower(), 1, true) then city = n end end
			if not city then no("portals go to Orgrimmar, Undercity and Thunder Bluff") end
			local runes = p.bag and p.bag[RUNE] or 0
			if runes < 1 then return p.first .. " has no Rune of Portals: the cast fails", x end
			if client(x) then w:cast(client(x), "Portal: " .. city) else
				w:after(10, function()
					p.bag[RUNE] = p.bag[RUNE] - 1
					w.portals[#w.portals + 1] = { by = p, zone = p.zone, to = city, till = w.time + 60 }
				end)
			end
			pass(10.5)
			return p.first .. " cast Portal: " .. city, x
		end
		no("cast %s summon <name>, or cast %s portal <city>", p.first, p.first)
	end)

	command("trade", "trade <who> <with whom>", function(a)
		local x, i = person(a, 1)
		local y = person(a, i, "with whom")
		if x.p.zone ~= y.p.zone then no("%s is in %s, %s in %s: too far to trade", x.p.first, at(x.p), y.p.first, at(y.p)) end
		if not w:openTrade(x.p, y.p) then no("one of them is trading with somebody else") end
		pass(1)
		return x.p.first .. " and " .. y.p.first .. " have the trade window open", x
	end)
	command("gold", "gold <who> <sum>: puts gold into the open trade", function(a)
		local x, i = person(a, 1)
		if not x.p.trade then no("%s has no trade window open", x.p.first) end
		local v = money(rest(a, i))
		if v > x.p.money then no("%s has only %s", x.p.first, cash(x.p.money)) end
		w:tradeMoney(x.p, v)
		pass(0.7)
		return x.p.first .. " put " .. cash(v) .. " into the trade", x
	end)
	command("put", "put <who> <number> water|food|runes: puts items into the open trade", function(a)
		local x, i = person(a, 1)
		local n, id = tonumber(a[i]), GIVE[(a[i + 1] or ""):lower()]
		if not n or not id then no("put %s 20 water", x.p.first) end
		if not x.p.trade then no("%s has no trade window open", x.p.first) end
		if (x.p.bag and x.p.bag[id] or 0) < n then no("%s has only %d (bag %s 20 %s gives some)", x.p.first, x.p.bag and x.p.bag[id] or 0, x.p.first, a[i + 1]) end
		local items = x.p.trade.items and x.p.trade.items[x.p.name] or {}
		local slot = 1
		while items[slot] do slot = slot + 1 end
		while n > 0 and slot <= 6 do
			w:tradeItem(x.p, slot, id, math.min(20, n))
			n, slot = n - 20, slot + 1
		end
		pass(0.7)
		return x.p.first .. " put it into the trade", x
	end)

	command("whisper w", "whisper <who> <to whom> <words>", function(a)
		local x, i = person(a, 1)
		local y, j = person(a, i, "to whom")
		local text = rest(a, j)
		if text == "" then no("whisper %s %s <words>", x.p.first, y.p.first) end
		if x.bot then if client(y) then w:botWhisper(x.p.name, client(y), text) else w.whispers[#w.whispers + 1] = { from = x.p.name, to = y.p.name, text = text, how = "user", at = w.time } end
		else w:whisper(screen(x), y.p.name, text, "user") end
		log(y.bot and y.p or nil, ("[%s] whispers: %s"):format(x.p.name, text))
		pass(1)
		return ("%s to %s: %s"):format(x.p.first, y.p.first, text), not x.bot and x or nil
	end)
	command("say", "say <who> [trade|party|general] <words>: chat; trade is the channel of the city", function(a)
		local x, i = person(a, 1)
		local k = (a[i] or ""):lower()
		local chan = k == "trade" and "Trade" or k == "general" and "General" or nil
		if chan or k == "party" then i = i + 1 end
		local text = rest(a, i)
		if text == "" then no("say %s <words>", x.p.first) end
		if k == "party" then if not w:groupSay(x.p.name, text, x.p.group and x.p.group.raid and "RAID" or "PARTY") then no("%s is in no group", x.p.first) end
		else w:publicLine(x.p.name, x.p.faction, text, chan and "CHANNEL" or "SAY", chan, "user", client(x)) end
		pass(1)
		return ("%s%s: %s"):format(x.p.first, chan and " in " .. chan or k == "party" and " to the group" or " says", text), not x.bot and x or nil
	end)
	command("who", 'who <who> <question>: the game\'s /who, for example who Kaelin c-"Mage" z-"Orgrimmar"', function(a)
		local x, i = person(a, 1)
		local list = whoList(x.p, rest(a, i))
		local out = {}
		for _, r in ipairs(list) do out[#out + 1] = "  " .. whoLine(r) end
		out[#out + 1] = ("  %d players total"):format(#list)
		return table.concat(out, "\n")
	end)
	command("leavegroup leave", "leavegroup <who>", function(a)
		local x = person(a, 1)
		if not x.p.group then no("%s is in no group", x.p.first) end
		w:leave(x.p.name)
		pass(1)
		return x.p.first .. " left the group", x
	end)
	command("kick", "kick <who> <whom>: the leader removes somebody", function(a)
		local x, i = person(a, 1)
		local y = person(a, i, "whom")
		if not x.p.group or x.p.group.leader ~= x.p.name then no("%s leads no group", x.p.first) end
		if y.p.group ~= x.p.group then no("%s is not in that group", y.p.first) end
		w:uninvite(hand(x), y.p.name)
		pass(1)
		return x.p.first .. " removed " .. y.p.name, x
	end)
	local function bags(x)
		if client(x) then client(x):fire("BAG_UPDATE", 0) client(x):fire("BAG_UPDATE_DELAYED") end
		pass(1)
	end
	command("shards", "shards <who> <number>", function(a)
		local x, i = person(a, 1)
		x.p.shards = tonumber(a[i]) or no("shards %s <number>", x.p.first)
		bags(x)
		return x.p.first .. " has " .. x.p.shards .. " Soul Shards", x
	end)
	command("runes", "runes <who> <number>", function(a)
		local x, i = person(a, 1)
		x.p.bag = x.p.bag or {}
		x.p.bag[RUNE] = tonumber(a[i]) or no("runes %s <number>", x.p.first)
		bags(x)
		return x.p.first .. " has " .. x.p.bag[RUNE] .. " runes", x
	end)

	command("bag", "bag <who> <number> water|food|runes: has that many in the bags", function(a)
		local x, i = person(a, 1)
		local n, id = tonumber(a[i]), GIVE[(a[i + 1] or ""):lower()]
		if not n or not id then no("bag %s 20 water", x.p.first) end
		x.p.bag = x.p.bag or {}
		x.p.bag[id] = n
		bags(x)
		return ("%s has %d %s"):format(x.p.first, n, a[i + 1]:lower()), x
	end)

	command("shot", "shot <who> <file.png>: a picture of Hailstone's windows (the game's own boxes are not on it)", function(a)
		local x, i = person(a, 1)
		local c, png = screen(x), rest(a, i):gsub("\\", "/"):gsub("^/(%a)/", "%1:/")
		if png == "" then no("shot %s <file.png>", x.p.first) end
		if not png:lower():find("%.png$") then png = png .. ".png" end
		if not SHOOT then return "(the picture is drawn when this is the last line, or with --all)" end
		if not ART then no("no game art: set HAIL_ART to its folder") end
		local dump = png .. ".dump"
		require("lib.draw")(H, c, dump)
		io.stdout:flush()
		local pipe = io.popen(('python "%s/../tools/draw.py" "%s" "%s" "%s" 2>&1'):format(DIR, dump, png, ART))
		local said = pipe:read("*a")
		pipe:close()
		os.remove(dump)
		local f = io.open(png, "rb")
		if not f then return "no picture: " .. said:sub(-400) end
		f:close()
		return "drawn: " .. png
	end)

	command("help", "help", function()
		local l = {}
		for _, n in ipairs(order) do l[#l + 1] = "  " .. HELP[n] end
		return "Commands:\n" .. table.concat(l, "\n"), nil, true
	end, true)

	---------------------------------------------------------------------------
	-- The session
	---------------------------------------------------------------------------

	local bad = { e = 0, v = 0 }
	-- what broke since the last call
	local function broken()
		local out = {}
		while bad.e < #w.errors do
			bad.e = bad.e + 1
			local t = tostring(w.errors[bad.e])
			out[#out + 1] = "Lua error: " .. (t:match("^(.-)\nstack traceback") or t) .. "\n" .. (t:match("stack traceback:\n(.-\n.-\n.-\n.-)\n") or "")
		end
		while bad.v < #w.violations do
			bad.v = bad.v + 1
			out[#out + 1] = tostring(w.violations[bad.v])
		end
		for _, l in ipairs(H.forbiddenLeft and H.forbiddenLeft() or {}) do
			if not bad[l] then bad[l] = true out[#out + 1] = "forbidden in this client: " .. l end
		end
		for f, kind in pairs(w.missingFiles) do if not bad[f] then bad[f] = true out[#out + 1] = "a " .. kind .. " file that does not exist: " .. f end end
		for _, x in ipairs(people) do
			local c = client(x)
			if c and c.W then
				if c.W.lastError and c.W.lastError ~= c.lastSaid then c.lastSaid = c.W.lastError out[#out + 1] = x.p.name .. ": the addon caught an error: " .. tostring(c.W.lastError) end
				local L = c.W.Locale
				for _, k in ipairs(type(L) == "table" and L.fallbacks or {}) do if not bad["l" .. k] then bad["l" .. k] = true out[#out + 1] = x.p.name .. ": a text could not be filled in: " .. k end end
			end
		end
		return out
	end

	local todo = {}
	for i, l in ipairs(LINES) do
		l = l:gsub("^%s*>?%s*", ""):gsub("%s+$", "")
		if l ~= "" and l:sub(1, 1) ~= "#" then todo[#todo + 1] = { i = i, text = l } end
	end
	if #todo == 0 then
		io.write("The session file is empty. Start with: world summon   (or: help)\n")
		return
	end
	local trouble = {}
	begin(function()
		for n, line in ipairs(todo) do
			local last = n == #todo
			SHOOT = last or ALL
			local words = {}
			for v in line.text:gmatch("%S+") do words[#words + 1] = v end
			local name = table.remove(words, 1):lower():gsub("^/", "")
			local cmd = DO[name]
			local said, x, whole
			if not cmd then
				said = ('?? line %d: no command "%s". There is: %s'):format(line.i, name, table.concat(order, ", "))
			else
				local ok, a, b, d = xpcall(function()
					if not cmd.setup then settle() end
					return cmd.fn(words)
				end, function(e) if type(e) == "table" then return e end return debug.traceback(tostring(e), 2) end)
				w.hardware = nil
				if ok then said, x, whole = a, b, d
				elseif type(a) == "table" then said = "?? line " .. line.i .. ": " .. a.no .. (cmd.setup and "" or "")
				else said = ("?? line %d: the simulator broke (tests/lib/play.lua, not Hailstone): %s"):format(line.i, a) end
				if not ok and type(a) == "table" and #words == 0 then said = said .. "\n   " .. cmd.usage end
			end
			if x and not client(x) then x = nil end
			-- (numbers are given on every run alike, whether the screen is printed or not)
			local picture = x and look(x)
			local out = broken()
			if said and said:sub(1, 2) == "??" and not last then trouble[#trouble + 1] = { line = line, text = (said:gsub("^%?%? line %d+: ", "")), mistake = true } end
			for _, t in ipairs(out) do trouble[#trouble + 1] = { line = line, text = t } end
			if ALL or last then
				if ALL then io.write("> ", line.text, "\n") end
				io.write(said or "done", "\n")
				for _, t in ipairs(out) do io.write("!! ", (t:gsub("\n", "\n   ")), "\n") end
				if last and picture and not whole then io.write(picture, "\n") end
				if ALL then io.write("\n") end
			end
			if last and not ALL and #trouble > #out then
				io.write("\nEarlier lines with trouble (--all shows everything):\n")
				for i = 1, math.min(8, #trouble - #out) do
					local t = trouble[i]
					io.write(("  %s line %d, %s: %s\n"):format(t.mistake and "??" or "!!", t.line.i, t.line.text, t.text:match("[^\n]*"):sub(1, 200)))
				end
			end
			io.stdout:flush()
		end
	end)
end
