-- Hailstone's own channel beside Wuber's (Net.Own): who is where, what goes where, and what is left when one of them is gone.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok

local NYX, KAE, INA = "Nyx Hollow", "Kaelin Reed", "Ina Clicks"
local OURS, THEIRS = "HailRideH", "WuberRideH"

-- a world with the channels as in the game (the names walked, not the one old name)
local function world(o)
	local w = T.newWorld()
	w.channelCycle, w.channelSlots = true, true
	w.channelLimit = 20
	for k, v in pairs(o or {}) do w[k] = v end
	return w
end
-- W.WUBER_ON = false, as the release that drops Wuber will have it
local function dropped(addon, file, text)
	if file:gsub("\\", "/") ~= "Core/Base.lua" then return text end
	local new, n = text:gsub("W%.WUBER_ON = true", "W.WUBER_ON = false")
	eq(n, 1, "the switch")
	return new
end
local function warlock(w, o)
	o = o or {}
	o.spot, o.class, o.shards = "Ratchet", "WARLOCK", 10
	return w:addClient(NYX, o)
end
local function rider(w, name, o)
	o = o or {}
	o.spot, o.class, o.money = o.spot or "Orgrimmar", "WARRIOR", 200000
	return w:addClient(name or KAE, o)
end
local function look(...) for _, c in ipairs({ ... }) do c.W.UI.Toggle(true) end end
local function isIn(c, name)
	for _, ch in ipairs(c.player.channels) do if ch.name:lower() == name:lower() and not ch.deaf and not ch.pending then return true end end
	return false
end
local function said(w, kind, from, channel)
	local n = 0
	for _, own in ipairs({ false, true }) do
		for _, e in ipairs(w:messages(kind, from, "CHANNEL", own)) do
			local on = (e.channel or ""):lower()
			eq(on:find("^hail") ~= nil, e.prefix == "HAIL", "each prefix on its own channel: " .. on)
			if (own or on:find("^wuber")) and on:find(channel) then n = n + 1 end
		end
	end
	return n
end
local function waitFor(w, secs, fn)
	for _ = 0, secs * 2 do if fn() then return true end w:advance(0.5) end
	return false
end
local function lists(c, name) local d = c.W.drivers[c.W.Key(name or NYX)] return d ~= nil and d end

test("own channel: everybody is in both, a Warlock's listing and its end go on both", function()
	local w = world()
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(40)
	for _, c in ipairs({ d, r }) do ok(isIn(c, OURS), c.player.name .. " is in " .. OURS) end
	T.goOnline(d, { price = 15000 })
	ok(waitFor(w, 20, function() return lists(r) end), "the rider lists the Warlock")
	eq(lists(r).price, 15000)
	ok(isIn(d, THEIRS), "the Warlock speaks to Wuber's people")
	w:advance(10)
	ok(said(w, "D", NYX, "^hail") > 0, "on ours")
	ok(said(w, "D", NYX, "^wuber") > 0, "on Wuber's")
	T.goOffline(d)
	w:advance(5)
	ok(said(w, "X", NYX, "^hail") > 0 and said(w, "X", NYX, "^wuber") > 0, "the end on both")
	ok(not lists(r), "and off the list")
	T.clean(w)
end)

test("own channel: it is hidden from chat, and a faction hears only its own", function()
	local w = world()
	local d, r, a = warlock(w), rider(w), rider(w, INA, { spot = "Ironforge", faction = "Alliance" })
	look(d, r, a)
	w:advance(40)
	ok(r.W.ChannelFilter(nil, nil, "x", "y", nil, "5. " .. OURS, nil, nil, nil, 5, OURS), "nothing of it is shown")
	ok(isIn(a, "HailRideA") and not isIn(a, OURS), "the Alliance has its own")
	T.goOnline(d, { price = 15000 })
	w:advance(20)
	ok(lists(r) and not lists(a), "only the Horde lists the Warlock")
	T.clean(w)
end)

