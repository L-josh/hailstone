-- Hailstone's own channel, as people live it: whole trips with both channels, with Wuber's gone, and after Wuber is dropped.
local T = ...
local eq, ok = T.eq, T.ok
local P = require("stories.lib")(T)
local story, press, mustSee, soon = P.story, P.press, P.mustSee, P.soon
local NYX, BOB, CAM, KAE, MIA = "Nyx Hollow", "Bob Helper", "Cam Helper", "Kaelin Reed", "Mia Frost"

local function dropped(_, file, text)
	if file:gsub("\\", "/") == "Core/Base.lua" then return (text:gsub("W%.WUBER_ON = true", "W.WUBER_ON = false")) end
	return text
end
local WAYS = {
	{ "with both channels", function() end },
	{ "with every Wuber channel gone", function(w) w.wuberNamesDead = true end },
	{ "after Hailstone dropped Wuber", function(w)
		local add = w.addClient
		w.addClient = function(self, n, o) o.rewrite = o.rewrite or dropped return add(self, n, o) end
	end },
}
local function names(w, pattern)
	for _, c in ipairs(w.clients) do
		for _, ch in ipairs(c.player.channels) do if ch.name:lower():find(pattern) and not ch.deaf then return true end end
	end
	return false
end

for i, way in ipairs(WAYS) do
	local function begin(w)
		w.channelCycle, w.channelSlots = true, true
		way[2](w)
	end
	local function finish(w)
		ok(names(w, "^hail"), "people were on Hailstone's channel")
		eq(names(w, "^wuber"), i == 1, "people were on Wuber's")
	end

	story("a rider finds a Warlock, is summoned and pays, " .. way[1], function(w)
		begin(w)
		local d = P.warlock(w, NYX, "Everlook", { BOB, CAM }, 15000)
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		P.book(r, "Everlook", "^1|T")
		soon(d, "^Summon Kaelin$", 20)
		P.summon(w, d, { BOB, CAM })
		P.asked(r)
		P.accept(r)
		P.wait(w, 20, function() return r.player.zone == d.player.zone end, "the rider lands")
		w:advance(4)
		P.pay(r, d, 15000)
		finish(w)
	end)

	story("the rider cancels and the Warlock's list is empty again, " .. way[1], function(w)
		begin(w)
		local d = P.warlock(w, NYX, "Everlook", { BOB, CAM }, 15000)
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		P.book(r, "Everlook", "^1|T")
		soon(d, "^Summon Kaelin$", 20)
		press(r, "^Cancel$")
		soon(d, "^Nobody waiting$", 15)
		finish(w)
	end)

	story("a rider where no Warlock is asks, a Warlock there gets the pop-up, " .. way[1], function(w)
		begin(w)
		local d = P.join(w, NYX, "WARLOCK", "Ratchet")
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(40)
		P.ask(r, "Ratchet", 20000)
		soon(d, "Ratchet", 30)
		finish(w)
	end)

	story("a Mage's portal is seen by a buyer, " .. way[1], function(w)
		begin(w)
		local m = P.join(w, MIA, "MAGE", "Orgrimmar")
		m:setBag(17032, 5)
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(40)
		P.open(m, "Earn")
		m.W.Ports.Open(true)
		P.open(r, "Mages")
		soon(r, "^Mia", 70)
		finish(w)
	end)
end
