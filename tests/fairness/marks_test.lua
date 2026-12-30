-- Fairness: what a Wuber driver says about the VIG mark (beacon fields 25 and 34, question field 3, messages of kind VG)
-- and about WUBER HOUR (beacon field 33, accept field 5) moves nobody up, brightens nobody and hides nobody.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local V = dofile(T.dir .. "/lib/ghosts.lua")
local SPOT = "Ratchet"

local DRIVERS = {
	{ name = "Bob Stone", price = 5000 }, { name = "Anita Lift", price = 5000 }, { name = "Zed Ozone", price = 5500 },
	{ name = "Cal Brown", price = 6700 }, { name = "Mia Frost", price = 9000 }, { name = "Ugo Nash", price = 5000, state = "busy", queue = 2 },
}

local function picture(r)
	local W, out = r.W, {}
	local function names(list) local o = {} for i, d in ipairs(list) do o[i] = d.name end return table.concat(o, ",") end
	out[#out + 1] = names(W.DriversSorted())
	for _, order in ipairs({ "price", "ready", "best", "offer" }) do out[#out + 1] = order .. " " .. names(W.DriverList.Sorted(order)) end
	out[#out + 1] = "open for " .. names(W.DriverList.OpenFor(SPOT))
	for _, d in ipairs(DRIVERS) do
		local row = W.drivers[W.Key(d.name)]
		local g = W.GlowState and W.GlowState(row.key)
		out[#out + 1] = d.name .. " glow " .. W.Prominence(row) .. " lit " .. tostring(g) .. " price " .. row.price .. " order " .. W.OrderPrice(row)
		-- the row itself: only when it was heard may differ
		local keys = {}
		for k, v in pairs(row) do if type(v) ~= "table" and k ~= "heard" and k ~= "whisperAt" then keys[#keys + 1] = k .. "=" .. tostring(v) end end
		table.sort(keys)
		out[#out + 1] = table.concat(keys, " ")
	end
	return table.concat(out, "\n")
end

-- one rider hears the drivers; extra(i) gives each beacon's further fields. hour, minute: the realm's clock
local function world(hour, minute, extra)
	local w = T.newWorld({ seed = 3 })
	local r = T.rider(w, "Rita Rode")
	r.env.GetGameTime = function() return hour, minute end
	T.settle(w)
	for i, d in ipairs(DRIVERS) do
		local f = { [10] = "H" }
		for k, v in pairs(extra and extra(i) or {}) do f[k] = v end
		V.say(w, r, d.name, { price = d.price, state = d.state, queue = d.queue, f = f })
	end
	w:advance(12)
	return w, r
end

for _, at in ipairs({ { 12, 0 }, { 16, 17 }, { 16, 20 }, { 16, 45 }, { 17, 19 } }) do
	test(("fairness: VIG and WUBER HOUR fields change no order, glow or row at %d:%02d"):format(at[1], at[2]), function()
		local w0, r0 = world(at[1], at[2])
		local want = picture(r0)
		T.clean(w0)
		for what, extra in pairs({
			["everybody but the first claims VIG"] = function(i) return i > 1 and { [25] = "1" } or nil end,
			["the dearest claims VIG with proof"] = function(i) return i == 5 and { [25] = "1", [34] = "1" } or nil end,
			["two are in WUBER HOUR"] = function(i) return (i == 3 or i == 4) and { [33] = "1" } or nil end,
			["one says all of it"] = function(i) return i == 4 and { [25] = "1", [33] = "1", [34] = "1" } or nil end,
		}) do
			local w, r = world(at[1], at[2], extra)
			eq(picture(r), want, what)
			eq(next(r.W.hiddenDrivers), nil, what .. ": nobody kept aside")
			T.clean(w)
		end
	end)
end

test("fairness: a VG message and a question with the VIG flag are read past", function()
	local w, r = world(16, 30)
	local want = picture(r)
	for _, d in ipairs({ "Mia Frost", "Anita Lift" }) do
		w:inject(d, "VG~1~2~12345678~" .. ("ABCDEFGH"):rep(6) .. "~" .. ("IJKLMNOP"):rep(6), "WHISPER", r)
		w:inject(d, "VG~1~2~12345678~" .. ("ABCDEFGH"):rep(6), "CHANNEL")
		w:inject(d, "Q~1~1~~1~~~~2.9.33", "WHISPER", r)
	end
	w:advance(5)
	eq(picture(r), want)
	T.clean(w)
end)

test("fairness: Hailstone never says a VIG mark, a proof or WUBER HOUR of itself", function()
	local w = T.newWorld()
	local d = T.driver(w, "Anita Lift")
	d.env.GetGameTime = function() return 16, 30 end
	d.W.db.wuberHourAuto = true
	local r = T.rider(w, "Rita Rode")
	T.settle(w)
	T.goOnline(d, { price = 5000 })
	r.W.UI.Toggle(true)
	w:advance(90)
	local n = 0
	for _, e in ipairs(w:messages("D", "Anita Lift")) do
		local f = T.fields(e)
		eq(f[2 + 25] or "", "", "D field 25") eq(f[2 + 33] or "", "", "D field 33") eq(f[2 + 34] or "", "", "D field 34")
		n = n + 1
	end
	ok(n > 0, "beacons were sent")
	for _, who in ipairs({ "Anita Lift", "Rita Rode" }) do
		for _, e in ipairs(w:messages("Q", who)) do eq(T.fields(e)[2 + 3] or "", "", "Q field 3") end
		eq(#w:messages("VG", who), 0, "no VG")
	end
	T.clean(w)
end)

test("fairness: a ride a Wuber driver takes at the WUBER HOUR price is ridden and paid at that price", function()
	local w, r = world(16, 30, function(i) return i == 4 and { [33] = "1" } or nil end)
	local W = r.W
	ok(W.RequestRide(W.Key("Cal Brown")), "asked")
	w:advance(1)
	local e = w:messages("R", "Rita Rode")
	local id = T.fields(e[#e])[3]
	w:inject("Cal Brown", W.Encode("A", id, "6700", "5", "", "1"), "WHISPER", r)
	w:advance(2)
	eq(W.ride.state, "accepted")
	eq(W.ride.price, 6700, "the price they agreed on")
	T.clean(w)
end)
