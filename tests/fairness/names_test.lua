-- Fairness: no name puts a driver before another. The order may go by the price, the state, who waits, whether the
-- driver was heard first-hand, the player's own favourites, who let this player down, and a number that differs for
-- every rider. (Wuber 2.9.33 put its founders and marked players first; their names are among the ones tried here.)
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local V = dofile(T.dir .. "/lib/ghosts.lua")

local SPOT = "Ratchet"
local FOUNDERS = { "Anita Lift", "Farra Way", "Hayley Cab", "Wuber Rocks" }
local PLAIN = { "Bob Stone", "Ana Smith", "Zed Ozone", "Cal Brown", "Mia Frost", "Ugo Nash", "Eve Sly", "Aa Aa", "Ivo Kurz", "Oda Lind" }

-- what may decide: twelve drivers, no two alike
local SLOTS = {
	{ price = 5000 }, { price = 5100 }, { price = 9000 }, { price = 30000 }, { price = 6000, fav = true }, { price = 5000, down = true },
	{ price = 5000, queue = 2 }, { price = 5000, state = "busy", queue = 1 }, { price = 4999 + 2, state = "busy", queue = 3 },
	{ price = 5000, state = "paused" }, { price = 5200, told = true }, { price = 7000, seats = 0 },
}

local function rider(w, name)
	local r = T.rider(w, name or "Rita Rode", { spot = "Orgrimmar" })
	T.settle(w)
	return r
end

-- The drivers of SLOTS under these names, heard by r; the ties go by slot, so that only what is compared can differ.
local function hear(w, r, names, extra)
	local W, slotOf = r.W, {}
	for i, s in ipairs(SLOTS) do
		local o = { price = s.price, state = s.state, queue = s.queue, seats = s.seats, f = { [10] = "H" } }
		for k, v in pairs(extra and extra(i) or {}) do o.f[k] = v end
		V.say(w, r, names[i], o)
		local key = W.Key(names[i])
		slotOf[key] = i
		ok(W.drivers[key], names[i] .. " is listed")
		if s.told then W.drivers[key].told = true end
		if s.fav then W.db.favs[key] = true end
	end
	W.TieRank = function(key) return slotOf[key] or 99 end
	W.LetDown = function(key) return SLOTS[slotOf[key] or 0] ~= nil and SLOTS[slotOf[key]].down == true end
	return slotOf
end

