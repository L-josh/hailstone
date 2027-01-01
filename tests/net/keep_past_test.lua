-- Warlocks this client cannot hear lapse with the window shut; opening it asks them, and only an answer lists them again (Net.Keep).
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local KAE = "Kaelin Reed"

local function world(seed)
	local w = T.newWorld({ seed = seed or 1 })
	w.channelCycle, w.channelSlots, w.channelLimit = true, true, 20
	return w
end
local function theirs(w, n)
	local out = {}
	w.noOwn = true
	for i = 1, n do out[i] = w:addClient("Wub" .. string.char(96 + i) .. " Er", { spot = "Ratchet", class = "WARLOCK", shards = 10 }) end
	w.noOwn = false
	for _, c in ipairs(out) do c:slash("/hail") end
	w:advance(40)
	for _, c in ipairs(out) do T.goOnline(c, { price = 15000 }) c:slash("/hail") end
	w:advance(60)
	return out
end
local function rider(w, o)
	o = o or {}
	o.spot, o.class, o.money = "Orgrimmar", "WARRIOR", 200000
	return w:addClient(KAE, o)
end
local function count(r, list)
	local n = 0
	for _, c in ipairs(list) do if r.W.drivers[r.W.Key(c.player.name)] then n = n + 1 end end
	return n
end

-- Twelve Warlocks, of whom the rider hears three on the channel; the others are known by whisper alone, as on a full realm.
local function mostlyUnheard(w)
	local ds = theirs(w, 12)
	local r = rider(w)
	local fire = r.fire
	r.fire = function(self, ev, ...)
		if ev == "CHAT_MSG_ADDON" and select(3, ...) == "CHANNEL" and (tostring((select(4, ...))):match("^Wub(%l)") or "a") > "c" then return end
		return fire(self, ev, ...)
	end
	r.W.db.hailAt = r.env.time() - 3 * 86400
	w:advance(20)
	r:slash("/hail") w:advance(15)
	eq(count(r, ds), 12, "all are listed")
	r:slash("/hail")
	return r, ds
end

test("keep: who lapsed with the window shut is not listed by opening it, only by their own answer, and that is soon there", function()
	local w = world()
	local r, ds = mostlyUnheard(w)
	w:advance(600)
	for i = 8, 12 do w:logout(ds[i]) end
	w:advance(700)
	eq(count(r, ds), 3, "only whom this client hears")
	r:slash("/hail")
	local s = 0
	while count(r, ds) < 7 and s < 60 do
		w:advance(1) s = s + 1
		for i = 8, 12 do eq(r.W.drivers[r.W.Key(ds[i].player.name)], nil, "who left is never back") end
	end
	eq(count(r, ds), 7, "everybody who is there")
	print("      all there after " .. s .. " s")
	ok(s <= 15, "after " .. s .. " s")
	T.clean(w)
end)
