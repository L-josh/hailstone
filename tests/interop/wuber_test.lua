-- Hailstone and the untouched Wuber addon in one world: a rider on one books, is summoned by and pays a driver on the
-- other, both ways. Wuber is read from WUBER_DIR (its folder with Wuber.toc), with its own UI; nothing of it is kept here.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
if not H.ADDONS.Wuber then print("(tests/interop: WUBER_DIR is not set, not run)") return end
ok(H.exists(H.ADDONS.Wuber .. "/Wuber.toc"), "WUBER_DIR holds no Wuber.toc: " .. H.ADDONS.Wuber)

local DRIVER, RIDER, PRICE = "Dora Lock", "Rita Rode", 15000

local function client(w, addon, name, opts)
	opts.addons = { addon }
	local c = w:addClient(name, opts)
	ok(c.W and (addon == "Wuber") == (c.ns.Wuber ~= nil), name .. " plays " .. addon)
	c.W.Char().frontDoor = true
	return c
end
local function button(c) return c.env.HailstoneDriveButton or c.env.WuberDriveButton end
local function waitFor(w, fn, secs)
	for _ = 1, secs * 2 do
		if fn() then return true end
		w:advance(0.5)
	end
	return fn() and true or false
end

local function pair(driverAddon, riderAddon)
	local w = T.newWorld()
	local d = client(w, driverAddon, DRIVER, { spot = "Ratchet", class = "WARLOCK", shards = 10 })
	local r = client(w, riderAddon, RIDER, { spot = "Orgrimmar", class = "WARRIOR", money = 200000 })
	T.settle(w)
	r.W.UI.Toggle(true)
	T.goOnline(d, { price = PRICE })
	local key = r.W.Key(DRIVER)
	ok(waitFor(w, function() return r.W.drivers[key] ~= nil end, 60), "the rider hears the driver")
	eq(r.W.drivers[key].price, PRICE, "at the driver's price")
	eq(r.W.drivers[key].dest, "Ratchet")
	return w, d, r, key
end

local function ride(driverAddon, riderAddon)
	local w, d, r, key = pair(driverAddon, riderAddon)
	local D, R = d.W, r.W
	local mine = D.Key(RIDER)
	local function cust() return D.Drive.customers[mine] end
	ok(R.RequestRide(key), "booked")
	ok(waitFor(w, function() return w:player(RIDER).group ~= nil and w:player(RIDER).group == w:player(DRIVER).group end, 20), "the rider is in the group: " .. tostring(R.ride and R.ride.state))
	ok(R.ride and (R.ride.state == "ingroup" or R.ride.state == "accepted"), "the rider's ride: " .. tostring(R.ride and R.ride.state))
	ok(cust(), "the driver has the rider in line")
	eq(cust().price, PRICE, "at the price agreed")
	-- two helpers click the portal
	for _, n in ipairs({ "Kim Ford", "Lou Grey" }) do
		w:addBot(n, { spot = "Ratchet", class = "PRIEST" })
		w:join(w:player(DRIVER), w:player(n))
	end
	w:advance(2)
	ok(waitFor(w, function() return H.visible(button(d)) end, 10), "the driver's button is up")
	local up = false
	for _ = 1, 5 do
		if up then break end
		d:clickOn(button(d))
		up = waitFor(w, function() local rit = w.rituals and w.rituals[DRIVER] return rit and rit.stage == "channel" end, 6)
	end
	ok(up, "the ritual is under way")
	w:advance(2)
	for _, n in ipairs({ "Kim Ford", "Lou Grey" }) do w:clickPortal(n) end
	ok(waitFor(w, function() return w:player(RIDER).pendingSummon ~= nil or R.ride.state == "portal" end, 12), "the summon reaches the rider")
	waitFor(w, function() return R.ride.state == "portal" end, 5)
	eq(R.ride.state, "portal", "and the addon knows")
	if w:player(RIDER).pendingSummon then w:answerSummon(RIDER, true) end
	ok(waitFor(w, function() return w:player(RIDER).zone == "The Barrens" end, 15), "the rider lands")
	ok(waitFor(w, function() return R.ride.state == "arrived" end, 10), "arrived for the rider: " .. R.ride.state)
	ok(waitFor(w, function() return cust() and cust().state == "arrived" end, 10), "arrived for the driver: " .. tostring(cust() and cust().state))
	-- the fare, by trade
	local before = w:player(DRIVER).money
	if not r.player.trade then ok(w:openTrade(d, r), "the trade opens") end
	w:advance(1)
	w:tradeMoney(r, PRICE)
	w:advance(1)
	w:tradeAccept(r) w:tradeAccept(d)
	w:advance(5)
	eq(w:player(DRIVER).money - before, PRICE, "the fare went over")
	ok(waitFor(w, function() local x = R.ride return x == nil or (x.paid or 0) >= PRICE or x.state == "done" end, 15), "the rider's side knows it is paid: " .. tostring(R.ride and R.ride.state))
	ok(waitFor(w, function() local c = cust() return c == nil or c.state == "paid" or c.state == "done" end, 15), "the driver's side too: " .. tostring(cust() and cust().state))
	T.clean(w)
	return w, d, r
