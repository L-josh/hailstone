-- Mage portals (Net/Ports.lua, W.Ports): the offer, the booking, the group, the trade and the portal, between two
-- Hailstone windows and with a Wuber in between.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local newWorld, rider, settle, clean = T.newWorld, T.rider, T.settle, T.clean

local ORG, UC, TB = 11417, 11418, 11420
local PRICE = 8000

local function mage(w, name, opts)
	opts = opts or {}
	local c = rider(w, name, { class = "MAGE", spot = opts.spot or "Orgrimmar", saved = opts.saved, faction = opts.faction })
	c:setSpells(opts.spells or { ORG, UC, TB })
	c:setBag(17032, 10) -- (Rune of Portals)
	return c
end
local function open(c, price)
	c.W.Ports.SetPrice(price or PRICE)
	ok(c.W.Ports.Open(true), "the Mage opens")
end
-- the rider's window is open: the channel is joined
local function look(c) c.W.UI.Toggle(true) end
local function row(c, name, place)
	for _, r in ipairs(c.W.Ports.List()) do
		if r.name == name and (not place or r.place == place) then return r end
	end
end
local function hp(w, sub, from)
	local out = {}
	for _, e in ipairs(w:messages("HP", from)) do
		if e.text:match("~p1~(%u)") == sub then out[#out + 1] = e end
	end
	return out
end
-- a Mage open in Orgrimmar and one rider there with the row in hand
local function pair(opts)
	opts = opts or {}
	local w = newWorld()
	local m = mage(w, "Mia Frost")
	local r = rider(w, "Ana Smith", { class = "WARRIOR", spot = "Orgrimmar", money = 200000 })
	if opts.manual then m.W.Drive.SetOpt("autoAccept", false) end
	settle(w)
	look(r)
	open(m)
	w:advance(20)
	local it = row(r, "Mia Frost", "Undercity")
	ok(it, "the rider lists the Mage's Undercity portal")
	return w, m, r, it
end

test("ports: a Mage's offer is heard and listed, one row a city, without the city she stands in", function()
	local w, _, r, it = pair()
	eq(it.kind, "portal") eq(it.price, PRICE) eq(it.from, "Orgrimmar") eq(it.state, "open")
	ok(row(r, "Mia Frost", "Thunder Bluff"), "Thunder Bluff too")
	ok(not row(r, "Mia Frost", "Orgrimmar"), "not the city she stands in")
	clean(w)
end)

test("ports: an offer goes when the Mage closes, and when she is silent for two and a half minutes", function()
	local w, m, r = pair()
	m.W.Ports.Open(false)
	w:advance(5)
	eq(#r.W.Ports.List(), 0, "closed")
	open(m)
	w:advance(20)
	ok(#r.W.Ports.List() > 0, "open again")
	w:closeClient(m, true)
	w:advance(100)
	ok(#r.W.Ports.List() > 0, "still listed after 100 s")
	w:advance(70)
	eq(#r.W.Ports.List(), 0, "dropped")
	clean(w)
end)

test("ports: a rider who asks is answered within seconds, once for everybody", function()
	local w = newWorld()
	local m = mage(w, "Mia Frost")
	settle(w)
	open(m)
	w:advance(20)
	local r = rider(w, "Ana Smith", { class = "WARRIOR", spot = "Orgrimmar" })
	settle(w, 10)
	look(r)
	w:advance(5)
	local before = #hp(w, "B", "Mia Frost")
	if not row(r, "Mia Frost") then
		ok(r.W.Ports.Ask(), "the question goes out")
		w:advance(4)
	end
	ok(row(r, "Mia Frost"), "answered")
	ok(not r.W.Ports.Ask(), "not asked again within the minute")
	ok(#hp(w, "B", "Mia Frost") <= before + 1, "one answer")
	clean(w)
end)

test("ports: a price above the one shown refuses, at the click and at the Mage's end", function()
	local w, m, r, it = pair()
	m.W.Ports.SetPrice(PRICE + 100)
	w:advance(70)
	local t, why = r.W.Ports.Book(it.key, it.place, it.price)
	eq(t, nil) eq(why, "price")
	eq(#hp(w, "R"), 0, "nothing was sent")
	-- raised in the moment the booking was on its way: the Mage's window refuses it
	it = row(r, "Mia Frost", "Undercity")
	m.W.Ports.SetPrice(PRICE + 500)
	ok(r.W.Ports.Book(it.key, it.place, it.price), "booked at the price shown")
	w:advance(3)
	eq(r.W.Ports.Trip().state, "declined") eq(r.W.Ports.Trip().reason, "price")
	eq(#m.W.Ports.Riders(), 0, "she holds no rider")
	clean(w)
end)

test("ports: booked, invited, paid by trade, portal, landed: the whole trip", function()
	local w, m, r, it = pair()
	local trip = r.W.Ports.Book(it.key, it.place, it.price)
	ok(trip, "booked")
	eq(trip.state, "requesting")
	w:advance(6)
	eq(r.W.Ports.Trip().state, "ingroup", "the rider's trip")
	eq(#m.W.Ports.Riders(), 1)
	local mine = m.W.Ports.Riders()[1]
	eq(mine.state, "ingroup") eq(mine.city[2], "Undercity") eq(mine.price, PRICE)
	eq(m.W.Ports.Next(), nil, "nobody is served before paying")
	eq(m.W.Ports.Unpaid(), mine, "she is the one still to pay")
	m:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-0", UC)
	w:advance(2)
	eq(mine.state, "ingroup", "a portal cast before she paid is not hers")
	-- half of it first: not paid yet
	local function pay(copper)
		ok(w:openTrade(m, r), "the trade window opens")
		w:advance(1)
		w:tradeMoney(r, copper)
		w:advance(1)
		w:tradeAccept(r) w:tradeAccept(m)
		w:advance(5)
	end
	pay(PRICE / 2)
	w:advance(60) -- (that portal closes)
	ok(not mine.paid, "half is not paid")
	eq(r.W.Ports.Trip().paid, PRICE / 2, "the rider's side counts it")
	pay(PRICE / 2)
	ok(mine.paid, "paid in two trades")
	eq(m.W.Ports.Next(), mine, "she is next") eq(m.W.Ports.Unpaid(), nil)
	eq(r.W.Ports.Trip().paid, PRICE)
	eq(#m.W.db.portalLog, 1) eq(m.W.db.portalLog[1][4], PRICE)
	-- the portal is up
	m:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", UC)
	w:advance(2)
	eq(r.W.Ports.Trip().state, "portal")
	local trips = #r.W.db.rides
	w:move("Ana Smith", "Undercity")
	w:advance(3)
	eq(r.W.Ports.Trip().state, "done", "landed")
	eq(#r.W.db.rides, trips + 1, "one trip saved")
	w:advance(10)
	eq(#m.W.Ports.Riders(), 0, "the Mage's list is empty")
	ok(not r.W.InGroupWith("mia frost"), "and she is out of the Mage's group again")
	clean(w)
end)

test("ports: the Mage answers by hand: Accept invites, Decline says no", function()
	local w, m, r, it = pair({ manual = true })
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(3)
	eq(r.W.Ports.Trip().state, "requesting") eq(m.W.Ports.Riders()[1].state, "asking")
	m.W.Ports.Decline(m.W.Ports.Riders()[1])
	w:advance(3)
	eq(r.W.Ports.Trip().state, "declined") eq(#m.W.Ports.Riders(), 0)
	ok(r.W.Ports.Book(it.key, it.place, it.price), "asked again")
	w:advance(3)
	ok(m.W.Ports.Accept(m.W.Ports.Riders()[1]))
	w:advance(5)
	eq(r.W.Ports.Trip().state, "ingroup")
	clean(w)
end)

test("ports: either side cancels and the other knows", function()
	local w, m, r, it = pair()
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(5)
	r.W.Ports.Cancel()
	w:advance(3)
	eq(r.W.Ports.Trip().state, "cancelled") eq(#m.W.Ports.Riders(), 0, "the Mage's list")
	w:leave("Ana Smith")
	w:advance(3)
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(5)
	m.W.Ports.Remove(m.W.Ports.Riders()[1])
	w:advance(3)
	eq(r.W.Ports.Trip().state, "failed")
	clean(w)
end)

test("ports: an unanswered booking times out on both sides; so does an invite nobody takes", function()
	local w, m, r, it = pair({ manual = true })
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(50)
	eq(r.W.Ports.Trip().state, "timeout") eq(#m.W.Ports.Riders(), 0)
	r.W.db.autoAccept = false
	w:advance(30)
	it = row(r, "Mia Frost", "Undercity")
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(2)
	m.W.Ports.Accept(m.W.Ports.Riders()[1])
	w:advance(5)
	eq(r.W.Ports.Trip().state, "accepted")
	w:advance(125)
	eq(r.W.Ports.Trip().state, "failed") eq(#m.W.Ports.Riders(), 0)
	clean(w)
end)

test("ports: closing refuses who is still asking; a closed Mage refuses a booking", function()
	local w, m, r, it = pair({ manual = true })
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(3)
	m.W.Ports.Open(false)
	w:advance(3)
	eq(r.W.Ports.Trip().state, "declined") eq(#m.W.Ports.Riders(), 0)
	clean(w)
end)

test("ports: a Mage's riders are served in the order they booked, whatever they are called", function()
	for _, names in ipairs({ { "Zoe Last", "Ana Smith", "Mel Middle" }, { "Ana Smith", "Mel Middle", "Zoe Last" }, { "Mel Middle", "Zoe Last", "Ana Smith" },
		{ "Bob Stone", "Anita Lift", "Wuber Rocks" } }) do
		local w = newWorld()
		local m = mage(w, "Mia Frost")
		local rs = {}
		for i, n in ipairs(names) do rs[i] = rider(w, n, { class = "WARRIOR", spot = "Orgrimmar" }) end
		settle(w)
		for _, r in ipairs(rs) do look(r) end
		open(m)
		w:advance(20)
		for _, r in ipairs(rs) do
			local it = row(r, "Mia Frost", "Undercity")
			ok(r.W.Ports.Book(it.key, it.place, it.price), r.player.name .. " books")
			w:advance(2)
		end
		w:advance(8)
		for i, n in ipairs(names) do eq(m.W.Ports.Riders()[i].name, n, "place " .. i) end
		eq(m.W.Ports.Unpaid().name, names[1], "asked to pay first")
		for _, x in ipairs(m.W.Ports.Riders()) do x.paid = true end
		eq(m.W.Ports.Next().name, names[1], "served first")
		m.W.Ports.Remove(m.W.Ports.Riders()[1])
		eq(m.W.Ports.Next().name, names[2], "then the second")
		clean(w)
	end
end)

test("ports: no Mage's name changes what is listed or at what price", function()
	local function listed(a, b)
		local w = newWorld()
		local m1, m2 = mage(w, a), mage(w, b)
		local r = rider(w, "Ana Smith", { class = "WARRIOR", spot = "Orgrimmar" })
		settle(w)
		look(r)
		open(m1, 9000) open(m2, 7000)
		w:advance(20)
		local out = {}
		for _, it in ipairs(r.W.Ports.List()) do out[#out + 1] = (it.name == a and "first" or "second") .. it.place .. it.price .. it.state end
		table.sort(out)
		clean(w)
		return table.concat(out, ";")
	end
	local want = listed("Bob Stone", "Cal Brown")
	eq(listed("Cal Brown", "Bob Stone"), want)
	eq(listed("Anita Lift", "Cal Brown"), want, "a founder's name of Wuber's")
	eq(listed("Cal Brown", "Wuber Rocks"), want, "another")
end)

test("ports: only the player hides a Mage", function()
	local w, _, r = pair()
	ok(#r.W.Ports.List() > 0)
	r.W.db.hidden[r.W.Key("Mia Frost")] = true
	eq(#r.W.Ports.List(), 0, "hidden by the player")
	r.W.db.hidden[r.W.Key("Mia Frost")] = nil
	ok(#r.W.Ports.List() > 0)
	clean(w)
end)

test("ports: a stranger's messages move nobody's trip", function()
	local w, m, r, it = pair({ manual = true })
	local x = rider(w, "Eve Sly", { class = "ROGUE", spot = "Orgrimmar" })
	settle(w)
	ok(r.W.Ports.Book(it.key, it.place, it.price))
	w:advance(3)
	local id = r.W.Ports.Trip().id
	x.W.SendTo("Ana Smith", "HP", "p1", "A", id)
	x.W.SendTo("Mia Frost", "HP", "p1", "C", id)
	x.W.SendTo("Mia Frost", "HP", "p1", "L", id)
	w:advance(4)
	eq(r.W.Ports.Trip().state, "requesting") eq(m.W.Ports.Riders()[1].state, "asking")
	-- broken bookings are dropped
	for _, f in ipairs({ { "R" }, { "R", "x" }, { "R", "abc123", "Q", "8000" }, { "R", "abc123", "U", "-5" }, { "R", "abc123", "U", "nan" } }) do
		x.W.SendTo("Mia Frost", "HP", "p1", unpack(f))
	end
	w:advance(4)
	eq(#m.W.Ports.Riders(), 1, "only the real booking")
	clean(w)
end)
