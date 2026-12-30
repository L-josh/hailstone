-- Everybody sets their own price: 1g until they do, no lowest one, and nobody is left out for a low one.
local T = ...
local eq, ok, H = T.eq, T.ok, T.H
local P = require("stories.lib")(T)
local story, press, mustSee, soon = P.story, P.press, P.mustSee, P.soon
local NYX, BOB, CAM, KAE = "Nyx Hollow", "Bob Helper", "Cam Helper", "Kaelin Reed"
local function lockUi(c) return c.W.UIMod("UI.Drive").lock end

story("a new seller starts at 1g: summons, portals, and the offer to a Mage without it", function(w)
	local d = P.join(w, NYX, "WARLOCK", "Ratchet", { newPrice = true })
	w:advance(5)
	eq(d.W.Drive.char().price, 10000, "a summon")
	eq(d.W.Ports.Price(), 10000, "a portal")
	eq(d.W.FindMage.Price(), 10000, "what is offered")
	P.open(d, "Earn")
	eq(lockUi(d).price.gold:GetText(), "1") eq(lockUi(d).price.silver:GetText(), "0")
end)

story("a Warlock who asks 3 silver is on the list, first, and is paid 3 silver", function(w)
	P.warlock(w, NYX, "Ratchet", { BOB, CAM }, 300)
	P.warlock(w, "Dorn Halloway", "Ratchet", { "Kim Ford", "Lou Grey" }, 10000)
	local r = P.join(w, KAE, "WARRIOR", "Everlook", { money = 50000 })
	w:advance(70)
	P.open(r, "Travel")
	P.place(r, "Ratchet", 60)
	w:advance(2)
	local list = r.W.DriversSorted()
	eq(#list, 2, "both are listed") eq(list[1].price, 300, "the cheaper one first")
	press(r, "^3|T")
	w:advance(5)
	eq(r.W.ride and r.W.ride.price, 300, "booked at 3 silver")
end)

story("an empty price is 1 silver, the least the two boxes show", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM }, nil, true)
	P.price(d, lockUi(d).price, 0)
	w:advance(1)
	eq(d.W.Drive.char().price, 100)
	eq(lockUi(d).price.silver:GetText(), "1", "and the box says so")
end)

T.test("any price: a cheap seller is not passed on in the lists Wuber reads, and every Hailstone rider still has them", function()
	local w = T.newWorld()
	local cheap = w:addClient("Zed Vale", { spot = "Ratchet", class = "WARLOCK", shards = 10 })
	local dear = w:addClient("Dora Lock", { spot = "Ratchet", class = "WARLOCK", shards = 10 })
	local rs = {}
	for i, n in ipairs({ "Rita Rode", "Rob Rode", "Ruth Rode" }) do rs[i] = w:addClient(n, { spot = "Orgrimmar", class = "WARRIOR" }) end
	local wu = H.ADDONS.Wuber and w:addClient("Wendy Rode", { spot = "Orgrimmar", class = "WARRIOR", addons = { "Wuber" } })
	T.settle(w)
	for _, r in ipairs(rs) do r.W.UI.Toggle(true) end
	if wu then wu.W.UI.Toggle(true) end
	T.goOnline(cheap, { price = 300 }) T.goOnline(dear, { price = 12000 })
	w:advance(600)
	for _, r in ipairs(rs) do
		local d = r.W.drivers[r.W.Key("Zed Vale")]
		ok(d, r.player.name .. " has the cheap one") eq(d and d.price, 300)
	end
	local RL = rs[1].W.Mod("Net.RingList")
	for _, kind in ipairs({ "M", "Z", "I" }) do
		for _, e in ipairs(w:messages(kind)) do ok(not e.text:find("Zed Vale:o", 1, true), "not in a list: " .. e.text) end
	end
	local row = { name = "Zed Vale", key = "zed vale", state = "o", price = 300, age = 1, mark = 0, index = 1 }
	eq(RL.encodeRow(row), nil) eq(RL.packRow(row, 1), nil)
	if wu then
		ok(wu.W.drivers[wu.W.Key("Dora Lock")], "Wuber lists the one above its lowest fare")
		eq(wu.W.drivers[wu.W.Key("Zed Vale")], nil, "and leaves the cheap one out, its own rule")
		local g = wu.W.Mod("Net.RingGuard")
		for _, n in ipairs({ "Zed Vale", "Dora Lock", "Rita Rode", "Rob Rode", "Ruth Rode" }) do ok(not g.ignored(wu.W.Key(n)), "Wuber ignores nobody: " .. n) end
	end
	T.clean(w)
end)