end

test("interop: a Hailstone rider rides with a Wuber driver: booked, summoned, paid", function() ride("Wuber", "Hailstone") end)
test("interop: a Wuber rider rides with a Hailstone driver: booked, summoned, paid", function() ride("Hailstone", "Wuber") end)

test("interop: either side cancels and the other hears it", function()
	for _, p in ipairs({ { "Wuber", "Hailstone" }, { "Hailstone", "Wuber" } }) do
		local w, d, r, key = pair(p[1], p[2])
		ok(r.W.RequestRide(key), "booked")
		w:advance(3)
		ok(d.W.Drive.customers[d.W.Key(RIDER)], p[1] .. " driver has the rider")
		r.W.CancelRide()
		w:advance(5)
		local c = d.W.Drive.customers[d.W.Key(RIDER)]
		ok(c == nil or c.state == "gone" or c.state == "cancelled", p[1] .. " driver heard the cancel: " .. tostring(c and c.state))
		T.goOffline(d)
		w:advance(5)
		eq(r.W.drivers[key], nil, p[2] .. " rider drops the driver who closed")
		T.clean(w)
	end
end)

test("interop: a Wuber window drops what it does not know (kind HP), and hears no portal as a summon", function()
	local w = T.newWorld()
	local m = client(w, "Hailstone", "Mia Frost", { spot = "Orgrimmar", class = "MAGE" })
	m:setSpells({ 11417, 11418 })
	m:setBag(17032, 5) -- (Rune of Portals)
	local r = client(w, "Wuber", RIDER, { spot = "Orgrimmar", class = "WARRIOR" })
	T.settle(w)
	r.W.UI.Toggle(true)
	m.W.Ports.Open(true)
	w:advance(20)
	local id = m.W.NewRideId()
	for _, f in ipairs({ { "A", id }, { "N", id, "price" }, { "O", id }, { "P", id }, { "R", id, "U", "5000" } }) do
		m.W.SendTo(RIDER, "HP", "p1", unpack(f))
	end
	w:advance(5)
	local heard = 0
	for _, e in ipairs(w:messages("HP", "Mia Frost")) do heard = heard + (e.chatType == "CHANNEL" and 1 or 0) end
	ok(heard > 0, "the offer was on the channel")
	eq(#r.W.DriversSorted(), 0, "no driver is listed for it")
	eq(r.W.ride, nil, "and no ride moves")
	T.clean(w) -- (no error on either side)
end)

test("interop: an offer heard in chat (kind HO) means nothing to a Wuber window, and its own seller row stays", function()
	local w = T.newWorld()
	local a = client(w, "Hailstone", "Ina Clicks", { spot = "Orgrimmar", class = "PRIEST" })
	local b = client(w, "Hailstone", "Kaelin Reed", { spot = "Everlook", class = "WARRIOR" })
	local r = client(w, "Wuber", RIDER, { spot = "Orgrimmar", class = "WARRIOR" })
	T.settle(w)
	for i = #b.player.channels, 1, -1 do if b.player.channels[i].name == "Trade" then table.remove(b.player.channels, i) end end
	r.W.UI.Toggle(true)
	r.W.db.heardSellers = true
	w:chatFrom("Zed Vale", "WTS summon to Ratchet 1g", "CHANNEL", "Trade")
	w:advance(30)
	eq(#w:messages("HO"), 1, "told once, by Hailstone")
	eq(#b.W.Heard.List(), 1, "the far rider has it")
	eq(#r.W.Heard.List(), 1, "Wuber's own ears still work")
	w:inject("Ina Clicks", "HO~1~o1~H~Ana Honest~Ratchet~5000~3", "CHANNEL")
	w:advance(5)
	eq(#r.W.Heard.List(), 1, "and it takes nothing from HO")
	eq(#r.W.DriversSorted(), 0, "no driver")
	T.clean(w) -- (no error on either side)
end)

test("interop: a Wuber driver's mark and hour change nothing on a Hailstone rider's list", function()
	local w = T.newWorld()
	local d = client(w, "Wuber", DRIVER, { spot = "Ratchet", class = "WARLOCK", shards = 10 })
	local e = client(w, "Hailstone", "Bob Stone", { spot = "Ratchet", class = "WARLOCK", shards = 10 })
	local r = client(w, "Hailstone", RIDER, { spot = "Orgrimmar", class = "WARRIOR" })
	for _, c in ipairs({ d, e, r }) do c.env.GetGameTime = function() return 16, 30 end end
	T.settle(w)
	r.W.UI.Toggle(true)
	d.W.db.wuberHourAuto = true
	T.goOnline(d, { price = 15000 })
	T.goOnline(e, { price = 5500 })
	w:advance(90)
	eq(#r.W.DriversSorted(), 2, "both are listed")
	eq(r.W.DriversSorted()[1].name, "Bob Stone", "the cheaper one first")
	eq(r.W.DriverList.Sorted("ready")[1].name, "Bob Stone")
	eq(r.W.DriverList.Sorted("best")[1].name, "Bob Stone")
	T.clean(w)
end)

-- Food and water between the two: ordered, taken, handed over and paid; and cancelled.
local MAGE = "Mia Frost"
local function foodPair(mageAddon, buyerAddon)
	local w = T.newWorld()
	local m = client(w, mageAddon, MAGE, { spot = "Orgrimmar", class = "MAGE" })
	local b = client(w, buyerAddon, RIDER, { spot = "Orgrimmar", class = "WARRIOR", money = 200000 })
	T.settle(w)
	b.W.UI.Toggle(true)
	m:setBag(5350, 40)
	m.W.Eats.SignUp()
	m.W.Eats.SetFee(PRICE)
	m.W.Eats.SetDelivering(true)
	w:advance(5)
	local id, why = b.W.Eats.PlaceOrder(b.W.Key(MAGE), { { item = "w", stacks = 1 } })
	ok(type(id) == "string", "the order went out: " .. tostring(why))
	ok(waitFor(w, function() return m.W.Eats.Order(id) ~= nil end, 10), "the Mage has it")
	return w, m, b, id
end

test("interop: food from a Mage on the other addon: ordered, handed over, paid", function()
	for _, p in ipairs({ { "Wuber", "Hailstone" }, { "Hailstone", "Wuber" } }) do
		local w, m, b, id = foodPair(p[1], p[2])
		ok(m.W.Eats.AcceptOrder(id), p[1] .. " Mage takes it")
		ok(waitFor(w, function() local o = b.W.Eats.Order(id) return o and o.state == "accepted" end, 10), p[2] .. " buyer hears it")
		eq(b.W.Eats.Order(id).fee, PRICE, "at the Mage's price")
		w:advance(3)
		local before = w:player(MAGE).money
		ok(w:openTrade(m, b), "the trade opens")
		w:advance(1)
		w:tradeItem(m, 1, 5350, 20)
		w:tradeMoney(b, PRICE)
		w:advance(1)
		w:tradeAccept(b) w:tradeAccept(m)
		w:advance(5)
		eq(w:player(MAGE).money - before, PRICE, "the gold went over")
		for _, c in ipairs({ m, b }) do
			ok(waitFor(w, function() local o = c.W.Eats.Order(id) return o == nil or o.state == "delivered" or o.state == "done" end, 15),
				"delivered for " .. c.player.name .. ": " .. tostring(c.W.Eats.Order(id) and c.W.Eats.Order(id).state))
		end
		T.clean(w)
	end
end)

test("interop: a food order cancelled by the buyer ends for the Mage too", function()
	for _, p in ipairs({ { "Wuber", "Hailstone" }, { "Hailstone", "Wuber" } }) do
		local w, m, b, id = foodPair(p[1], p[2])
		m.W.Eats.AcceptOrder(id)
		w:advance(3)
		b.W.Eats.CancelOrder(id)
		w:advance(5)
		local o = m.W.Eats.Order(id)
		ok(o == nil or (o.state ~= "accepted" and o.state ~= "waiting"), p[1] .. " Mage: " .. tostring(o and o.state))
		T.clean(w)
	end
end)
