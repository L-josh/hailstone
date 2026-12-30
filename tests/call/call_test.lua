-- "Call a Warlock" (Net/Call.lua, W.Call): who hears a call, what a stranger's message can do, and that nobody is put
-- first for a name.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local newWorld, rider, settle, clean = T.newWorld, T.rider, T.settle, T.clean

local function away(w, name)
	rider(w, name, { class = "PRIEST", spot = "Orgrimmar" })
	return name
end
-- Ana and Bea stand in Ratchet, Cal is in Orgrimmar: one to summon
local function group(w)
	local a = rider(w, "Ana Smith", { class = "WARRIOR", spot = "Ratchet", money = 200000 })
	rider(w, "Bea Jones", { class = "MAGE", spot = "Ratchet" })
	away(w, "Cal Far")
	settle(w)
	w:group({ "Ana Smith", "Bea Jones", "Cal Far" })
	a.W.UI.Toggle(true)
	w:advance(20)
	return a
end
local function lock(w, name, opts)
	opts = opts or {}
	local c = rider(w, name, { class = opts.class or "WARLOCK", spot = opts.spot or "Ratchet", faction = opts.faction })
	c.player.level = opts.level or 60
	c.calls = {}
	c.W.Listen("CALL_HEARD", function(x) c.calls[#c.calls + 1] = x end)
	c.W.UI.Toggle(true)
	return c
end

test("call: a call names the missing one, the place and the pay, and only a Warlock of the same zone hears it", function()
	local w = newWorld()
	local near, far = lock(w, "Nyx Hollow"), lock(w, "Far Away", { spot = "Orgrimmar" })
	local low, priest = lock(w, "Low Level", { level = 12 }), lock(w, "Not Lock", { class = "PRIEST" })
	local a = group(w)
	eq(a.W.Call.Count(), 1, "missing")
	ok(a.W.Call.Start(), "called")
	w:advance(5)
	eq(#near.calls, 1, "the Warlock in the zone")
	eq(near.calls[1].n, 1) eq(near.calls[1].place, "Ratchet") eq(near.calls[1].price, 10000)
	eq(#far.calls, 0, "one in another zone") eq(#low.calls, 0, "below level 20") eq(#priest.calls, 0, "no Warlock")
	-- it goes out again, and is one card still
	w:advance(100)
	eq(#near.calls, 1, "one card for one call")
	clean(w)
end)

test("call: a yes brings her to the top; the others stay in the order they were found, whatever their names", function()
	for _, names in ipairs({ { "Zoe Last", "Ana Lock", "Anita Lift" }, { "Anita Lift", "Zoe Last", "Ana Lock" } }) do
		local w = newWorld()
		local locks = {}
		for i, n in ipairs(names) do locks[i] = lock(w, n) end
		local a = group(w)
		ok(a.W.Call.Start())
		w:advance(5)
		for _, l in ipairs(locks) do
			eq(#l.calls, 1)
			l.W.Call.Answer(l.calls[1], true)
			w:advance(2)
		end
		local list = a.W.Call.List()
		eq(#list, #names)
		for i, n in ipairs(names) do eq(list[i].name, n, "place " .. i) end
		clean(w)
	end
end)

test("call: nobody is whispered twice in half an hour, also after a new call", function()
	local w = newWorld()
	local l = lock(w, "Nyx Hollow")
	local a = group(w)
	ok(a.W.Call.Start())
	w:advance(5)
	l.W.Call.Answer(l.calls[1], true)
	w:advance(3)
	local r = a.W.Call.List()[1]
	ok(a.W.Call.WhisperMacro(r), "the first time")
	a.W.Call.Whispered(r)
	eq(a.W.Call.WhisperMacro(r), nil, "not again")
	a.W.Call.Stop()
	w:advance(5)
	ok(a.W.Call.Start())
	eq(a.W.Call.WhisperMacro(r), nil, "nor for the next call")
	clean(w)
end)

test("call: broken or foreign messages change nothing", function()
	local w = newWorld()
	local l = lock(w, "Nyx Hollow")
	local a = group(w)
	w:advance(5)
	local map = l.W.MyPosition()
	for _, f in ipairs({
		"c1~C~bad~H~1~10000~Ratchet~" .. map, "c1~C~abc123~A~1~10000~Ratchet~" .. map, "c1~C~abc123~H~0~10000~Ratchet~" .. map,
		"c1~C~abc123~H~99~10000~Ratchet~" .. map, "c1~C~abc123~H~1~-5~Ratchet~" .. map, "c1~C~abc123~H~1~10000~~" .. map,
		"c1~C~abc123~H~x~y~z~w", "c1~C", "c1", "c9~C~abc123~H~1~10000~Ratchet~" .. map, "c1~Y~abc123", "c1~X~abc123",
	}) do
		w:inject("Mal Lory", "HC~1~" .. f, "CHANNEL", l)
		w:inject("Mal Lory", "HC~1~" .. f, "WHISPER", a)
		w:advance(1)
	end
	eq(#l.calls, 0, "no card")
	ok(a.W.Call.Start())
	w:advance(3)
	w:inject("Mal Lory", "HC~1~c1~Y~zzzzzz", "WHISPER", a)
	w:advance(1)
	eq(#a.W.Call.List(), 0, "a yes to another call")
	-- hidden players stay out
	a.W.HideDriver("nyx hollow", true)
	l.W.Call.Answer(l.calls[1], true)
	w:advance(3)
	eq(#a.W.Call.List(), 0, "hidden by the player")
	clean(w)
end)

test("call: it stops when the group is gone and after ten minutes no more messages go out", function()
	local w = newWorld()
	local a = group(w)
	ok(a.W.Call.Start())
	w:advance(620)
	local n = #w:messages("HC", "Ana Smith")
	ok(n >= 10 and n <= 15, "calls sent: " .. n)
	w:advance(200)
	eq(#w:messages("HC", "Ana Smith"), n, "silent after ten minutes")
	w:leave("Ana Smith")
	w:advance(5)
	eq(a.W.Call.State(), nil, "no group, no call")
	clean(w)
end)
