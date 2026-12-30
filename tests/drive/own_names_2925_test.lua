-- 2.9.25: three things a driver's own set-up got wrong.
--  1. A place name of the driver's own with the real place under "Also called": every ride booked through Wuber was refused.
--  2. A crew Warlock who learned to summon after joining never came onto the list of who summons.
--  3. The EU's RP-PvP servers were not built in, and one server had a type its players do not agree on.
-- Loaded by tests/run.lua with its helper table T.
local T = ...
local test, eq, ok, H = T.test, T.eq, T.ok, T.H
local function key(n) return (n:lower():gsub("[%s%-]+", " ")) end
local BEA, MIA, PIA, DAN = "Bea Jones", "Mia Stone", "Pia Rose", "Dan Miller"

-- Bea drives in Orgrimmar with two clickers; dest, words: her place name and its "Also called" words
local function drive(dest, words)
	local w = T.newWorld()
	local function crew(me)
		local out = {}
		for _, n in ipairs({ BEA, MIA, PIA }) do
			if n ~= me then out[#out + 1] = { name = n, role = n == BEA and "lock" or "helper", app = true } end
		end
		return { Hailstone = { chars = { [key(me)] = { crew = out, captain = me == BEA and "" or BEA, wizard = true,
			dest = me == BEA and dest or nil, destWords = me == BEA and words or nil } } } }
	end
	local bea = w:addClient(BEA, { spot = "Orgrimmar", class = "WARLOCK", saved = crew(BEA) })
	for _, n in ipairs({ MIA, PIA }) do w:addClient(n, { spot = "Orgrimmar", class = "PRIEST", saved = crew(n) }) end
	w:group({ BEA, MIA, PIA })
	T.settle(w)
	ok(bea.W.Drive.SetOpen(true), "setup: open")
	w:advance(3)
	return w, bea
end
local function rowState(bea)
	local c = bea.W.Drive.customers[key(DAN)]
	return c and c.state
end

for _, case in ipairs({
	{ "OG FP, Orgrimmar", "Orgrimmar, OG" },
	{ "OG FP", "Orgrimmar, OG" },
	{ "OG FP", "OG, Orgrimmar" },
	{ "OG FP, Orgrimmar" },
	{ "OG FP" },
	{ "Orgrimmar" },
	{},
}) do
	local name = tostring(case[1]) .. " / " .. tostring(case[2])
	test("own names 2925: a ride booked through Wuber is taken: " .. name, function()
		local w, bea = drive(case[1], case[2])
		local dan = T.rider(w, DAN, { spot = "Undercity" })
		T.settle(w)
		dan.W.RequestRide(key(BEA))
		w:advance(5)
		eq(rowState(bea), "joined", "in the group")
		ok(dan.W.ride and dan.W.ride.state ~= "declined", "not refused")
		T.clean(w)
	end)
end

for _, say in ipairs({ "summ to orgrimmar pls", "summ to og pls", "summ to og fp pls", "summ to org pls" }) do
	test("own names 2925: a whisper with any of the names is taken: " .. say, function()
		local w, bea = drive("OG FP", "Orgrimmar, OG")
		w:addBot(DAN, { spot = "Undercity", class = "ROGUE" })
		w:botWhisper(DAN, bea, say)
		w:advance(5)
		eq(rowState(bea), "joined", "invited, and in the group")
		T.clean(w)
	end)
end

test("own names 2925: another place is still another place", function()
	local w, bea = drive("OG FP", "Orgrimmar, OG")
	w:addBot(DAN, { spot = "Orgrimmar", class = "ROGUE" })
	w:botWhisper(DAN, bea, "summ to undercity pls")
	w:advance(5)
	ok(rowState(bea) ~= "invited" and rowState(bea) ~= "joined", "not invited")
	local asked = bea.W.Drive.AskedPlaces("summon to undercity")
	eq(asked[1].name, "Undercity")
	T.clean(w)
end)

test("own names 2925: away from the place in 'Also called', a request for it is not taken for where the driver stands now", function()
	local w, bea = drive("My spot", "Undercity")
	eq(bea.W.Drive.AskedPlaces("summon to undercity")[1].name, "Undercity", "the real place, not the typed name")
	eq(bea.W.Drive.AskedPlaces("summon to my spot")[1].name, "Undercity")
	eq(bea.W.Drive.AskedFor("summon to undercity"), "elsewhere", "she stands in Orgrimmar")
	T.clean(w)
end)

-- Ana (captain) and Bea, a crew Warlock; Bea starts as opts.bea says
local ANA = "Ana Smith"
local function pair(opts)
	local w = H.NewWorld({})
	w.helperEvents = false
	local function saved(me, other)
		return { Hailstone = { chars = { [key(me)] = { crew = { { name = other, role = "lock", app = true } }, captain = me == ANA and "" or ANA,
			wizard = true, summoners = me == ANA and opts.chosen or nil } }, drive = me == ANA and opts.saved and { opts = { takeTurns = true } } or nil } }
	end
	local ana = w:addClient(ANA, { spot = "Undercity", class = "WARLOCK", shards = 5, saved = saved(ANA, BEA) })
	local bea = w:addClient(BEA, { spot = "Undercity", class = "WARLOCK", shards = 12, level = opts.level, knowsRitual = opts.knows, saved = saved(BEA, ANA) })
	w:group({ ANA, BEA })
	w:advance(3)
	ana.W.Drive.SetOpen(true)
	if opts.turns ~= false then ana.W.Drive.SetOpt("takeTurns", true) end
	w:advance(3)
	return w, ana, bea
end
local function learns(w, bea)
	w:player(BEA).level, w:player(BEA).knowsRitual = 20, true
	bea:fire("SPELLS_CHANGED")
	w:advance(6)
	bea.W.Drive.Hello()
	w:advance(3)
end
local function order(c) return table.concat(c.W.Drive.CastOrder(), ",") end

test("own names 2925: a crew Warlock who learns to summon joins the list in use, and Take turns reaches them", function()
	local w, ana, bea = pair({ chosen = { ANA }, level = 19, knows = false })
	eq(order(ana), key(ANA), "too low: a clicker")
	learns(w, bea)
	eq(#ana.W.Char().summoners, 2)
	eq(order(ana), key(BEA) .. "," .. key(ANA), "most Soul Shards first")
	eq(order(bea), order(ana), "the same on both windows")
	ana.W.Drive.RemoveSummoner(BEA)
	learns(w, bea)
	eq(#ana.W.Char().summoners, 1, "taken off by hand: stays off")
	T.clean(w)
end)

test("own names 2925: with no list in use none is made, and a Warlock left unticked stays off it", function()
	local w, ana, bea = pair({ level = 19, knows = false })
	learns(w, bea)
	eq(#ana.W.Char().summoners, 0, "no list")
	eq(order(ana), key(BEA) .. "," .. key(ANA))
	T.clean(w)
	w, ana, bea = pair({ chosen = { ANA }, level = 60, knows = true, turns = false })
	learns(w, bea)
	eq(#ana.W.Char().summoners, 1, "the driver's choice")
	T.clean(w)
end)

test("own names 2925: Take turns with only the captain on the list brings in the crew's other Warlock, at the click and after a login", function()
	local w, ana, bea = pair({ chosen = { ANA }, level = 60, knows = true })
	eq(order(ana), key(BEA) .. "," .. key(ANA), "at the click")
	eq(order(bea), order(ana), "the same on both windows")
	ana.W.Drive.RemoveSummoner(BEA)
	bea.W.Drive.Hello()
	w:advance(3)
	eq(order(ana), key(ANA), "taken off by hand: stays off")
	T.clean(w)
	w, ana, bea = pair({ chosen = { ANA }, level = 60, knows = true, saved = true, turns = false })
	eq(order(ana), key(BEA) .. "," .. key(ANA), "switched on before this login")
	eq(order(bea), order(ana))
	T.clean(w)
end)

-- a client on server `id` whose game names no realm; saved: its saved settings
local function on(id, saved)
	local w = T.newWorld({ seed = 1, realm = "" })
	local add = w.addClient
	function w.addClient(self, name, o)
		o.prepare = function(env)
			local real = env.UnitGUID
			env.UnitGUID = function(u) if u == "player" then return "Player-" .. id .. "-0A1B2C3D" end return real(u) end
		end
		return add(self, name, o)
	end
	local c = T.rider(w, T.TESTCHAR, { faction = "Alliance", realm = "", class = "WARRIOR", saved = saved })
	T.settle(w)
	return w, c
end

test("own names 2925: the EU's RP-PvP servers are built in; servers whose players do not agree are not", function()
	for _, id in ipairs({ 6943, 6951 }) do
		local w, c = on(id)
		eq(c.W.RulesetSure(), "EU-RPPvP", "server " .. id)
		T.clean(w)
	end
	local w, c = on(6936)
	for _, id in ipairs({ 6936, 6944, 6952 }) do eq(c.W.SERVER_TYPES[id], nil, "server " .. id) end
	eq(c.W.RulesetKnown(), nil)
	T.clean(w)
end)

test("own names 2925: the type 2.9.24 saved for a server in doubt is forgotten; the player's own pick stays", function()
	local function saved(chosen)
		return { Hailstone = { serverRuleset = { [6936] = "US-RPPvP" }, serverRulesetChosen = chosen and { [6936] = true } or {},
			chars = { [key(T.TESTCHAR)] = { ruleset = "US-RPPvP", rulesetServer = 6936, rulesetChosen = chosen } } } }
	end
	local w, c = on(6936, saved(nil))
	eq(c.W.RulesetKnown(), nil, "not remembered")
	eq(c.W.RulesetSure(), nil, "so nobody is left out by it")
	ok(c.W.SetRuleset("US-RP"), "picked")
	eq(c.W.RulesetSure(), "US-RP")
	T.clean(w)
	w, c = on(6936, saved(true))
	eq(c.W.RulesetSure(), "US-RPPvP", "their own pick")
	T.clean(w)
end)

test("own names 2925: a zone no list knows by its name here is served as it is, with other words under 'Also called'", function()
	local spot = { mapID = 1413, x = 0.300, y = 0.600, zone = "Brachland", sub = "" }
	for _, o in ipairs({ { "Brachland", "barrens, the barrens" }, { "Orgrimmar", "org, og, orgrimmar", "Orgrimmar" } }) do
		local w = T.newWorld()
		w:setLocale("deDE")
		local bea = w:addClient(BEA, { spot = o[3] or spot, class = "WARLOCK", locale = "deDE", saved = { Hailstone = { chars = { [key(BEA)] = {
			crew = { { name = "Mia Stone", role = "helper", app = true }, { name = "Pia Rose", role = "helper", app = true } }, captain = "", wizard = true, dest = o[1], destWords = o[2] } } } } })
		for _, n in ipairs({ "Mia Stone", "Pia Rose" }) do
			w:addClient(n, { spot = o[3] or spot, class = "PRIEST", locale = "deDE", saved = { Hailstone = { chars = { [key(n)] = { crew = { { name = BEA, role = "lock", app = true } },
				captain = BEA, wizard = true } } } } })
		end
		w:group({ BEA, "Mia Stone", "Pia Rose" })
		T.settle(w)
		ok(bea.W.Drive.SetOpen(true), "open")
		w:advance(3)
		if o[3] then
			for _, n in ipairs({ BEA, "Mia Stone", "Pia Rose" }) do w:move(n, spot) end
			w:advance(30)
		end
		local dan = T.rider(w, DAN, { spot = "Undercity" })
		T.settle(w)
		dan.W.RequestRide(key(BEA))
		w:advance(5)
		eq(rowState(bea), "joined", "booked at " .. o[1])
		T.clean(w)
	end
end)

test("own names 2925: Take turns waits for nobody whose window is not in this crew", function()
	local w = H.NewWorld({})
	w.helperEvents = false
	local ana = w:addClient(ANA, { spot = "Undercity", class = "WARLOCK", shards = 5, saved = { Hailstone = { chars = { [key(ANA)] = { captain = "", wizard = true,
		crew = { { name = BEA, role = "lock", app = true } }, summoners = { ANA } } }, drive = { opts = { takeTurns = true } } } } })
	local bea = w:addClient(BEA, { spot = "Undercity", class = "WARLOCK", shards = 12, saved = { Hailstone = { chars = { [key(BEA)] = { wizard = true } } } } })
	w:addBot("Bob Reed", { spot = "Undercity", class = "MAGE" })
	w:group({ "Bob Reed", ANA, BEA })
	w:advance(5)
	bea.W.Drive.Hello()
	w:advance(15)
	ana.W.Drive.SetOpt("takeTurns", false)
	ana.W.Drive.SetOpt("takeTurns", true)
	ok(ana.W.Drive.NotLinked(key(BEA)), "her window is in no crew of Ana's")
	eq(#ana.W.Char().summoners, 1, "not on the list")
	eq(order(ana), key(ANA))
	T.clean(w)
end)

test("own names 2925: a Warlock taken off the list stays off it when they leave the group and come back", function()
	local w, ana, bea = pair({ chosen = { ANA } })
	eq(#ana.W.Char().summoners, 2, "added by Take turns")
	ana.W.Drive.RemoveSummoner(BEA)
	w:leave(BEA)
	w:advance(5)
	w:join(w:player(ANA), w:player(BEA))
	w:advance(30)
	bea.W.Drive.Hello()
	w:advance(3)
	eq(#ana.W.Char().summoners, 1, "stays off")
	T.clean(w)
end)

test("own names 2925: a list picked by hand, or cleared, stays as it is when another crew Warlock comes", function()
	local CEE = "Cee Hall"
	for _, pick in ipairs({ {}, { BEA }, { ANA, BEA } }) do
		local w = H.NewWorld({})
		w.helperEvents = false
		local function client(me, shards)
			local crew = {}
			for _, n in ipairs({ ANA, BEA, CEE }) do if n ~= me then crew[#crew + 1] = { name = n, role = "lock", app = true } end end
			return w:addClient(me, { spot = "Undercity", class = "WARLOCK", shards = shards, saved = { Hailstone = { chars = { [key(me)] = { crew = crew,
				captain = me == ANA and "" or ANA, wizard = true, summoners = me == ANA and { ANA } or nil } }, drive = me == ANA and { opts = { takeTurns = true } } or nil } } })
		end
		local ana = client(ANA, 5)
		client(BEA, 12)
		w:group({ ANA, BEA })
		w:advance(5)
		eq(#ana.W.Char().summoners, 2, "Bea was added")
		ana.W.Drive.SetSummoners(pick)
		w:advance(1)
		client(CEE, 9)
		w:join(w:player(ANA), w:player(CEE))
		w:advance(20)
		ok(ana.W.Drive.peers[key(CEE)] ~= nil, "Cee is heard")
		eq(#ana.W.Char().summoners, #pick, "as picked")
		T.clean(w)
	end
end)
