-- Fairness: thumbs and trip counts are shown, and move nobody. Clickers are asked by lot.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local V = dofile(T.dir .. "/lib/ghosts.lua")
local SPOT = "Ratchet"
local DRIVERS = {
	{ name = "Bob Stone", price = 5000 }, { name = "Anita Lift", price = 5000 }, { name = "Zed Ozone", price = 5000 },
	{ name = "Cal Brown", price = 5000 }, { name = "Mia Frost", price = 9000 }, { name = "Ugo Nash", price = 5000, state = "busy", queue = 2 },
}

local function world(trips)
	local w = T.newWorld({ seed = 3 })
	local r = T.rider(w, "Rita Rode")
	T.settle(w)
	for i, d in ipairs(DRIVERS) do V.say(w, r, d.name, { price = d.price, state = d.state, queue = d.queue, f = { [10] = "H", [22] = trips and tostring(trips(i)) or nil } }) end
	w:advance(12)
	return w, r
end
local function picture(r)
	local W, out = r.W, {}
	local function names(list) local o = {} for i, d in ipairs(list) do o[i] = d.name end return table.concat(o, ",") end
	out[#out + 1] = names(W.DriversSorted())
	for _, order in ipairs({ "price", "ready", "best", "offer" }) do out[#out + 1] = order .. " " .. names(W.DriverList.Sorted(order)) end
	out[#out + 1] = "open for " .. names(W.DriverList.OpenFor(SPOT))
	for _, d in ipairs(DRIVERS) do
		local row = W.drivers[W.Key(d.name)]
		out[#out + 1] = d.name .. " " .. W.Prominence(row) .. " " .. tostring(W.GlowState and W.GlowState(row.key)) .. " " .. W.OrderPrice(row)
	end
	return table.concat(out, "\n")
end
-- the thumbs driver i has
local function votes(r, share)
	local b = {}
	for i, d in ipairs(DRIVERS) do
		local v = {}
		for n = 1, 20 do v["voter " .. n] = n <= share(i) and 1 or -1 end
		b[r.W.Key(d.name)] = { at = 1, v = v }
	end
	r.W.db.votes = b
end

test("fairness: thumbs change no order, glow or pick", function()
	local w, r = world()
	local want = picture(r)
	for what, share in pairs({ ["the last is loved"] = function(i) return i == #DRIVERS and 20 or 0 end, ["the first is loved"] = function(i) return i == 1 and 20 or 0 end,
		["rising"] = function(i) return i * 3 end, ["nobody liked"] = function() return 0 end }) do
		votes(r, share)
		eq((r.W.Votes.Of(r.W.Key("Bob Stone"))), share(1) * 5, "the thumbs are there")
		eq(picture(r), want, what)
	end
	T.clean(w)
end)

test("fairness: trip counts change no order, glow or pick", function()
	local w0, r0 = world()
	local want = picture(r0)
	T.clean(w0)
	for what, trips in pairs({ ["the last has most"] = function(i) return i * 100 end, ["the first has most"] = function(i) return 5000 - i * 700 end }) do
		local w, r = world(trips)
		eq(r.W.drivers[r.W.Key("Bob Stone")].trips, trips(1))
		eq(picture(r), want, what)
		T.clean(w)
	end
end)

test("fairness: thumbs change no Mage's place in the portal list", function()
	local w, r = world()
	local P = r.W.Ports
	local function names() local o = {} for i, m in ipairs(P.List()) do o[i] = m.name end table.sort(o) return table.concat(o, ",") end
	local before = names()
	votes(r, function(i) return i * 3 end)
	eq(names(), before)
	-- and the engine asks for the thumbs nowhere else
	for _, f in ipairs({ "Net/Beacons.lua", "Net/DriverList.lua", "Net/Ports.lua", "Net/Jobs.lua", "Drive/Queue.lua", "Drive/Team.lua" }) do
		local h = io.open(T.dir .. "/../Hailstone/" .. f, "rb")
		if h then
			local s = h:read("*a") h:close()
			ok(not s:find("W%.Votes") and not s:find("db%.votes"), f .. " reads the thumbs")
		end
	end
	T.clean(w)
end)

test("fairness: of six equal clickers each is asked in a fair share of the calls", function()
	local got, runs = {}, 24
	local names = { "Ana Smith", "Bob Stone", "Cal Brown", "Dee Green", "Eli White", "Flo Black" }
	for seed = 1, runs do
		local w = T.newWorld({ seed = seed })
		local d = T.rider(w, "Dora Lock", { class = "WARLOCK", spot = SPOT })
		d.crewRule = true
		local cs = {}
		for i, n in ipairs(names) do cs[i] = T.rider(w, n, { class = "WARRIOR", spot = SPOT }) end
		T.settle(w)
		d.W.Drive.SetRoam(true) ok(d.W.Drive.SetOpen(true))
		for _, c in ipairs(cs) do c.W.Jobs.SetOn(true) end
		d.W.Jobs.Near()
		w:advance(20)
		ok(d.W.Jobs.Call())
		w:advance(8)
		for i, c in ipairs(cs) do if c.W.Jobs.Offer() then got[names[i]] = (got[names[i]] or 0) + 1 end end
		T.clean(w)
	end
	-- five of the six are asked at once: 20 of 24 on average
	for _, n in ipairs(names) do ok((got[n] or 0) >= 14 and (got[n] or 0) < runs, n .. ": " .. tostring(got[n])) end
end)
