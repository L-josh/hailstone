-- Summon offers in Trade: whoever hears one tells the other players with Hailstone, and a rider far away finds it in Travel.
local T = ...
local eq, ok = T.eq, T.ok
local P = require("stories.lib")(T)
local story, press, mustSee, soon, never = P.story, P.press, P.mustSee, P.soon, P.never
local ZED, KAE, INA, JOSS = "Zed Vale", "Kaelin Reed", "Ina Clicks", "Joss Clicks"

-- nobody outside a city hears Trade
local function away(c)
	local list = c.player.channels
	for i = #list, 1, -1 do if list[i].name:find("^Trade") then table.remove(list, i) end end
	return c
end
local function says(w, name, text, faction) w:chatFrom(name, text, "CHANNEL", "Trade", faction) end
-- Ina (and Joss) in Orgrimmar, where Zed is; Kaelin in Winterspring
local function far(w, two)
	local a = P.join(w, INA, "PRIEST", "Orgrimmar")
	local b = two and P.join(w, JOSS, "PRIEST", "Orgrimmar") or nil
	local r = P.join(w, KAE, "WARRIOR", "Everlook")
	P.bot(w, ZED, "WARLOCK", "Orgrimmar")
	w:advance(20)
	away(r)
	P.open(r, "Travel")
	return r, a, b
end
local function sent(w) return #w:messages("HO") end
local function offer(c, name)
	for _, h in ipairs(c.W.Heard.List()) do if h.name == name then return h end end
end
-- a message from somebody who is no client here
local function fake(w, from, name, place, copper, age, side)
	w:inject(from, table.concat({ "HO", "1", "o1", side or "H", name, place, copper or "", age or 0 }, "~"), "CHANNEL")
end

