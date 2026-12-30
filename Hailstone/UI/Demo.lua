-- Module: UI.Demo
-- Purpose: /hail test: every screen with made-up people, for trying it alone. The engine is frozen first (W.Freeze) and
--   everything the screens ask of it is answered here, so nothing is sent, cast or traded. Stop reloads the UI, which brings
--   the real thing back; the saved file is never touched. Not in the release zip (tools/release.sh).
-- API: UI.Test()

local _, W = ...
local Mod = W.Module("UI.Demo", { "UI.Kit", "UI.Map", "UI.Secure", "UI.Drive", "UI.Strip", "UI.Call" })
local K = W.Mod("UI.Kit")
local UI = W.UI
local S            -- the scene now; a new one ends every timer of the last
local panel, big

local WARLOCKS = { -- name, place, copper, how it goes
	{ "Dorn Halloway", "Everlook", 7000 }, { "Nyx Hollow", "Everlook", 9000 }, { "Ashe Winterfell", "Everlook", 12000 },
	{ "Osric Vane", "Booty Bay", 5000 }, { "Tilda Grimsby", "Booty Bay", 8000, "declined" }, { "Morwen Ash", "Gadgetzan", 7500 },
	{ "Cassian Rook", "Gadgetzan", 7500 }, { "Vex Marlowe", "Ratchet", 4000 }, { "Hollis Crane", "Blackrock Mountain", 6000 },
	{ "Ysolde Pike", "Blackrock Mountain", 5000, "wait" }, { "Quill Thorne", "Dire Maul", 15000 }, { "Bram Sable", "Scarlet Monastery", 9500 },
	{ "Isolde Kerr", "Light's Hope Chapel", 20000, "silent" }, { "Ned Harrow", "Stratholme", 11000 }, { "Sable Wren", "Zul'Farrak", 6500 },
}
local MAGES = { { "Mira Sol", 5500, true }, { "Selwyn Frost", 8500, true }, { "Pim Cogwhistle", 7000, false } }
local RIDERS = { { "Serah Vow", "PALADIN" }, { "Jorah Flint", "WARRIOR" }, { "Lyra Moss", "DRUID" }, { "Tobin Hale", "HUNTER" }, { "Una Birch", "PRIEST" } }
local CLICKERS = { { "Bob Helper", "PRIEST" }, { "Cam Helper", "ROGUE" }, { "Dree Ashford", "PALADIN" } }
local VOTES = { [1] = { 91, 33 }, [2] = { 98, 140 }, [4] = { 100, 6 }, [6] = { 84, 19 }, [9] = { 95, 61 } }

---------------------------------------------------------------------------
-- Small things
---------------------------------------------------------------------------

local function later(secs, fn)
	local s = S
	W.After(secs, function()
		if S ~= s then return end
		fn()
		UI.Refresh()
	end)
end
local people = {} -- [key] = { name, class, place }
local function person(name, class, place)
	local key = W.Key(name)
	people[key] = { key = key, name = name, class = class, place = place }
	return key
