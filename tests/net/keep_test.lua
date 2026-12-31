-- The list of Warlocks is ready before the window opens (Net.Keep): heard with the window shut, kept through a /reload, and the
-- window says so while they are still coming in.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local KAE, NYX = "Kaelin Reed", "Nyx Hollow"

local function world(seed)
	local w = T.newWorld({ seed = seed or 1 })
	w.channelCycle, w.channelSlots, w.channelLimit = true, true, 20
	return w
end
-- n Warlocks on Wuber's channel alone, as those with Wuber are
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
local function sent(w, from, name)
	local n = 0
	for i = from + 1, #w.addonLog do local e = w.addonLog[i] if e.from == name and e.prefix == "WUBER" and e.chatType == "CHANNEL" then n = n + 1 end end
	return n
end

test("keep: the window was never open: everybody is listed after ten minutes, and nothing was said for it", function()
	local w = world()
	local ds = theirs(w, 5)
	local mark = #w.addonLog
	local r = rider(w)
	w:advance(600)
	eq(count(r, ds), 5, "listed with the window shut")
	eq(sent(w, mark, KAE), 0, "said on Wuber's channel")
	r:slash("/hail")
	eq(r.W.Looking(), false, "nothing to wait for")
	w:advance(1200)
	eq(count(r, ds), 5, "and still are")
	T.clean(w)
end)

-- every question of this player's own, on any way (names passed on to others are none)
local function out(w, from, name)
	local n = 0
	for i = from + 1, #w.addonLog do local e = w.addonLog[i] if e.from == name and e.prefix == "WUBER" and tostring(e.text or e.msg or e.message):find("^Q~") then n = n + 1 end end
	return n
end

test("keep: who used the window this week asks once after the login: everybody is there in a quarter of a minute, window shut", function()
	local w = world()
	local ds = theirs(w, 12)
	local mark = #w.addonLog
	local r = rider(w)
	r.W.db.hailAt = r.env.time() - 3 * 86400
	w:advance(15)
	eq(count(r, ds), 12, "listed with the window shut")
	ok(sent(w, mark, KAE) <= 2, "one question, a second try at most")
	ok(out(w, mark, KAE) <= 8, "and few whispers, not one to each: " .. out(w, mark, KAE))
	ok(out(w, mark, KAE) >= 1, "(they are counted)")
	local then_ = out(w, mark, KAE)
	w:advance(900)
	eq(out(w, mark, KAE), then_, "never again")
	eq(count(r, ds), 12, "and still all of them")
	r:slash("/hail")
	eq(r.W.Looking(), false, "nothing to wait for")
	T.clean(w)
end)

test("keep: who has not used the window for weeks asks nothing", function()
	local w = world()
	theirs(w, 5)
	local mark = #w.addonLog
	local r = rider(w)
	r.W.db.hailAt = r.env.time() - 20 * 86400
	w:advance(120)
	eq(sent(w, mark, KAE), 0, "said on Wuber's channel")
	T.clean(w)
end)

test("keep: a list kept through a /reload is not asked for again", function()
	local w = world()
	local ds = theirs(w, 6)
	local r = rider(w)
	r.W.db.hailAt = r.env.time()
	w:advance(60)
	eq(count(r, ds), 6)
	local mark = #w.addonLog
	r = w:reload(r)
	w:advance(60)
	eq(sent(w, mark, KAE), 0, "said on Wuber's channel")
	eq(count(r, ds), 6, "all still there")
	T.clean(w)
end)

test("keep: opened right after the login: the window looks for Warlocks half a minute, once", function()
	local w = world()
	local ds = theirs(w, 5)
	local r = rider(w)
	w:advance(5)
	r:slash("/hail")
	eq(r.W.Looking(), true, "not in the channel yet")
	local at
	for s = 1, 90 do
		w:advance(1)
		if not r.W.Looking() then at = s break end
	end
	ok(at and at >= 28 and at <= 60, "over after " .. tostring(at) .. " s")
	eq(count(r, ds), 5, "all are listed by then")
	r:slash("/hail")
	w:advance(5)
	r:slash("/hail")
	eq(r.W.Looking(), false, "opened again: no second look")
	T.clean(w)
end)

test("keep: nobody is there: the look ends too, with and without the channel", function()
	for _, dead in ipairs({ false, true }) do
		local w = world()
		w.wuberNamesDead = dead
		local r = rider(w)
		w:advance(5)
		r:slash("/hail")
		local at
		for s = 1, 120 do
			w:advance(1)
			if not r.W.Looking() then at = s break end
		end
		ok(at and at <= 90, "over after " .. tostring(at) .. " s")
		T.clean(w)
	end
end)

test("keep: a /reload keeps the list, each as old as it was, and a Warlock who has gone still leaves it in time", function()
	local w = world()
	local ds = theirs(w, 4)
	local r = rider(w)
	w:advance(600)
	eq(count(r, ds), 4, "setup: listed")
	local was = {}
	for k, d in pairs(r.W.drivers) do was[k] = { d.heard, d.price, d.dest, d.state } end
	local mark = #w.addonLog
	r = w:reload(r)
	w:advance(1)
	eq(count(r, ds), 4, "listed a second later")
	for k, x in pairs(was) do
		local d = r.W.drivers[k]
		ok(math.abs(d.heard - x[1]) <= 1.5, "as old as it was: " .. d.heard .. " " .. x[1])
		eq(d.price, x[2]) eq(d.dest, x[3]) eq(d.state, x[4])
	end
	r:slash("/hail")
	eq(r.W.Looking(), false, "nothing to wait for")
	r:slash("/hail")
	eq(r.W.db.kept, nil, "used up")
	eq(sent(w, mark, KAE), 0, "nothing said")
	for _, c in ipairs(ds) do w:splitChannel(c, "gone") end
	local send = w.sendAddon
	w.sendAddon = function(self, c, prefix, text, chatType, target, ...)
		if chatType == "WHISPER" then return 0 end
		return send(self, c, prefix, text, chatType, target, ...)
	end
	w:advance(720)
	eq(count(r, ds), 0, "gone after eleven minutes")
	T.clean(w)
end)

test("keep: an old list, another character's or a broken one is not taken", function()
	local w = world()
	local ds = theirs(w, 2)
	local r = rider(w)
	w:advance(600)
	local K = r.W.Mod("Net.Keep")
	local function try(change)
		K.save()
		change(r.W.db.kept)
		for k in pairs(r.W.drivers) do r.W.drivers[k] = nil end
		K.restore()
		return count(r, ds)
	end
	eq(try(function() end), 2, "setup: taken")
	eq(try(function(s) s.at = s.at - 700 end), 0, "too old") K.restore()
	w:advance(600)
	eq(try(function(s) s.me = "somebody else" end), 0, "another character's")
	w:advance(600)
	eq(try(function(s) s.list = "x" end), 0, "broken")
	w:advance(600)
	eq(try(function(s) s.list[1] = 5 s.list[2].f = nil end), 0, "broken rows")
	w:advance(600)
	eq(try(function(s) for _, e in ipairs(s.list) do e.at = e.at - 5000 end end), 0, "old rows")
	T.clean(w)
end)

test("keep: a Warlock who closes while the window is shut is not listed when it opens", function()
	local w = world()
	local ds = theirs(w, 3)
	local r = rider(w)
	w:advance(600)
	T.goOffline(ds[1])
	w:advance(10)
	r:slash("/hail")
	eq(count(r, ds), 2, "the other two")
	eq(r.W.drivers[r.W.Key("Wuba Er")], nil, "gone")
	T.clean(w)
end)