story("an offer in Trade in Orgrimmar is in Travel in Winterspring, and the whisper goes to the seller", function(w)
	local r = far(w)
	says(w, ZED, "WTS summon to Ratchet 1g pst")
	P.place(r, "Ratchet", 25)
	mustSee(r, "^Zed Vale$") mustSee(r, "^From chat$")
	press(r, "^1|T")
	w:advance(1)
	local got = w:whispersTo(ZED)
	eq(#got, 1, "one whisper")
	eq(got[1].from, KAE, "from the rider")
	ok(got[1].text:find("^%[Hailstone%] WTB summon to Ratchet for 1g"), got[1].text)
	mustSee(r, "^Whispered$")
	eq(sent(w), 1, "one message")
	ok(not w:messages("HO")[1].text:find("pst"), "none of the seller's words")
end)

story("an offer stands among the others by its price", function(w)
	local r = far(w)
	P.warlock(w, "Nyx Hollow", "Ratchet", { "Bob Helper", "Cam Helper" }, 20000)
	says(w, ZED, "WTS summon to Ratchet 1g")
	P.wait(w, 60, function() return offer(r, ZED) and #r.W.DriversSorted() == 1 end, "both are heard")
	local list = r.W.UI.Offers("")
	eq(list[1].name, ZED, "the cheaper one") eq(list[2].name, "Nyx Hollow")
end)

story("two hear it, one tells it", function(w)
	local r, a, b = far(w, true)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(30)
	eq(sent(w), 1, "one message")
	ok(offer(r, ZED), "heard")
	eq(#a.W.Heard.List(), 1, "one row for Ina") eq(#b.W.Heard.List(), 1, "one row for Joss")
	for _ = 1, 6 do says(w, ZED, "WTS summon to Ratchet 1g") w:advance(30) end
	eq(sent(w), 1, "and not again for four minutes")
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(60)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(30)
	eq(sent(w), 2, "then once more")
end)

story("an offer runs out five minutes after it was said", function(w)
	local r = far(w)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(290)
	ok(offer(r, ZED), "still there")
	w:advance(12)
	eq(offer(r, ZED), nil, "gone")
	eq(sent(w), 1, "what came in is not passed on")
end)

story("Show offers from chat off: nothing is told and nothing shown", function(w)
	local r, a, b = far(w, true)
	P.option(a, "Show offers from chat", false)
	P.option(b, "Show offers from chat", false)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(30)
	eq(sent(w), 0, "nothing told")
	P.option(a, "Show offers from chat", true)
	P.option(r, "Show offers from chat", false)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(30)
	eq(sent(w), 1)
	eq(#r.W.Heard.List(), 0, "nothing shown")
	never(r, "^From chat$")
	P.option(r, "Show offers from chat", true)
	eq(#r.W.Heard.List(), 0, "and nothing kept")
end)

story("the other faction hears nothing", function(w)
	local r = P.join(w, KAE, "WARRIOR", "Everlook", { faction = "Alliance" })
	local a = P.join(w, INA, "PRIEST", "Orgrimmar")
	w:advance(20)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(30)
	eq(sent(w), 1) ok(offer(a, ZED), "Ina's own")
	fake(w, "Mal Faker", "Ana Honest", "Ratchet", 10000, 0, "H")
	eq(#r.W.Heard.List(), 0, "nothing for the Alliance")
end)

story("one who makes up ten sellers gets four", function(w)
	local r = far(w)
	local NAMES = { "Ab Aa", "Ab Bb", "Ab Cc", "Ab Dd", "Ab Ee", "Ab Ff", "Ab Gg", "Ab Hh", "Ab Ii", "Ab Jj" }
	for _, n in ipairs(NAMES) do fake(w, "Mal Faker", n, "Ratchet", 5000) w:advance(11) end
	eq(#r.W.Heard.List(), 4, "four")
	for _, n in ipairs(NAMES) do fake(w, "Mal Faker", n, "Ratchet", 5000) end
	eq(#r.W.Heard.List(), 4, "nor all at once")
	-- what is no offer at all
	local n = 0
	local function bad(...)
		n = n + 1
		fake(w, "Mal Two" .. ("abcdefghijkl"):sub(n, n), ...)
		eq(#r.W.Heard.List(), 4, "no row for " .. table.concat({ tostring((...)), tostring((select(2, ...))), tostring((select(3, ...))) }, ", "))
	end
	bad("Zed", "Ratchet", 5000)
	bad("Zed Vale visit my site", "Ratchet", 5000)
	bad(ZED, "Nowhere", 5000)
	bad(ZED, "ratchet", 5000)
	bad(ZED, "Ratchet", 4999)
	bad(ZED, "Ratchet", "1g")
	bad(ZED, "Ratchet", 999999999)
	bad(ZED, "Ratchet", 5000, 300)
	bad(ZED, "Ratchet", 5000, "x")
	bad(KAE, "Ratchet", 5000)
	fake(w, ZED, ZED, "Ratchet", 5000)
	eq(#r.W.Heard.List(), 4, "nor for one who names himself")
end)

story("a made-up price gives way when two players say another", function(w)
	local r = far(w, true)
	fake(w, "Mal Faker", ZED, "Ratchet", 5000)
	eq(offer(r, ZED).price, 5000, "the first word holds")
	says(w, ZED, "WTS summon to Ratchet 1g")
	P.wait(w, 25, function() return sent(w) == 1 end, "one tells it")
	eq(offer(r, ZED).price, 5000, "one other word is not enough")
	P.wait(w, 25, function() return sent(w) == 2 end, "the second tells it too")
	w:advance(1)
	eq(offer(r, ZED).price, 10000, "two are")
end)

story("the seller opens Hailstone and is a Warlock like the others", function(w)
	local r = far(w)
	says(w, "Nyx Hollow", "WTS summon to Ratchet 1g")
	P.wait(w, 25, function() return offer(r, "Nyx Hollow") end, "heard")
	P.warlock(w, "Nyx Hollow", "Ratchet", { "Bob Helper", "Cam Helper" }, 20000)
	P.wait(w, 60, function() return #r.W.DriversSorted() == 1 end, "on the list")
	eq(offer(r, "Nyx Hollow"), nil, "no offer from chat")
	local list = r.W.UI.Offers("")
	eq(#list, 1, "one row") eq(list[1].kind, "summon")
	fake(w, "Mal Faker", "Nyx Hollow", "Ratchet", 5000)
	eq(#r.W.UI.Offers(""), 1, "and nothing beside it")
end)

story("my own ears win, and the seller's new price counts", function(w)
	local _, a = far(w)
	fake(w, "Mal Faker", ZED, "Ratchet", 5000)
	eq(offer(a, ZED).price, 5000)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(1)
	eq(offer(a, ZED).price, 10000, "as heard")
	says(w, ZED, "WTS summon to Ratchet 2g")
	fake(w, "Mal Other", ZED, "Ratchet", 5000)
	w:advance(1)
	eq(offer(a, ZED).price, 20000, "the new price")
	eq(#a.W.Heard.List(), 1, "one row")
	w:advance(20)
	eq(#w:messages("HO", INA), 1)
	ok(w:messages("HO", INA)[1].text:find("~20000~", 1, true), "the new price is told")
end)

story("a seller who says no is gone", function(w)
	local r, a = far(w)
	says(w, ZED, "WTS summon to Ratchet 1g")
	P.place(r, "Ratchet", 25)
	press(r, "^1|T")
	w:advance(1)
	w:botWhisper(ZED, r, "no sorry, busy")
	w:advance(1)
	never(r, "^Zed Vale$")
	w:advance(260)
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(30)
	eq(sent(w), 2, "told again")
	eq(offer(r, ZED), nil, "not for Kaelin")
	ok(offer(a, ZED), "for the others")
end)

story("quiet in a fight, and nothing old after it", function(w)
	local _, a = far(w)
	a.player.combat = true
	says(w, ZED, "WTS summon to Ratchet 1g")
	w:advance(40)
	eq(sent(w), 0, "nothing in combat")
	a.player.combat = false
	w:advance(10)
	eq(sent(w), 1, "after it")
	a.player.combat = true
	says(w, "Yan Vale", "WTS summon to Ratchet 1g")
	w:advance(100)
	a.player.combat = false
	w:advance(20)
	eq(sent(w), 1, "too old by then")
end)

story("a busy Trade: at most one message in 15 seconds, and room for a request", function(w)
	local r, a = far(w)
	for _, n in ipairs({ "Ab Aa", "Ab Bb", "Ab Cc", "Ab Dd", "Ab Ee", "Ab Ff" }) do says(w, n, "WTS summon to Ratchet 1g") w:advance(1) end
	w:advance(30)
	local at = {}
	for _, e in ipairs(w:messages("HO", INA)) do at[#at + 1] = e.at end
	ok(#at >= 1 and #at <= 2, "two in a minute at most: " .. #at)
	ok(a.W.SendChannel("HP", "p1", "Q", "H"), "another message still goes")
	w:advance(120)
	at = w:messages("HO", INA)
	ok(#at <= 4, "four waited at most: " .. #at)
	for i = 2, #at do ok((at[i].at or 0) - (at[i - 1].at or 0) >= 14.9, "15 s apart") end
	ok(#r.W.Heard.List() <= 4, "and one player stands behind four")
end)

story("offers as people really type them", function(w)
	local c = P.join(w, "Kaelin Reed", "WARRIOR", "Orgrimmar")
	w:advance(5)
	for line, want in pairs({
		["WTS summon winter spring"] = "Winterspring", ["1-2 sell WTS summon winter spring"] = "Winterspring", ["1-2 sell summon winter spring"] = "Winterspring",
		["1/2 WTS summon Winterspring 1g"] = "Winterspring 10000", ["WTS summ Everlook 1g 1/2"] = "Everlook 10000", ["Selling summon to BRM 1g"] = "Blackrock Mountain 10000",
		["WTS sum gadget 75s"] = "Gadgetzan 7500", ["1/2 LF summon to everlook 1g"] = "", ["LF 1/2 summon everlook"] = "", ["1-2 gold summon everlook"] = "",
		["WTS portal org 1g"] = "", ["LF2M clickers for summon winterspring"] = "",
	}) do
		local place, price = c.W.Drive.SellerLine(line)
		T.eq((place or "") .. (price and " " .. price or ""), want, line)
	end
end)