test("own channel: what only Hailstone understands is never said on Wuber's", function()
	local w = world()
	local m = w:addClient("Mia Frost", { spot = "Orgrimmar", class = "MAGE" })
	m:setSpells({ 11417, 11418 })
	m:setBag(17032, 5)
	local r, i = rider(w), rider(w, INA)
	look(m, r, i)
	w:advance(40)
	m.W.Ports.Open(true)
	for k = #i.player.channels, 1, -1 do if i.player.channels[k].name == "Trade" then table.remove(i.player.channels, k) end end
	w:chatFrom("Zed Vale", "WTS summon to Ratchet 1g", "CHANNEL", "Trade")
	w:advance(60)
	ok(said(w, "HP", nil, "^hail") > 0, "the portals are on ours")
	ok(said(w, "HO", nil, "^hail") > 0, "the offer heard in chat too")
	for kind in pairs(r.W.HAIL_KINDS) do eq(said(w, kind, nil, "^wuber"), 0, kind .. " on Wuber's") end
	T.clean(w)
end)

test("own channel: every name of Wuber's is dead, and riders and Warlocks still find each other", function()
	local w = world({ wuberNamesDead = true })
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(60)
	ok(not r.W.OnNetwork(), "off Wuber's channel")
	T.goOnline(d, { price = 15000 })
	ok(waitFor(w, 10, function() return lists(r) end), "listed")
	local late = rider(w, INA) -- (comes in after the listing was said: asks, and is answered)
	look(late)
	ok(waitFor(w, 60, function() return lists(late) end), "the late one lists the Warlock too")
	w:advance(600)
	ok(lists(r) and lists(late), "still there after ten minutes")
	eq(r.W.ChannelNote(), nil, "no line about a missing channel")
	T.goOffline(d)
	w:advance(5)
	ok(not lists(r) and not lists(late), "closed: gone from both lists")
	T.clean(w)
end)

