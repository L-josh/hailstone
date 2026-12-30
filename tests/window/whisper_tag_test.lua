-- "[Hailstone]" in front of every whisper Hailstone sends: always, once, never too long; and what a player types stays theirs.
local T = ...
local H, eq, ok = T.H, T.eq, T.ok
local P = require("stories.lib")(T)
local press, sees, mustSee, soon, never = P.press, P.sees, P.mustSee, P.soon, P.never
local TAG = "[Hailstone] "
-- as long as the game lets a name be: twelve letters and twelve letters
local NYX, KAE, ZED, BOB, CAM = "Nyxandariela Hollowmanter", "Kaelinworthy Reedbottomsy", "Zedrikarnath Watcherstone", "Bob Helper", "Cam Helper"
local MIRA = "Mirabellanne Solarianders"
local CREW = { BOB, CAM }
local LONGEST = "Temple of Atal'Hakkar"

-- every whisper of somebody with Hailstone that they did not type
local function sent(w, from)
	local out = {}
	for _, x in ipairs(w.whispers) do
		local p = w:player(x.from)
		if p and p.client and x.how ~= "user" and (not from or x.from == from) then out[#out + 1] = x end
	end
	return out
end
local function tagged(w, least)
	local all = sent(w)
	ok(#all >= least, "whispers sent: " .. #all .. ", at least " .. least)
	for _, x in ipairs(all) do
		local _, n = x.text:gsub("%[[Hh]ailstone%]", "")
		ok(x.text:sub(1, #TAG) == TAG and n == 1, x.from .. " to " .. x.to .. ": " .. x.text)
		ok(#x.text <= 255, #x.text .. " bytes: " .. x.text)
	end
	for _, m in ipairs(w.macros) do ok(#m.text <= 255, "a macro of " .. #m.text .. " bytes: " .. m.text) end
	return all
end
local function has(w, to, words)
	for _, x in ipairs(w:whispersTo(to)) do if x.text:find(words, 1, true) then return x end end
	error("nobody whispered " .. to .. " \"" .. words .. "\"", 2)
end
-- in and out of English
local function both(name, fn)
	P.story("whisper tag: " .. name, function(w) fn(w) end)
	P.story("whisper tag: " .. name .. ", on German clients", function(w)
		w:setLocale("deDE")
		fn(w, true)
	end)
end
-- open at Ratchet with two clickers, by the addon's own calls (the buttons' words are German on a German client)
local function open(w, name, o)
	local d = P.join(w, name, "WARLOCK", "Ratchet", o)
	for _, n in ipairs(CREW) do P.bot(w, n, "PRIEST", "Ratchet") end
	w:group({ name, BOB, CAM })
	w:advance(20)
	for _, n in ipairs(CREW) do d.W.Drive.AddPlainHelper(n) end
	ok(d.W.Driver.SetOnline(true), "open")
	w:advance(20)
	return d
end
local function big(d)
	press(d, d.env.HailstoneDriveButton)
	d.world:advance(1)
end

both("a rider books, cancels, books again, flies, pays and thanks", function(w)
	local d = open(w, NYX)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	r.W.UI.Open("Ride")
	w:advance(70)
	local UI = r.W.UIMod("UI.Ride")
	local function book()
		if not (UI.people.rows[1] and UI.people.rows[1]:IsVisible()) then press(r, UI.list.rows[1]) w:advance(1) end
		press(r, "^50|T")
		w:advance(1)
	end
	book()
	ok(r.W.ride, "booked")
	has(w, NYX, "WTB summon to Ratchet for 50s")
	press(r, "^" .. r.W.L["Cancel"] .. "$")
	w:advance(2)
	if r.player.group then w:leave(KAE) end
	w:advance(700) -- (a Warlock does not take the same rider back at once)
	if r.W.ride and not r.W.RideActive() then for _, b in ipairs({ "Done", "OK", "Close" }) do local t = "^" .. r.W.L[b] .. "$" if sees(r, t) then press(r, t) break end end end
	r.W.UI.Open("Ride")
	w:advance(5)
	book()
	P.wait(w, 40, function() return r.player.group ~= nil end, "in the group")
	w:advance(3)
	P.summon(w, d, CREW)
	w:advance(1)
	P.accept(r)
	P.wait(w, 20, function() return r.player.zone == "The Barrens" end, "the rider lands")
	w:advance(4)
	w:openTrade(r.player, d.player)
	w:advance(0.5)
	w:tradeMoney(r.player, 5000)
	w:advance(0.5)
	w:tradeAccept(r.player) w:tradeAccept(d.player)
	w:advance(20)
	ok(#sent(w, KAE) >= 3, "request twice and a thank-you: " .. #sent(w, KAE))
	tagged(w, 3)
end)

both("a rider without Hailstone: greeting, turn, reminder", function(w)
	local d = open(w, NYX)
	local z = P.bot(w, ZED, "ROGUE", "Orgrimmar")
	z.acceptsInvites, z.money = true, 1000000
	w:advance(2)
	w:botWhisper(ZED, d, "wtb summon to ratchet")
	soon(d, "^Zed", 5)
	d.W.Drive.Invite(d.W.Drive.Find(ZED)) -- (the tick)
	for _ = 1, 90 do
		w:advance(1)
		local b = d.env.HailstoneDriveButton
		if not d.W.UI.IsShown() then d.W.UI.Open("Drive") end
		if b:IsVisible() and b:IsEnabled() and w.time % 3 < 1 then
			press(d, b)
			for _, c in ipairs(CREW) do w:clickPortal(c) end
		end
	end
	eq(z.group == d.player.group, true, "Zed is in the group")
	ok(#w:whispersTo(ZED) >= 2, "Zed hears more than one line: " .. #w:whispersTo(ZED))
	tagged(w, 2)
end)

both("the answer to a request in Trade", function(w)
	local d = open(w, NYX)
	P.bot(w, ZED, "ROGUE", "Orgrimmar")
	w:chatFrom(ZED, "WTB summon to Ratchet", "CHANNEL", "Trade")
	w:advance(20)
	eq(#w:whispersTo(ZED), 1, "one whisper")
	tagged(w, 1)
end)

both("a seller found in Trade", function(w)
	P.bot(w, ZED, "WARLOCK", "Orgrimmar")
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	w:chatFrom(ZED, "WTS summon to " .. LONGEST .. " 1g", "CHANNEL", "Trade")
	w:advance(2)
	c.W.UI.Open("Ride")
	w:advance(2)
	local h = c.W.Heard.List()[1]
	ok(h, "control: heard")
	c.W.UIMod("UI.Ride").search:SetText(c.W.PlaceLabel(h.place))
	w:advance(1)
	local UI = c.W.UIMod("UI.Ride")
	press(c, UI.list.rows[1])
	w:advance(1)
	press(c, "1|T")
	w:advance(1)
	has(w, ZED, "WTB summon to " .. h.place)
	tagged(w, 1)
end)

P.story("whisper tag: a portal booked from a Mage of the list", function(w)
	local m = P.join(w, MIRA, "MAGE", "Orgrimmar", { level = 60 })
	m:setBag(17032, 5)
	w:advance(20)
	P.open(m, "Earn")
	press(m, "^Start$")
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(60)
	P.open(c, "Mages")
	P.buy(c, "Thunder Bluff")
	w:advance(20)
	tagged(w, 1)
end)

P.story("whisper tag: a group's call by /who from the longest place", function(w)
	local c = P.join(w, KAE, "WARRIOR", "Blackrock Mountain")
	for _, n in ipairs(CREW) do P.bot(w, n, "PRIEST", n == BOB and "Blackrock Mountain" or "Orgrimmar") end
	w:group({ KAE, BOB, CAM })
	P.bot(w, NYX, "WARLOCK", "Blackrock Mountain")
	w:advance(20)
	c.api.C_FriendList = { SetWhoToUi = function() end, SendWho = function() w:after(0.5, function() c:fire("WHO_LIST_UPDATE") end, c, "who") end,
		GetNumWhoResults = function() return 1, 1 end, GetWhoInfo = function() return { fullName = NYX, level = 60, area = "Burning Steppes", filename = "WARLOCK" } end }
	P.open(c, "Travel")
	press(c, "^Call a Warlock$")
	press(c, "^Call$")
	press(c, "^Search Blackrock Mountain$")
	w:advance(1)
	press(c, "^Whisper$")
	w:advance(1)
	eq(#w:whispersTo(NYX), 1, "one whisper")
	tagged(w, 1)
end)

P.story("whisper tag: the longest place and name there are still fit with the tag", function(w)
	local d = open(w, NYX)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(60)
	local W, n = r.W, 0
	for _, p in ipairs(W.PLACES) do
		for _, line in ipairs({ "WTB summon to " .. p.name .. " for " .. W.Money(99999999), d.W.Drive.ReplyText(p.name) }) do
			local m = W.WhisperMacro(W.MacroName(NYX), line)
			ok(#m <= 255 and m:find(TAG, 1, true), #m .. " bytes: " .. m)
			n = n + 1
		end
	end
	ok(n > 100, "control: " .. n)
end)

P.story("whisper tag: what a player types is sent as typed", function(w)
	local d = open(w, NYX)
	P.bot(w, ZED, "ROGUE", "Orgrimmar")
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(5)
	for i, c in ipairs({ d, r }) do
		c.chatBox = "/w " .. c.W.MacroName(ZED) .. " hello, wtb summon later"
		c:enter()
		w:advance(3)
		eq(w:whispersTo(ZED)[i].text, "hello, wtb summon later", c.player.name)
	end
	d.chatBox = "/w " .. d.W.MacroName(ZED) .. " [Hailstone] is nice"
	d:enter()
	w:advance(2)
	eq(w:whispersTo(ZED)[3].text, "[Hailstone] is nice", "also with the word itself")
end)

local function heard(w, said)
	local d = open(w, NYX)
	P.bot(w, ZED, "ROGUE", "Orgrimmar")
	w:advance(2)
	w:botWhisper(ZED, d, said)
	w:advance(15)
	return d.W.Drive.customers[d.W.Key(ZED)], d
end

P.story("whisper tag: a tagged request is a request", function(w)
	local c = heard(w, "[Hailstone] WTB summon to Ratchet for 50s")
	ok(c, "in line")
	ok(c.state ~= "lead", "taken in: " .. tostring(c.state))
end)

P.story("whisper tag: a tagged request reads exactly like one without", function(w)
	local a = heard(w, "WTB summon to Ratchet for 50s")
	local state, price = a.state, a.price
	local w2 = H.NewWorld()
	w2.portals = {}
	local b = heard(w2, "[hailstone]  WTB summon to Ratchet for 50s")
	eq(b.state, state, "state") eq(b.price, price, "price")
	T.clean(w2)
end)

P.story("whisper tag: tagged words that ask for nothing make no rider", function(w)
	local d = open(w, NYX)
	for i, said in ipairs({ "[Hailstone]", "[Hailstone] ", "[Hailstone] [Hailstone]", "[Hailstone] Thanks for the summon!", "[Hailstone] I can summon you to Ratchet for 50s. Whisper \"summon Ratchet\".",
		"[Hailstone] WTB portal to Undercity for 50s", "[Hailstone] Sorry, I have to cancel - thanks anyway" }) do
		local name = "Tester" .. string.char(96 + i) .. " Bot"
		P.bot(w, name, "ROGUE", "Orgrimmar")
		w:botWhisper(name, d, said)
		w:advance(5)
		local c = d.W.Drive.customers[d.W.Key(name)]
		ok(not c or c.state == "lead" and not w:player(name).group, said .. ": " .. tostring(c and c.state))
		eq(w:player(name).group, nil, said .. ": not invited")
	end
end)

P.story("whisper tag: a whisper the game keeps secret is no error", function(w)
	local d = open(w, NYX)
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(5)
	for _, x in ipairs({ d, c }) do
		for _, ev in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }) do
			x:chatEvent(ev, H.SECRET, H.SECRET, "", "", H.SECRET, "", 0, 0, "", 0, 9001, H.SECRET)
			x:chatEvent(ev, H.SECRET, ZED, "", "", ZED, "", 0, 0, "", 0, 9002, "Player-1-zed")
			x:chatEvent(ev, "[Hailstone] WTB summon to Ratchet", H.SECRET, "", "", H.SECRET, "", 0, 0, "", 0, 9003, H.SECRET)
		end
	end
	w:advance(5)
end)

P.story("whisper tag: a public [Hailstone] line is an advert: no offer from chat, no rider, no answer", function(w)
	local d = open(w, NYX)
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	P.bot(w, ZED, "WARLOCK", "Orgrimmar")
	w:advance(5)
	for _, said in ipairs({ "[Hailstone] WTS summon to Ratchet 50s", "[Hailstone] Summons to Everlook 1g, whisper me", "[Hailstone] WTB summon to Ratchet" }) do
		w:chatFrom(ZED, said, "CHANNEL", "Trade")
		w:advance(5)
	end
	eq(#c.W.Heard.List(), 0, "no offer from chat")
	eq(d.W.Drive.customers[d.W.Key(ZED)], nil, "no rider")
	eq(#w:whispersTo(ZED), 0, "nobody answers")
	w:chatFrom(ZED, "WTS summon to Everlook 1g", "CHANNEL", "Trade")
	w:advance(3)
	eq(#c.W.Heard.List(), 1, "control: the same without the tag is one")
end)