end
local function has(list, key) for i, m in ipairs(list) do if m.key == key then return m, i end end end
local function join(key) if not has(S.group, key) then S.group[#S.group + 1] = people[key] end end
local function leave(key)
	local _, i = has(S.group, key)
	if i then table.remove(S.group, i) end
end
local function map(place)
	local p = place and W.ExactPlace(place)
	return p and p.mapID or nil
end
local function nextRider()
	S.nRider = S.nRider + 1
	local r = RIDERS[(S.nRider - 1) % #RIDERS + 1]
	return person(r[1], r[2], ({ "Gadgetzan", "Booty Bay", "Ratchet" })[S.nRider % 3 + 1]), r[1]
end
local function list(rows, name, copper, kind, place) table.insert(W.db[rows], { time(), place, name, copper, kind }) end

local function scene(role)
	W.ride = nil
	S = { role = role, group = {}, crew = {}, riders = {}, ports = {}, orders = {}, owed = {}, water = 0, bread = 0, nRider = 0 }
end

---------------------------------------------------------------------------
-- The rider
---------------------------------------------------------------------------

local LIVE = { requesting = true, accepted = true, ingroup = true, portal = true, arrived = true }
local function voteFor(key, name, place, kind) S.vote = { key = key, name = name, place = place, kind = kind } end

local function rider()
	local all, by = {}, {}
	for i, x in ipairs(WARLOCKS) do
		local p = W.ExactPlace(x[2])
		if p then
			local key = person(x[1], "WARLOCK", p.name)
			local d = { key = key, name = x[1], dest = p.name, price = x[3], state = "open", how = x[4], wait = x[4] == "wait" or nil }
			by[key], all[#all + 1] = d, d
			if VOTES[i] then people[key].votes = VOTES[i] end
		end
	end
	W.drivers = by
	function W.DriversSorted()
		local out = {}
		for _, d in ipairs(all) do if not W.IsHidden(d.key) then out[#out + 1] = d end end
		return out
	end
	function W.AlreadyAt(dest) return W.SamePlace((W.DestHere()), dest) end
	function W.RequestMacro() return nil end
	function W.CancelMacro() return nil end
	function W.RideActive() return W.ride ~= nil and LIVE[W.ride.state] == true end
	function W.RequestRide(key)
		local d = by[key]
		if W.RideActive() then return nil, "active" end
		local r = { id = W.NewRideId(), dest = d.dest, driver = d.name, driverKey = key, price = d.price, state = "requesting", at = W.Now() }
		W.ride = r
		local function go(secs, fn) later(secs, function() if W.ride == r then fn() end end) end
		if d.how == "silent" then go(8, function() r.state = "timeout" end) return r end
		go(2.5, function()
			if d.how == "declined" then r.state = "declined" return end
			r.state, r.position = "accepted", 2
			go(2.5, function()
				join(key)
				r.state, r.position = "ingroup", 1
				if d.wait then r.ritual = { phase = "w" } end
				go(d.wait and 6 or 3, function()
					r.ritual, r.state, r.summonUp, r.noBoxAt = nil, "portal", true, math.huge -- (the game shows no box here, and none is missed)
					go(4, function() r.state, r.summonUp = "arrived", nil end)
				end)
			end)
		end)
		return r
	end
	function W.FareLeft() return W.ride and W.ride.price - (W.ride.paid or 0) or 0 end
	function W.ClearRide()
		if W.ride then leave(W.ride.driverKey) end
		W.ride = nil
	end
	W.CancelRide, W.EndRide = W.ClearRide, W.ClearRide

	-- a place without a Warlock: somebody comes after a while
	local B = W.Bounty
	function B.Mine()
		if S.want then S.want.left = 1800 - (time() - S.want.at) end
		return S.want
	end
	function B.Cancel(why)
		S.want = nil
		W.Fire("BOUNTY", "mine", nil, why or "cancel")
	end
	function B.Pin(place, copper)
		local want = { place = place, copper = copper, at = time() }
		S.want = want
		W.Fire("BOUNTY", "mine", want)
		later(8, function()
			if S.want ~= want then return end
			local key = person("Corvin Ashby", "WARLOCK", place)
			by[key] = by[key] or { key = key, name = "Corvin Ashby", state = "open" }
			by[key].dest, by[key].price = place, copper
			if not has(all, key) then all[#all + 1] = by[key] end
			S.want = nil
			W.Fire("BOUNTY", "mine", nil, "served", "Corvin Ashby")
		end)
		return true
	end
	function B.Demand() return S.demand or {} end
end

local function mages()
	local P, E = W.Ports, W.Eats
	local here = (W.DestHere()) or ""
	local cities, home = {}, nil
	for _, c in ipairs(P.CITIES) do if c[4] == W.Faction() then cities[#cities + 1] = c home = home or c[2] end end
	if here == "" then here = home end
	local away = here == cities[2][2] and home or cities[2][2]
	for _, m in ipairs(MAGES) do person(m[1], "MAGE", m[3] and here or away) end
	function P.List()
		local out = {}
		for i, m in ipairs(MAGES) do
			local from = m[3] and here or away
			for n = 1, 2 do
				local c = cities[(i + n) % #cities + 1]
				if not W.SamePlace(c[2], from) then
					out[#out + 1] = { kind = "portal", key = W.Key(m[1]), name = m[1], place = c[2], from = from, mapID = map(from), price = m[2], state = "open" }
				end
			end
		end
		return out
	end
	function P.Trip() return S.trip end
	function P.Active() return S.trip ~= nil and S.trip.state ~= "done" end
	function P.Ask() end
	function P.RequestMacro() return nil end
	function P.Clear()
		if S.trip then leave(S.trip.key) end
		S.trip = nil
	end
	P.Cancel = P.Clear
	function P.Book(key, place, price)
		local o
		for _, x in ipairs(P.List()) do if x.key == key and x.place == place then o = x end end
		local t = { id = W.NewRideId(), key = key, name = o.name, place = place, from = o.from, mapID = o.mapID, price = price, state = "requesting", at = W.Now() }
		S.trip = t
		later(2.5, function()
			if S.trip ~= t then return end
			join(key)
			t.state, t.here = "ingroup", W.SamePlace(o.from, here)
			if not t.here then later(6, function() t.here = true end) end
		end)
		return t
	end

	-- food and water
	function E.IsOn() return true end
	function E.AskMages() end
	function E.Couriers()
		local out = {}
		for _, m in ipairs(MAGES) do
			out[#out + 1] = { key = W.Key(m[1]), name = m[1], map = map(m[3] and here or away), sameZone = m[3], fee = m[2] - 1500, water = "r", food = "r" }
		end
		return out
	end
	function E.MyOrder() return S.food end
	function E.PlaceOrder(key, _, fee)
		local o = { id = W.NewRideId(), state = "waiting", at = W.Now(), mage = key, mageName = people[key].name, fee = fee, map = map(people[key].place), yards = 180 }
		S.food = o
		later(2.5, function()
			o.state = "accepted"
			for i = 1, 5 do later(i * 1.5, function() o.yards = 180 - i * 35 end) end
			later(9, function() if o.state == "accepted" then o.state = "delivered" end end)
		end)
		return o.id
	end
	function E.Distance() return S.food and S.food.yards or 5 end
	function E.TradeWarning() return nil end
end

---------------------------------------------------------------------------
-- The Warlock
---------------------------------------------------------------------------

local function warlock()
	local DR, J = W.Drive, W.Jobs
	local char = {}
	for k, v in pairs(DR.char()) do char[k] = v end
	char.price, char.dest, char.captain, char.roam = 50000, "", "", nil
	W.Provider = function() return nil end
	DR.offers = {}
	function DR.char() return char end
	function DR.Lock() return nil end
	function DR.Mode() return "sell" end
	function DR.IsWarlock() return S.role == "lock" end
	function DR.InCrew() return false end
	function DR.IsCaptain() return true end
	function DR.SetPrice(v) char.price = v end
	function DR.EffectivePrice() return char.price end
	function DR.SetDest(v) char.dest = v or "" end
	function DR.Dest() return char.dest ~= "" and char.dest or (W.DestHere()) or "" end
	function DR.Roam() return char.roam == true end
	function DR.SetRoam(on) char.roam = on and true or nil end
	function DR.IsOpen() return S.open == true end
	DR.Active = DR.IsOpen
	function DR.Role() return S.open and "driver" or nil end
	function DR.IsPaused() return S.paused == true end
	function DR.SetPaused(on) S.paused = on or nil end
	function DR.ShiftSummary() end
	function DR.LeaveCrew() end
	function DR.OfferCrew() end
	function DR.AnswerOffer() end
	function DR.Cut() return {} end
	function DR.Crew()
		local out = { { name = W.myName, key = W.myKey, me = true } }
		for _, m in ipairs(S.crew) do out[#out + 1] = m end
		return out
	end
	function DR.CrewStops() return #S.crew < 2 end
	DR.CrewShort = DR.CrewStops
	function DR.AddPlainHelper(name) S.crew[#S.crew + 1] = people[W.Key(name)] end
	function DR.RemoveCrew(name)
		local _, i = has(S.crew, W.Key(name))
		if i then table.remove(S.crew, i) end
	end
	function DR.SetOpen(on)
		if on and not char.roam and #S.crew < 2 then return false, "crew" end
		S.open, S.paused, S.riders, S.calling = on or nil, nil, {}, nil
		if on then
			S.shift = (S.shift or 0) + 1
			local shift = S.shift
			local function again()
				later(#S.riders == 0 and 5 or 14, function()
					if not S.open or S.shift ~= shift then return end
					if #S.riders < 3 and not S.paused then Mod.RiderAsks() end
					again()
				end)
			end
			again()
		end
		return true
	end
	function DR.Sorted() return S.riders end
	function DR.UnfinishedCount()
		local n = 0
		for _, c in ipairs(S.riders) do if c.state ~= "lead" and c.state ~= "paid" then n = n + 1 end end
		return n
	end
	function DR.Due(c) return c.price end
	function DR.RoamWaiting()
		if not (S.open and char.roam and #S.crew < 2) then return false end
		for _, c in ipairs(S.riders) do if c.state ~= "lead" then return true end end
		return false
	end
	local function hop()
		if #S.crew < 2 then return end
		for _, c in ipairs(S.riders) do
			if c.state == "queued" then
				c.state = "invited"
				later(2, function() if c.state == "invited" then c.state = "joined" join(c.key) end end)
			end
		end
	end
	function DR.Invite(c)
		if type(c) ~= "table" then return end
		c.state = "queued"
		hop()
		if DR.RoamWaiting() and not S.calling then J.Call() end
	end
	function DR.Remove(c)
		local _, i = has(S.riders, c.key)
		if i then table.remove(S.riders, i) end
		leave(c.key)
	end
	function DR.SetPriority(c) for _, x in ipairs(S.riders) do x.priority = x == c or nil end end
	function DR.MarkPaid(c)
		c.state = "paid"
		later(4, function() DR.Remove(c) end)
	end
	function Mod.RiderAsks()
		local key, name = nextRider()
		if has(S.riders, key) then return end
		S.riders[#S.riders + 1] = { key = key, name = name, state = "lead", price = char.price }
	end

	-- the big button: the engine's own is a secure one, so a plain one stands in its place
	local function up()
		for _, c in ipairs(S.riders) do if c.priority and c.state == "joined" then return c end end
		for _, c in ipairs(S.riders) do if c.state == "joined" then return c end end
	end
	function Mod.Big()
		if not (big and big:IsShown()) then return end
		local c, busy = up(), nil
		for _, x in ipairs(S.riders) do if x.state == "summoned" or x.state == "arrived" then busy = x end end
		if busy then big:Set(busy.state == "summoned" and "Summoning" or W.Lf("%s owes %s", W.ShowName(busy.name, "rider"), W.Money(busy.price or 0)), false)
		elseif c then big:Set("Summon " .. W.ShowName(c.name, "rider"), true)
		else big:Set(DR.RoamWaiting() and W.L["Waiting for clickers"] or W.L["Summon"], false) end
	end
	local function summon()
		local c = up()
		if not c then return end
		W.Sound("click")
		c.state = "summoned"
		later(3, function()
			c.state = "arrived"
			later(3, function()
				DR.MarkPaid(c)
				W.Ports.Log(DR.Dest(), c.name, c.price, "summon")
				if char.roam then
					for _, m in ipairs(S.crew) do
						local o = has(S.owed, m.key)
						if not o then
							o = { key = m.key, name = m.name, clicks = 0, owed = 0 }
							S.owed[#S.owed + 1] = o
						end
						o.clicks, o.owed = o.clicks + 1, o.owed + J.Pay()
					end
				end
			end)
		end)
		UI.Refresh(true)
	end
	pcall(DR.Button.Dock, nil)
	function DR.Button.Dock(slot)
		if not big then big = K.Big(UIParent, 300, 40, summon) end
		big:SetShown(slot ~= nil)
		if not slot then return end
		big:SetParent(slot)
		big:ClearAllPoints()
		big:SetAllPoints(slot)
		big:SetFrameLevel(slot:GetFrameLevel() + 5)
		big.label:SetFontObject(slot:GetWidth() < 200 and "GameFontNormal" or "GameFontNormalLarge")
		Mod.Big()
	end

	-- clickers for hire: nobody comes for less than 50 silver
	function J.Near() return 2 end
	function J.CanCall()
		if S.open and char.roam and #S.crew < 2 then return true end
		return false, S.open and "crew" or "off"
	end
	function J.Calling() return S.calling end
	function J.StopCall() S.calling = nil end
	function J.Call()
		local c = { need = 2 - #S.crew, yes = {}, asked = 2, untilAt = W.Now() + 60 }
		S.calling = c
		if J.Pay() < 5000 then
			later(10, function() if S.calling == c then S.calling = nil W.Fire("JOBS", "late") end end)
			return true
		end
		local n = 0
		for _, x in ipairs(CLICKERS) do
			local key = person(x[1], x[2], DR.Dest())
			if n < c.need and not has(S.crew, key) then
				n = n + 1
				later(n * 3, function()
					if S.calling ~= c then return end
					c.yes[#c.yes + 1] = x[1]
					join(key)
					S.crew[#S.crew + 1] = people[key]
					if #S.crew >= 2 then S.calling = nil end
					hop()
				end)
			end
		end
		return true
	end
	function J.Owed() return S.owed end
	function J.Settle(key)
		local _, i = has(S.owed, key)
		if i then table.remove(S.owed, i) end
	end
end

---------------------------------------------------------------------------
-- The clicker
---------------------------------------------------------------------------

local function clicker()
	local J = W.Jobs
	function J.On() return S.on == true end
	function J.SetOn(on)
		S.on, S.offer = on and true or nil, nil
		if on then later(4, function() Mod.Offer() end) end
		return true
	end
	function J.Offer() return S.offer end
	function J.My() return S.my end
	function J.OwedMe() return {} end
	function J.Now() end
	function J.Take()
		local o = S.offer
		if not o then return false end
		S.offer, S.on = nil, nil
		local my = { key = o.key, name = o.name, place = o.place, pay = o.pay, clicks = 0, owed = 0, paid = 0, joined = true }
		S.my = my
		join(o.key)
		for i = 1, 3 do later(i * 4, function() if S.my == my and not my.ended then my.clicks, my.owed = i, i * my.pay end end) end
		later(17, function()
			if S.my ~= my then return end
			W.Ports.Log(my.place, my.name, my.owed, "summon")
			my.paid, my.owed, my.ended = my.owed, 0, true
			leave(my.key)
		end)
		return true
	end
	function J.Pass()
		S.offer = nil
		later(8, function() Mod.Offer() end)
	end
	function J.Quit()
		if S.my then leave(S.my.key) end
		S.my = nil
	end
	function Mod.Offer()
		if not S.on or S.offer then return end
		local x = WARLOCKS[2]
		S.offer = { key = person(x[1], "WARLOCK", x[2]), name = x[1], place = x[2], mapID = map(x[2]), pay = math.max(10000, J.MinPay()), untilAt = W.Now() + 30 }
		later(30, function() if S.offer and S.offer.untilAt <= W.Now() + 1 then S.offer = nil end end)
		if J.Auto() then J.Take() else W.Fire("JOBS", "offer") end
	end
end

---------------------------------------------------------------------------
-- The Mage
---------------------------------------------------------------------------

local function mage()
	local P, E = W.Ports, W.Eats
	function P.IsMage() return S.role == "mage" end
	function P.Known()
		local out = {}
		if S.role == "mage" then for _, c in ipairs(P.CITIES) do if c[4] == W.Faction() then out[#out + 1] = c end end end
		return out
	end
	function P.Cities()
		local out = {}
		for _, c in ipairs(P.Known()) do if P.CityOn(c[1]) then out[#out + 1] = c end end
		return out
	end
	local function busy()
		local s = S
		local function again()
			later(#S.ports + #S.orders == 0 and 5 or 14, function()
				if S ~= s or not (S.open or S.cook) then S.asks = nil return end
				if #S.ports + #S.orders < 3 then Mod.MageAsked() end
				again()
			end)
		end
		if not S.asks then S.asks = true again() end
	end
	function P.IsOpen() return S.role == "mage" and S.open == true end
	function P.Open(on)
		S.open = on or nil
		if on then busy() end
		return true
	end
	function P.Riders() return S.ports end
	function P.Accept(r)
		r.state = "invited"
		later(2, function()
			r.state = "ingroup"
			join(r.key)
			later(4, function() P.MarkPaid(r) end)
		end)
	end
	function P.Remove(r)
		local _, i = has(S.ports, r.key)
		if i then table.remove(S.ports, i) end
		leave(r.key)
	end
	P.Decline = P.Remove
	function P.MarkPaid(r) r.paid = true end
	function P.Next() for _, r in ipairs(S.ports) do if r.paid and not r.up then return r end end end
	function P.Unpaid() for _, r in ipairs(S.ports) do if r.state == "ingroup" and not r.paid then return r end end end
	function P.PortalSpell(c) return "Portal: " .. c[2] end
	function P.Runes() return 10 end
	function P.Cooldown() return 0 end

	function E.SignUp() end
	function E.Delivering() return S.cook == true end
	function E.SetDelivering(on)
		S.cook = on or nil
		if on then busy() end
	end
	function E.Offers() return S.orders end
	local function order(id) for i, o in ipairs(S.orders) do if o.id == id then return o, i end end end
	function E.AcceptOrder(id) order(id).state = "accepted" end
	function E.CancelOrder(id)
		if S.food and S.food.id == id then S.food = nil return end
		local _, i = order(id)
		if i then table.remove(S.orders, i) end
	end
	E.DeclineOrder = E.CancelOrder
	function E.Stock() return { water = S.water, food = S.bread } end
	function Mod.MageAsked()
		local key, name = nextRider()
		local cities = P.Cities()
		if has(S.ports, key) then return end
		if #cities > 0 and (not S.cook or S.nRider % 3 ~= 0) then
			S.ports[#S.ports + 1] = { key = key, name = name, city = cities[S.nRider % #cities + 1], price = P.Price(), state = "asking" }
		else
			S.orders[#S.orders + 1] = { id = W.NewRideId(), buyer = key, buyerName = name, map = map(people[key].place), state = "waiting", fee = E.Fee(),
				rows = { { item = E.ITEMS.water[7], stacks = 2 }, { item = E.ITEMS.food[7], stacks = 1 } } }
		end
	end
end

---------------------------------------------------------------------------
-- A group that calls a Warlock, and the Warlock it calls
---------------------------------------------------------------------------

local function group()
	local C = W.Call
	local off = {}
	local function fire(what) W.Fire("CALL", what) end
	function C.Missing()
		local out = {}
		for _, m in ipairs(S.group) do if m.away then out[#out + 1] = { key = m.key, name = m.name, class = m.class, unit = "party1", on = not off[m.key] } end end
		return out
	end
	function C.Toggle(key) off[key] = not off[key] or nil end
	function C.Count()
		local n = 0
		for _, m in ipairs(C.Missing()) do if m.on then n = n + 1 end end
		return n
	end
	function C.Place() return (W.DestHere()) end
	function C.Why()
		if not W.InGroup() then return "group" end
		if C.Count() == 0 then return "missing" end
	end
	function C.State() return S.call end
	function C.Leads() return true end
	function C.MakesRaid() return false end
	function C.Casting() return false end
	function C.Portal() return false end
	function C.Paid() end
	function C.Owes() return 0 end
	function C.Mate() return false end
	function C.Left() return S.call and math.max(0, 600 - (W.Now() - S.call.at)) or 0 end
	function C.Again() S.call.over, S.call.at = nil, W.Now() end
	function C.Due() return S.call.price, #C.Missing(), 0 end
	function C.JobDue(c) return c.price, #C.Missing(), c.n - #C.Missing() end
	function C.Summoned() return false end
	function C.NextSummon() return C.Missing()[1] end
	function C.Start()
		if C.Why() then return false end
		S.call = { id = W.NewRideId(), at = W.Now(), n = C.Count(), price = C.Price(), place = C.Place(), zones = { GetRealZoneText() or "Durotar" }, found = {}, step = 0 }
		return true
	end
	function C.Stop() S.call = nil end
	function C.List() return S.call and S.call.found or {} end
	function C.NextSearch()
		local wait = S.call.whoAt and S.call.whoAt + 5 - W.Now() or 0
		if wait > 0 then return nil, wait end
		return S.call.zones[1]
	end
	function C.Search()
		local s = S.call
		s.whoAt, s.whoOpen, s.searched = W.Now(), true, s.zones[1]
		later(1, function()
			s.whoOpen = nil
			for i = #s.found + 1, 3 do
				local x = WARLOCKS[i + 5]
				s.found[i] = { key = person(x[1], "WARLOCK"), name = x[1], level = 60 - i * 3, area = s.zones[1], n = i }
			end
		end)
	end
	function C.WhisperMacro(r) return "/w " .. r.name end
	function C.Whispered(r)
		r.asked = true
		later(3, function() r.yes = true fire("yes") end)
	end
	function C.Invite(r)
		r.invitedAt = W.Now()
		later(2, function()
			join(r.key)
			r.near = true
			S.call.lock = r
			local n = 0
			for _, m in ipairs(S.group) do
				if m.away then
					n = n + 1
					later(2 + n * 4, function() m.away = nil end)
				end
			end
		end)
		return true
	end
	function C.Warlock() return S.call and S.call.lock end
	function C.BackToParty() return false end

	function C.Answer(c, yes)
		if not yes then return end
		S.job = c
		later(3, function()
			c.inIt = true
			join(c.key)
			for i = 2, 3 do
				local key = person(CLICKERS[i][1], CLICKERS[i][2])
				people[key].away = true
				join(key)
			end
		end)
	end
	function C.Job() if S.job then return S.job, S.job.inIt == true end end
	function C.EndJob() S.job, S.group = nil, {} end
	function C.SummonMacro(m) return "/summon " .. m.key end
	function Mod.Called()
		W.Fire("CALL_HEARD", { id = W.NewRideId(), key = person(CLICKERS[1][1], CLICKERS[1][2]), name = CLICKERS[1][1], n = 2, price = 20000, place = (W.DestHere()) or "", at = W.Now() })
	end
end

---------------------------------------------------------------------------
-- What the screens ask of the game
---------------------------------------------------------------------------

-- A click that would whisper or cast: here it only has its effect.
local function pretend(macro)
	if type(macro) ~= "string" then return nil, false end
	if macro == "/reload" then return macro, true end
	local key = macro:match("^/summon (.+)$")
	if key and people[key] then
		later(3, function()
			people[key].away = nil
			if #W.Call.Missing() == 0 then later(3, function() if S.job then S.job.got = S.job.price W.Ports.Log(S.job.place, S.job.name, S.job.price, "summon") end end) end
		end)
	elseif macro:find("^/cast Portal") then
		local r = W.Ports.Next()
		if r then
			r.up = true
			W.Ports.Log(r.city[2], r.name, r.price)
			later(4, function() W.Ports.Remove(r) end)
		end
	elseif macro:find("^/cast") then
		if S.water < 40 then S.water = S.water + 20 else S.bread = S.bread + 20 end
	elseif macro:find("^/target") then
		for _, o in ipairs(S.orders) do
			if o.state == "accepted" then
				S.water, S.bread = 0, 0
				W.Ports.Log(nil, o.buyerName, o.fee)
				W.Eats.CancelOrder(o.id)
				break
			end
		end
	end
	return nil, true
end

-- "Pay": the trade happens by itself.
local function pay(unit)
	local key = tostring(unit):match("^demo:(.+)$")
	later(1.5, function()
		local r, t = W.ride, S.trip
		if r and r.driverKey == key and r.state == "arrived" then
			r.paid, r.state = r.price, "done"
			table.insert(W.db.rides, { id = r.id, at = time(), dest = r.dest, driver = r.driver, price = r.price })
			voteFor(key, r.driver, r.dest, "summon")
			leave(key)
		elseif t and t.key == key then
			t.paid = t.price
			later(3, function()
				t.state = "portal"
				later(6, function()
					t.state = "done"
					W.Ports.Log(t.place, t.name, -t.price)
					voteFor(key, t.name, t.place, "portal")
				end)
			end)
		elseif S.call and S.call.lock and S.call.lock.key == key then
			S.call.lock.paid = S.call.price
		else
			W.Jobs.Settle(key)
		end
	end)
end

local function game()
	local nothing = function() return true end
	for _, name in ipairs({ "SendTo", "SendChannel", "SendChannelOn", "Invite", "LeaveGroup", "AcceptInvite" }) do W[name] = nothing end
	local unitName = W.UnitName
	function W.Try(what, fn, ...)
		if what == "trade-open" then return pay(...) end
	end
	function W.UnitName(unit)
		local i = type(unit) == "string" and tonumber(unit:match("^party(%d)$"))
		if i then return S.group[i] and S.group[i].name end
		if unit == "npc" or unit == "target" then return nil end
		return unitName(unit)
	end
	function W.InGroup() return #S.group > 0 end
	function W.InGroupWith(key) return has(S.group, W.Key(key)) ~= nil end
	function W.TradePartnerOK() return false end
	function K.ClassOf(key)
		local p = people[key]
		if p then return p.class, has(S.group, key) and "demo:" .. key or nil end
	end
	function K.Near(unit) return unit ~= nil end
	function K.Beside(unit) return type(unit) == "string" and unit:find("^demo:") ~= nil or W.UnitName(unit) ~= nil end
	local found
	function W.WhoOpen() return found == "asked" end
	function W.WhoWait() return found == "asked" and 1 or 0 end
	function W.Who(zone, _, _, each, done)
		found = "asked"
		later(1, function()
			found = nil
			for i, m in ipairs(MAGES) do
				person(m[1], "MAGE")
				each(m[1], 62 - i * 4, zone)
			end
			done()
		end)
		return true
	end
	local F = W.FindMage
	local asked = F.Whispered
	function F.Whispered(r)
		asked(r)
		later(3, function() F.Replied(r) end)
	end
	function F.Invite(r)
		r.invitedAt = W.Now()
		later(2, function() join(r.key) end)
		return true
	end
	function K.Face(tex, unit)
		local p = people[tostring(unit):match("^demo:(.+)$") or ""]
		K.ClassIcon({ tex = tex }, p and p.class or "PRIEST")
	end
	function K.ZoneOf(unit)
		local p = people[tostring(unit):match("^demo:(.+)$") or ""]
		local id = p and map(p.place)
		return id and W.PlaceLabel(p.place) or "", id
	end
	W.Mod("UI.Secure").clean = pretend
	local V = W.Votes
	function V.Ask() end
	function V.Of(key)
		local v = people[key] and people[key].votes
		if v then return v[1], v[2] end
	end
	function V.Can() return S.vote ~= nil end
	function V.Trip() return S.vote end
	function V.Give(up)
		local p = people[S.vote.key]
		local v = p.votes or { 0, 0 }
		p.votes = { math.floor((v[1] * v[2] + (up and 100 or 0)) / (v[2] + 1) + 0.5), v[2] + 1 }
		S.vote = nil
		return true
	end
	if W.Heard then function W.Heard.On() return false end end
	function UI.MayOpen() return true end
end

---------------------------------------------------------------------------
-- The panel at the side
---------------------------------------------------------------------------

local function group3(away)
	for i, x in ipairs(CLICKERS) do
		local key = person(x[1], x[2])
		people[key].away = away and i > 1 or nil
		join(key)
	end
end

local ROLES = {
	{ "Rider", function() scene("rider") UI.Open("Ride") end },
	{ "Warlock", function() scene("lock") group3() UI.Open("Drive") end },
	{ "Mage", function() scene("mage") UI.Open("Drive") end },
	{ "Clicker", function() scene("rider") UI.Open("Drive") end },
	{ "Group", function() scene("rider") group3(true) UI.Open("Ride") end },
	{ "Called Warlock", function() scene("lock") UI.Hide() Mod.Called() end },
	{ "Requested Warlock", function()
		scene("lock")
		group3()
		UI.Hide()
		local want, here = W.Mod("UI.Want"), (W.DestHere()) or "Orgrimmar"
		for k in pairs(want.asked) do want.asked[k] = nil end
		S.demand = { { place = here, riders = 2, low = 8000, high = 10000, newest = 0 }, { place = "Everlook", riders = 1, low = 15000, high = 15000, newest = 0 } }
		later(1, function() W.Fire("BOUNTY", "demand") end)
	end },
	{ "All pop-ups", function() scene("rider") UI.Hide() Mod.AllCards() end },
}

-- Every pop-up there is, a few at a time: the next ones follow as these are answered.
function Mod.AllCards()
	local M, w, bag = K.Money, W.L, K.ItemIcon(8079, "Interface\\Icons\\INV_Drink_18")
	local stone, yes, no = UI.OfferIcon("summon"), W.L["Accept"], W.L["Decline"]
	local book = function() return nil end
	for _, c in ipairs({
		{ id = "p1", class = "PALADIN", titleClass = "PALADIN", title = "Serah Vow", sub = "Gadgetzan", right = M(50000), buttons = { { yes }, { no } } },
		{ id = "p2", class = "WARLOCK", title = W.Lf("Click at %s", "Everlook"), sub = "Nyx Hollow", right = M(10000), untilAt = W.Now() + 90, buttons = { { yes }, { no } } },
		{ id = "p3", icon = stone, title = "Everlook", sub = W.Plural(2, "%d wants a summon", "%d want a summon"), right = M(10000), untilAt = W.Now() + 90, buttons = { { w["Start"] }, { w["Not now"] } } },
		{ id = "p4", class = "WARLOCK", title = W.Lf("Summon to %s", "Everlook"), sub = "Corvin Ashby", subClass = "WARLOCK", right = M(10000), untilAt = W.Now() + 90, buttons = { { w["Book"], nil, book }, { w["Not now"] } } },
		{ id = "p10", title = "Kargath", sub = w["No Warlock came"], buttons = { { w["Ask again"] }, { w["Close"] } } },
		{ id = "p5", icon = stone, title = "Blackrock Mountain", sub = W.Plural(2, "Summon %d player", "Summon %d players"), right = M(20000), untilAt = W.Now() + 90, buttons = { { yes }, { no } } },
		{ id = "p6", class = "WARLOCK", titleClass = "WARLOCK", title = "Vex Marlowe", sub = w["Will summon"], buttons = { { w["Invite"] }, { no } } },
		{ id = "p7", class = "WARLOCK", titleClass = "WARLOCK", title = "Dorn Halloway", sub = w["Wants you as a clicker"], buttons = { { yes }, { no } } },
		{ id = "p8", icon = bag, title = "Lyra Moss", sub = W.Lf("%d water", 40) .. ", Tanaris", right = M(5000), buttons = { { yes }, { no } } },
		{ id = "p9", class = "WARLOCK", titleClass = "WARLOCK", title = "Nyx Hollow", sub = w["How was the trip?"], buttons = { { "|TInterface\\AddOns\\Hailstone\\Art\\ThumbUp:24:24|t" }, { "|TInterface\\AddOns\\Hailstone\\Art\\ThumbDown:24:24|t" } } },
	}) do UI.Card(c) end
end
Mod.Roles = ROLES

local function build()
	panel = CreateFrame("Frame", "HailstoneTest", UIParent)
	panel:SetSize(190, 74 + (#ROLES + 1) * 38)
	panel:SetPoint("LEFT", 12, 0)
	panel:SetFrameStrata("DIALOG")
	panel:SetClampedToScreen(true)
	panel:EnableMouse(true)
	panel:SetMovable(true)
	panel:RegisterForDrag("LeftButton")
	panel:SetScript("OnDragStart", panel.StartMoving)
	panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
	K.Panel(panel)
	panel.roles = {}
	local title = K.Text(panel, "GameFontNormalLarge", nil, nil, 150, "CENTER")
	title:SetPoint("TOP", 0, -18)
	title:SetText("Test mode")
	for i, r in ipairs(ROLES) do
		local b = K.Button(panel, r[1], 150, 32, function()
			W.Sound("click")
			r[2]()
			UI.Refresh(true)
		end)
		b:SetPoint("TOP", 0, -44 - (i - 1) * 38)
		panel.roles[r[1]] = b
	end
	local stop = K.Button(panel, "Stop", 150, 32)
	UI.Secure.Arm(stop, function() return "/reload" end, UI.AfterReload)
	panel.stop = stop
	stop:SetPoint("BOTTOM", 0, 16)
end

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

function UI.Test()
	if panel then return panel:SetShown(not panel:IsShown()) end
	if W.InCombat() then return UI.Toast(W.L["In combat"], "warn") end
	if W.InGroup() then return UI.Toast(W.L["Leave your group first"], "warn") end
	if W.Drive.IsOpen() or W.Ports.IsOpen() or W.Eats.Delivering() or W.Jobs.On() or UI.Journey() then return UI.Toast(W.L["Stop first"], "warn") end
	W.Freeze()
	W.db = copy(W.db)
	function W.InitDB() return W.db end
	if type(W.db.portalLog) ~= "table" then W.db.portalLog = {} end
	W.db.onlyWhenOpened = nil
	W.Drive.db = nil -- (its own handle on the saved file)
	W.Drive.InitDB()
	scene("rider")
	game()
	rider()
	mages()
	warlock()
	clicker()
	mage()
	group()
	build()
	W.Every(0.5, function() Mod.Big() end)
	ROLES[1][2]()
end