test("own channel: Wuber's messages come in a form nobody here knows, ours go on", function()
	local w = world()
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(40)
	T.goOnline(d, { price = 15000 })
	w:advance(20)
	for _, text in ipairs({ "D~9~{new}~1~2", "D2|x|y", "", "~~~~", "D~1", ("Z"):rep(250), "HAILSTONE~1~x" }) do
		for _, name in ipairs({ THEIRS, "WuberLiftH", OURS }) do
			for _, prefix in ipairs({ "WUBER", "HAIL" }) do w:inject("Zed Vale", text, "CHANNEL", nil, prefix, name) end
		end
		w:advance(1)
	end
	eq(#r.W.DriversSorted(), 1, "only the real Warlock is listed")
	ok(lists(r), "and still is")
	T.clean(w) -- (no error)
end)

test("own channel: the game refuses it: the next name is taken by all, and Wuber's people never notice", function()
	local w = world()
	w:disableChannel(OURS)
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(60)
	ok(isIn(d, "HailLiftH") and isIn(r, "HailLiftH"), "both on the second name")
	T.goOnline(d, { price = 15000 })
	ok(waitFor(w, 20, function() return lists(r) end), "listed")
	w:advance(5)
	ok(said(w, "D", NYX, "^haillift") > 0 and said(w, "D", NYX, "^wuber") > 0, "said on both")
	T.clean(w)
end)

test("own channel: somebody put a password on it: the game's box is shut and the next name taken", function()
	local w = world()
	w.channels[OURS:lower()] = { name = OURS, members = {}, password = "x" }
	local r = rider(w)
	look(r)
	w:advance(60)
	ok(isIn(r, "HailLiftH"), "on the second name")
	ok(r.W.OnNetwork(), "and on Wuber's")
	T.clean(w)
end)

test("own channel: all three names refused: Wuber's still carries everything", function()
	local w = world()
	for _, n in ipairs({ "HailRideH", "HailLiftH", "HailRoadH" }) do w:disableChannel(n) end
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(90)
	T.goOnline(d, { price = 15000 })
	ok(waitFor(w, 60, function() return lists(r) end), "listed")
	eq(said(w, nil, nil, "^hail"), 0, "nothing on ours")
	T.clean(w)
end)

test("own channel: a nearly full chat list: Wuber's name gets the room", function()
	for free = 1, 4 do
		local w = world()
		local r = rider(w)
		local own = r.player.channels
		w:advance(4) -- (the game's own are in, ours not yet)
		local used = {}
		for _, ch in ipairs(own) do used[ch.index] = true ok(not ch.name:find("Ride"), "too late") end
		for i = 1, 20 do if not used[i] and #own < 20 - free then own[#own + 1] = { index = i, name = "mine" .. i } end end
		look(r)
		w:advance(150)
		local list = {}
		for _, ch in ipairs(own) do list[#list + 1] = ch.name end
		ok(r.W.OnNetwork(), free .. " free: on Wuber's: " .. table.concat(list, " "))
		eq(isIn(r, OURS), free >= 3, free .. " free: on ours: " .. table.concat(list, " "))
		T.clean(w)
	end
end)

test("own channel: a game channel that comes late keeps its number before ours, and ours never takes General's or Trade's", function()
	local w = world()
	local r = rider(w, KAE, { channels = 2 })
	look(r)
	w:advance(40)
	ok(isIn(r, OURS), "in ours")
	w:gameChannelArrives(r, "LocalDefense", 3)
	r:fire("ZONE_CHANGED_NEW_AREA")
	w:advance(20)
	local at = {}
	for _, ch in ipairs(r.player.channels) do at[ch.name] = ch.index end
	eq(at.General, 1) eq(at.Trade, 2) eq(at.LocalDefense, 3)
	ok(at[OURS] > 3, "ours behind them")
	T.clean(w)
end)

test("own channel: a Warlock who is busy saying things there is not slower to answer riders", function()
	local w = world()
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(40)
	T.goOnline(d, { price = 15000 })
	ok(waitFor(w, 20, function() return lists(r) end), "listed")
	w:advance(20)
	local Tr = d.W.Mod("Net.Transport")
	for i = 1, 12 do Tr.sendOwn(({ "HP", "HC", "HJ", "HV", "HO", "W" })[i % 6 + 1], "p1", i) end
	ok(r.W.RequestRide(r.W.Key(NYX)), "booked")
	ok(waitFor(w, 2, function() return r.W.ride and r.W.ride.state ~= "requesting" end), "answered within two seconds")
	T.clean(w)
end)

test("own channel: the same words on both channels count once", function()
	local w = world()
	local r = rider(w)
	look(r)
	w:advance(40)
	local n = 0
	local was = r.W.Mod("Net.Bounty").heard
	r.W.Mod("Net.Bounty").heard = function(...) n = n + 1 return was(...) end
	local text = r.W.Encode("W", "Ratchet", 10000, "H", 10)
	local walk = r.W.CHANNEL
	w:inject("Zed Vale", text, "CHANNEL", nil, nil, walk)
	w:inject("Zed Vale", text, "CHANNEL", nil, "HAIL", OURS)
	eq(n, 1, "heard on both, told once")
	w:inject("Zed Vale", text, "CHANNEL", nil, nil, walk)
	eq(n, 2, "said again on the same one: news")
	T.clean(w)
end)

-- Six Warlocks here who cannot get into any of Wuber's channels (so none of them can pass Wuber's people on), three who are on
-- Wuber's alone: a list full of ours must not keep the rider from asking there.
test("own channel: a rider who lists many of ours still finds Wuber's people at once", function()
	local w = world()
	local ours, theirs, shut = {}, {}, {}
	local L = { "a", "b", "c", "d", "e", "f" }
	for i = 1, 6 do ours[i] = w:addClient("Hail" .. L[i] .. " Stone", { spot = "Ratchet", class = "WARLOCK", shards = 10 }) shut[ours[i]] = true end
	w.noOwn = true
	for i = 1, 3 do theirs[i] = w:addClient("Wub" .. L[i] .. " Er", { spot = "Ratchet", class = "WARLOCK", shards = 10 }) end
	w.noOwn = false
	local name = theirs[1].W.Mod("Net.Channels").Name
	for i = 1, 18 do w:disableChannel(name(i), function(c) return shut[c] == true end) end
	w:disableChannel("WuberNet", function(c) return shut[c] == true end)
	look(unpack(ours)) look(unpack(theirs))
	w:advance(40)
	for _, l in ipairs({ ours, theirs }) do for _, c in ipairs(l) do T.goOnline(c, { price = 15000 }) end end
	w:advance(300)
	local r = rider(w)
	w:advance(90)
	for _, c in ipairs(ours) do ok(lists(r, c.player.name), "setup: " .. c.player.name .. " is listed, the window still shut") end
	look(r)
	ok(waitFor(w, 15, function()
		for _, c in ipairs(theirs) do if not lists(r, c.player.name) then return false end end
		return true
	end), "all three of Wuber's within 15 seconds")
	T.clean(w)
end)

test("own channel: a Warlock who is gone without a word leaves the list within eleven minutes", function()
	local w = world({ wuberNamesDead = true })
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(60)
	T.goOnline(d, { price = 15000 })
	ok(waitFor(w, 20, function() return lists(r) end), "listed")
	w:splitChannel(d, "silent")
	local send = w.sendAddon
	w.sendAddon = function(self, c, prefix, text, chatType, target, ...)
		if chatType == "WHISPER" and (c == d or target == NYX) then return 0 end -- (nothing reaches her or comes from her)
		return send(self, c, prefix, text, chatType, target, ...)
	end
	w:advance(700)
	ok(not lists(r), "off the list")
	T.clean(w)
end)

test("own channel: alone in the chat list it makes way for a channel of the game's that comes late", function()
	local w = world({ wuberNamesDead = true })
	local r = rider(w)
	look(r)
	w:advance(60)
	ok(isIn(r, OURS), "in ours")
	local function at(name) for _, ch in ipairs(r.player.channels) do if ch.name == name then return ch.index end end end
	local was = at(OURS)
	w:gameChannelArrives(r, "Services")
	w:advance(20)
	eq(at("Services"), was, "it has the number ours had")
	ok(at(OURS) > was, "ours behind it")
	T.clean(w)
end)

test("own channel: a /reload stays in it and asks who is driving", function()
	local w = world({ wuberNamesDead = true })
	local d, r = warlock(w), rider(w)
	look(d, r)
	w:advance(60)
	T.goOnline(d, { price = 15000 })
	w:advance(10)
	r = w:reload(r)
	look(r)
	ok(waitFor(w, 15, function() return lists(r) and lists(r).ownAt or lists(r) and lists(r).via == "WHISPER" end), "listed anew")
	T.clean(w)
end)

test("Wuber dropped: nothing on Wuber's names any more, and those who have not updated are still found", function()
	for _, p in ipairs({ { true, true }, { true, false }, { false, true } }) do
		local w = world()
		local d = warlock(w, { rewrite = p[1] and dropped or nil })
		local r = rider(w, KAE, { rewrite = p[2] and dropped or nil })
		local what = (p[1] and "new" or "old") .. " Warlock, " .. (p[2] and "new" or "old") .. " rider"
		eq(d.W.WUBER_ON, not p[1], what)
		look(d, r)
		w:advance(60)
		T.goOnline(d, { price = 15000 })
		ok(waitFor(w, 60, function() return lists(r) end), what .. ": listed")
		for i, c in ipairs({ d, r }) do
			if p[i] then
				eq(said(w, nil, c.player.name, "^wuber"), 0, what .. ": " .. c.player.name .. " says nothing on Wuber's")
				for _, ch in ipairs(c.player.channels) do ok(not ch.name:lower():find("^wuber"), what .. ": in " .. ch.name) end
			end
		end
		ok(r.W.RequestRide(r.W.Key(NYX)), what .. ": booked")
		ok(waitFor(w, 20, function() return d.W.Drive.customers[d.W.Key(KAE)] end), what .. ": the Warlock has the rider")
		r.W.CancelRide()
		w:advance(3)
		T.goOffline(d)
		w:advance(5)
		ok(not lists(r), what .. ": closed")
		T.clean(w)
	end
end)
