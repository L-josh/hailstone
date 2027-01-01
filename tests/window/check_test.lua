-- A place that is opened asks everybody listed there: who logged off, or closed unheard, leaves the list (Net.Keep, W.CheckPlace).
local T = ...
local eq, ok = T.eq, T.ok
local U = require("lib.window")(T)
local function test(name, fn) T.test(name, U.world(fn)) end
local KAE = "Kaelin Reed"

local function world(n)
	local w = T.newWorld({ seed = 1 })
	w.channelCycle, w.channelSlots, w.channelLimit = true, true, 20
	local out = {}
	w.noOwn = true
	for i = 1, n do out[i] = U.add(w, "Wub" .. string.char(96 + i) .. " Er", { spot = "Ratchet", class = "WARLOCK", shards = 10 }) end
	w.noOwn = false
	for _, c in ipairs(out) do c:slash("/hail") end
	w:advance(40)
	for _, c in ipairs(out) do T.goOnline(c, { price = 15000 }) c:slash("/hail") end
	w:advance(60)
	local r = U.add(w, KAE, { spot = "Orgrimmar", class = "WARRIOR", money = 200000 })
	w:advance(20)
	r:slash("/hail") w:advance(15)
	return w, r, out
end
local function shown(r, ds)
	local there, n = {}, 0
	for _, o in ipairs(r.W.UI.Offers(nil, { summon = true })) do there[o.key] = true end
	for _, c in ipairs(ds) do if there[r.W.Key(c.player.name)] then n = n + 1 end end
	return n
end
local function part(ds, a, b) local out = {} for i = a, b do out[#out + 1] = ds[i] end return out end
-- what r hears is dropped while fn(kind, sender) says so
local function deaf(r, fn)
	local fire = r.fire
	r.fire = function(self, ev, ...)
		if ev == "CHAT_MSG_ADDON" then
			local _, text, _, from = ...
			if fn(tostring(text), tostring(from)) then return end
		end
		return fire(self, ev, ...)
	end
end
local function ratchet(r) r.W.UIMod("UI.Ride").OpenPlace("Ratchet") end
local function done(w, r, most)
	for s = 1, most do w:advance(1) if not r.W.Checking() then return s end end
	error("still asking after " .. most .. " s")
end

test("check: who logged off leaves the list when their place is opened, the others stay", function()
	local w, r, ds = world(12)
	eq(shown(r, ds), 12, "all are listed")
	w:advance(70)
	for i = 7, 12 do w:logout(ds[i]) end
	w:advance(2)
	eq(shown(r, ds), 12, "nobody was told")
	ratchet(r)
	local s = done(w, r, 30)
	print("      checked in " .. s .. " s")
	eq(shown(r, part(ds, 7, 12)), 0, "the six who left")
	eq(shown(r, part(ds, 1, 6)), 6, "the six who are there")
	T.clean(w)
end)

test("check: who closed and was not heard saying so goes after two questions, and is back with their next offer", function()
	local w, r, ds = world(6)
	local quiet = ds[6]
	local name = quiet.player.name:match("^%S+")
	deaf(r, function(text, from) return from:find(name, 1, true) ~= nil and text:find("^%w*X") ~= nil end)
	w:advance(70)
	quiet.W.Driver.SetOnline(false)
	w:advance(5)
	eq(shown(r, { quiet }), 1, "still listed")
	ratchet(r)
	done(w, r, 40)
	eq(shown(r, { quiet }), 0, "no answer")
	eq(shown(r, part(ds, 1, 5)), 5, "the others stay")
	quiet.W.Driver.SetOnline(true)
	w:advance(20)
	r.W.UIMod("UI.Ride").again:Click()
	w:advance(20)
	w:advance(600)
	eq(shown(r, { quiet }), 1, "listed again once heard")
	T.clean(w)
end)

test("check: one answer that is lost costs nobody their place", function()
	local w, r, ds = world(4)
	w:advance(70)
	local lost = false
	ratchet(r)
	r.W.UIMod("UI.Ride").again:Click()
	ok(r.W.Checking(), "asking")
	deaf(r, function(text, from) if not lost and from:find("^Wub") and text:find("^%w*D") then lost = true return true end end)
	done(w, r, 40)
	ok(lost, "one was lost")
	eq(shown(r, ds), 4, "all are there")
end)

test("check: whoever spoke just now is not asked, and a second look asks nobody again", function()
	local w, r, ds = world(6)
	w:advance(70)
	ratchet(r)
	done(w, r, 30)
	w:advance(5)
	ratchet(r)
	ok(not r.W.Checking(), "nothing to ask")
	T.clean(w)
end)

test("check: a line in chat goes when the game says its writer is offline, never for silence", function()
	local w, r = world(1)
	local P = { "Jo Marsh", "Ana Smith" }
	local who = {}
	for _, n in ipairs(P) do who[n] = w:addBot(n, { spot = "Orgrimmar", class = "WARLOCK" }) end
	local function chat()
		local n = {}
		for _, o in ipairs(r.W.UI.Offers(nil, { chat = true })) do n[#n + 1] = o.name end
		table.sort(n)
		return table.concat(n, ", ")
	end
	for _, n in ipairs(P) do w:chatFrom(n, "WTS summon to Ratchet 1g pst", "CHANNEL", "Trade") end
	w:advance(1)
	eq(chat(), "Ana Smith, Jo Marsh", "both are listed")
	who["Jo Marsh"].online = false
	ratchet(r)
	done(w, r, 40)
	eq(chat(), "Ana Smith", "only who is there")
end)

-- The window stays shut from before they leave: nothing but the background work can clear them.
for _, leave in ipairs({ "logged off", "closed unheard" }) do
	test("check: in the background, who " .. leave .. " is out of the list within eleven minutes, and the next opening does not bring them back", function()
		local w, r, ds = world(10)
		r:slash("/hail")
		w:advance(10)
		local left, there = part(ds, 6, 10), part(ds, 1, 5)
		local names = {}
		for _, c in ipairs(left) do
			names[c.player.name:match("^%S+")] = true
			if leave == "logged off" then w:logout(c) end
		end
		if leave ~= "logged off" then
			deaf(r, function(text, from) return names[from:match("^%S+") or ""] and text:find("^%w*X") ~= nil end)
			for _, c in ipairs(left) do c.W.Driver.SetOnline(false) end
		end
		local function listed(list)
			local n = 0
			for _, c in ipairs(list) do if r.W.drivers[r.W.Key(c.player.name)] then n = n + 1 end end
			return n
		end
		eq(listed(left), 5, "nobody was told")
		local s = 0
		while listed(left) > 0 and s < 720 do w:advance(5) s = s + 5 end
		print("      " .. leave .. ": all cleared after " .. s .. " s, window shut")
		ok(s <= 670, "cleared after " .. s .. " s")
		r:slash("/hail")
		for _ = 1, 40 do
			w:advance(1)
			eq(listed(left), 0, "none is back")
			if leave == "logged off" then eq(shown(r, left), 0, "none is shown") end
		end
		eq(shown(r, left), 0, "none is shown")
		eq(shown(r, there), 5, "who is there is listed")
		T.clean(w)
	end)
end