-- every order the engine makes, as slot numbers
local function orders(r, slotOf)
	local W, out = r.W, {}
	local function put(what, list)
		local s = {}
		for i, d in ipairs(list) do s[i] = tostring(slotOf[d.key]) end
		out[#out + 1] = what .. ": " .. table.concat(s, " ")
	end
	put("sorted", W.DriversSorted())
	for _, order in ipairs({ "price", "ready", "best", "offer" }) do put(order, W.DriverList.Sorted(order)) end
	put("open for", W.DriverList.OpenFor(SPOT))
	put("open for, capped", W.DriverList.OpenFor(SPOT, 8000))
	put("booking", W.Booking.Plan(SPOT, 100000).drivers)
	local byslot = {}
	for key, i in pairs(slotOf) do byslot[i] = W.drivers[key] end
	local glow, pick = {}, {}
	for i, d in ipairs(byslot) do
		local g, second = W.Prominence(d)
		eq(second, nil, "no second answer about who the driver is")
		glow[i] = ("%.3f"):format(g)
		for j, e in ipairs(byslot) do pick[#pick + 1] = i ~= j and (tostring(W.PickBefore(d, e)) .. "/" .. tostring(W.LowerFare(d, e))) or "-" end
	end
	out[#out + 1] = "glow: " .. table.concat(glow, " ")
	out[#out + 1] = "picked: " .. table.concat(pick, " ")
	local s = W.DriverList.PlaceSummary()
	out[#out + 1] = "places: " .. (s[1] and (s[1].place .. " " .. s[1].drivers .. " " .. tostring(s[1].low)) or "none")
	return table.concat(out, "\n")
end

-- twelve names: a founder in each slot in turn, the rest drawn
local function namings()
	local out, seed = {}, 7
	local function draw(n) seed = seed * 16807 % 2147483647 return seed % n + 1 end
	for round = 1, 14 do
		local pool = {}
		for _, n in ipairs(PLAIN) do pool[#pool + 1] = n end
		for _, n in ipairs(FOUNDERS) do pool[#pool + 1] = n end
		local names = {}
		for i = 1, #SLOTS do names[i] = table.remove(pool, draw(#pool)) end
		if round <= #SLOTS then
			local f = FOUNDERS[(round - 1) % #FOUNDERS + 1]
			for i, n in ipairs(names) do if n == f then names[i] = names[round] end end
			names[round] = f
		end
		out[round] = names
	end
	return out
end

test("fairness: names swapped between the same drivers change no order, glow or pick", function()
	local want
	for i, names in ipairs(namings()) do
		local w = T.newWorld()
		local r = rider(w)
		local got = orders(r, hear(w, r, names))
		want = want or got
		eq(got, want, "names " .. table.concat(names, ", "))
		if i == 1 then
			ok(got:find("price: 1 "), "the cheapest leads the price order: " .. got)
			ok(got:find("open for: 5 "), "a favourite leads what is offered: " .. got)
		end
		T.clean(w)
	end
end)

test("fairness: a rider's own name moves nothing but the ties", function()
	local names, want = namings()[1], nil
	for _, me in ipairs({ "Rita Rode", "Aa Rode", "Zz Rode", "Anita Lift Jr", "Wuber TestCharacter" }) do
		local w = T.newWorld()
		local r = rider(w, me:match("^(%S+ %S+)"))
		if not (r.player.name == "Anita Lift") then
			local got = orders(r, hear(w, r, names))
			want = want or got
			eq(got, want, "for " .. me)
		end
		T.clean(w)
	end
end)

test("fairness: of N equal drivers each comes first for about one rider in N, whatever the names", function()
	local sets = {
		{ "Anita Lift", "Bob Stone" },
		{ "Anita Lift", "Farra Way", "Hayley Cab", "Wuber Rocks", "Bob Stone", "Zed Ozone" },
		{ "Aa Aa", "Aa Ab", "Aa Ac", "Aa Ad", "Zz Zz" },
	}
	for _, names in ipairs(sets) do
		local w = T.newWorld()
		local r = rider(w)
		local W = r.W
		for _, n in ipairs(names) do V.say(w, r, n, { price = 5000, f = { [10] = "H" } }) end
		local me, riders, n = W.myKey, 1500, #names
		for _, order in ipairs({ "price", "ready", "best", "offer" }) do
			local first, last = {}, {}
			for i = 1, riders do
				W.myKey = "rider " .. (i * 7919 % 100003) .. "x"
				local list = W.DriverList.Sorted(order)
				eq(#list, n, "everybody is listed")
				first[list[1].name], last[list[n].name] = (first[list[1].name] or 0) + 1, (last[list[n].name] or 0) + 1
			end
			-- (five standard deviations of a fair draw)
			local mean, room = riders / n, 5 * math.sqrt(riders / n * (1 - 1 / n))
			for _, name in ipairs(names) do
				ok(math.abs((first[name] or 0) - mean) <= room, ("%s first %d times of %d in \"%s\", fair is %.0f"):format(name, first[name] or 0, riders, order, mean))
				ok(math.abs((last[name] or 0) - mean) <= room, ("%s last %d times of %d in \"%s\", fair is %.0f"):format(name, last[name] or 0, riders, order, mean))
			end
		end
		W.myKey = me
		T.clean(w)
	end
end)

test("fairness: one rider's order among equal drivers is steady, and the booking asks in it", function()
	local w = T.newWorld()
	local r = rider(w)
	local names = { "Anita Lift", "Farra Way", "Bob Stone", "Zed Ozone", "Aa Aa" }
	local function say() for _, n in ipairs(names) do V.say(w, r, n, { price = 5000, f = { [10] = "H" } }) end end
	local function order(list) local o = {} for i, d in ipairs(list) do o[i] = d.name end return table.concat(o, ",") end
	say()
	local want = order(r.W.DriverList.Sorted("offer"))
	for _ = 1, 5 do
		w:advance(60)
		say()
		eq(order(r.W.DriverList.Sorted("offer")), want, "a minute later")
		eq(order(r.W.DriversSorted()), want, "the plain list too")
	end
	ok(r.W.Booking.Start(SPOT, 10000), "a booking starts")
	w:advance(1)
	eq(w:messages("R", r.player.name)[1].target, want:match("^[^,]+"), "the first of them is asked")
	T.clean(w)
end)

test("fairness: nobody is hidden except by the player", function()
	local w = T.newWorld()
	local r = rider(w)
	local W, all = r.W, {}
	for _, n in ipairs(FOUNDERS) do all[#all + 1] = n end
	for _, n in ipairs(PLAIN) do all[#all + 1] = n end
	for i, n in ipairs(all) do
		-- some claim Wuber's mark, truly or falsely, some do not
		V.say(w, r, n, { price = 5000 + i, service = i % 3 == 0 and "Anita Lift" or "", f = { [10] = "H", [25] = i % 2 == 0 and "1" or "", [34] = i % 4 == 0 and "1" or "" } })
	end
	w:advance(5)
	eq(#W.DriversSorted(), #all, "all are listed")
	for _, n in ipairs(all) do ok(not W.IsHidden(W.Key(n)), n .. " is not hidden") end
	eq(next(W.hiddenDrivers), nil, "nobody is kept aside")
	W.db.hidden[W.Key("Anita Lift")] = true
	W.db.hidden[W.Key("Bob Stone")] = true
	eq(#W.DriversSorted(), #all - 2, "the player hides two, any two")
	T.clean(w)
end)

test("fairness: the engine names no player", function()
	for _, file in ipairs(H.tocFiles("Hailstone")) do
		local src = T.readFile(H.ADDONS.Hailstone .. "/" .. file) or ""
		if file:find("%.lua$") then
			for _, s in ipairs(T.CHECK.stringLiterals(src)) do
				local text = type(s) == "table" and (s.text or s[1]) or s
				for _, n in ipairs(FOUNDERS) do ok(not tostring(text):find(n, 1, true), file .. " holds the name " .. n) end
			end
		end
	end
end)
