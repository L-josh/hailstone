-- Warlocks this client cannot hear lapse with the window shut; the window shows them at once all the same (Net.Keep, W.Recall).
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
local function shown(r, ds)
	local n = count(r, ds)
	return n + #r.W.Recalled()
end

test("keep: twenty minutes later the window shows everybody at once, and the answers bring them back", function()
	local w = world()
	local r, ds = mostlyUnheard(w)
	w:advance(1200)
	eq(count(r, ds), 3, "nine have lapsed")
	eq(#r.W.Recalled(), 0, "and are nowhere while it is shut")
	r.W.Recall() -- (the window opens)
	eq(shown(r, ds), 12, "at once")
	r:slash("/hail")
	for s = 1, 40 do
		w:advance(1)
		eq(shown(r, ds), 12, "second " .. s)
	end
	eq(count(r, ds), 12, "listed by their own word again")
	eq(#r.W.Recalled(), 0, "nobody is left over")
	T.clean(w)
end)

test("keep: who said goodbye or is long gone is not shown again; who left without a word for half a minute at most", function()
	local w = world()
	local r, ds = mostlyUnheard(w)
	w:advance(1000)
	local quiet, bye = ds[12], ds[11]
	local K = r.W.Mod("Net.Keep")
	K.forget(r.W.Key(bye.player.name)) -- (the goodbye itself: Net.Inbox)
	for _, c in ipairs({ quiet, bye }) do w:logout(c) end
	r.W.Recall()
	eq(shown(r, ds), 11, "all but the one who said goodbye")
	r:slash("/hail")
	w:advance(35)
	eq(shown(r, ds), 10, "the quiet one is gone too")
	r:slash("/hail")
	w:advance(1850)
	r.W.Recall()
	eq(#r.W.Recalled(), 0, "after half an hour nobody is shown on old word")
	T.clean(w)
end)

test("keep: one shown on old word is booked like any other", function()
	local w = world()
	local r, ds = mostlyUnheard(w)
	w:advance(1200)
	r.W.Recall()
	local d = r.W.Recalled()[1]
	ok(d and not r.W.drivers[d.key], "not in the list proper")
	eq(r.W.Relist(d.key), d, "taken in by the click")
	ok(r.W.RequestRide(d.key), "asked")
	w:advance(5)
	ok(r.W.ride and r.W.ride.driverKey == d.key and r.W.ride.state ~= "requested", "and answers: " .. tostring(r.W.ride and r.W.ride.state))
end)
