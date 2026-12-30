-- The [Hailstone] in front of a whisper: Wuber's Warlocks still read the request, with and without the hidden message.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
if not H.ADDONS.Wuber then return end
local DRIVER, RIDER = "Dora Lock", "Rita Rode"

local function world(driverAddon, trial)
	local w = T.newWorld()
	local d = w:addClient(DRIVER, { addons = { driverAddon }, spot = "Ratchet", class = "WARLOCK", shards = 10 })
	local r = w:addClient(RIDER, { addons = { "Hailstone" }, spot = "Orgrimmar", class = "WARRIOR", money = 200000 })
	d.W.Char().frontDoor = true
	T.settle(w)
	r.W.UI.Toggle(true)
	T.goOnline(d, { price = 15000 })
	for _ = 1, 120 do
		if r.W.drivers[r.W.Key(DRIVER)] then break end
		w:advance(0.5)
	end
	return w, d, r, r.W.Key(DRIVER)
end
local function aboard(w) return w:player(RIDER).group ~= nil and w:player(RIDER).group == w:player(DRIVER).group end

for _, addon in ipairs({ "Wuber", "Hailstone" }) do
	test("whisper tag: a request with the tag and the hidden message is one rider for " .. addon, function()
		local w, d, r, key = world(addon)
		local line = r.W.RequestMacro(key)
		ok(line:find("/w %S+ %[Hailstone%] WTB summon to Ratchet for 1g 50s"), line)
		w:runMacro(r, line)
		ok(r.W.RequestRide(key), "booked")
		w:advance(20)
		ok(aboard(w), "in the group")
		local n = 0
		for _ in pairs(d.W.Drive.customers) do n = n + 1 end
		eq(n, 1, "once in line")
		T.clean(w)
	end)
	test("whisper tag: the whisper alone is enough for " .. addon, function()
		local w, d, r, key = world(addon)
		w:runMacro(r, r.W.RequestMacro(key))
		w:advance(20)
		local c = d.W.Drive.customers[d.W.Key(RIDER)]
		ok(c, "in line")
		-- (Wuber takes the bare line by itself; with a word in front its Warlock says yes by hand)
		eq(c.state, addon == "Wuber" and "lead" or "invited")
		eq(c.price, 15000)
		T.clean(w)
	end)
end
