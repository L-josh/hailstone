-- Paid clickers (Net/Jobs.lua, W.Jobs) and a Warlock without a crew (Drive/Roam.lua): a rider books, the Warlock calls
-- clickers of the same zone, they join, click, and what they are owed is kept until gold passed.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local newWorld, settle, clean = T.newWorld, T.settle, T.clean
local LOCK, RIDER = "Dora Lock", "Rita Rode"
local NAMES = { "Kim Ford", "Lou Grey", "Max Hill", "Ned Iron", "Oda Jute", "Pam Kent", "Quin Lake" }

local function waitFor(w, fn, secs)
	for _ = 1, secs * 2 do
		if fn() then return true end
		w:advance(0.5)
	end
	return fn() and true or false
end
local function hj(w, sub, from)
	local out = {}
	for _, e in ipairs(w:messages("HJ", from)) do if e.text:match("~j1~(%u)") == sub then out[#out + 1] = e end end
	return out
end
local function clicker(w, name, opts)
	opts = opts or {}
	local c = T.rider(w, name, { class = opts.class or "PRIEST", spot = opts.spot or "Ratchet", faction = opts.faction })
	c.heard = {}
	c.W.Listen("JOBS", function(what) c.heard[what] = (c.heard[what] or 0) + 1 end)
	return c
end
local function warlock(w, name)
	local d = T.rider(w, name or LOCK, { class = "WARLOCK", spot = "Ratchet", money = 500000 })
	d.player.shards, d.crewRule = 10, true
	return d
end
local function roam(d)
	d.W.Drive.SetRoam(true)
	ok(d.W.Drive.SetOpen(true), "open without a crew")
end
-- a Warlock on the road and n signed-up clickers beside her
local function scene(n, opts)
	opts = opts or {}
	local w = newWorld({ seed = opts.seed })
	local d, cs = warlock(w), {}
	for i = 1, n do cs[i] = clicker(w, NAMES[i], opts[i]) end
	settle(w)
	roam(d)
	w:advance(6) -- (who signs up after Start is taken when a rider comes)
	for i, c in ipairs(cs) do
		local o = opts[i] or {}
		if o.min then c.W.Jobs.SetMinPay(o.min) end
		if o.auto then c.W.Jobs.SetAuto(true) end
		if o.on ~= false then ok(c.W.Jobs.SetOn(true), NAMES[i] .. " signs up") end
	end
	d.W.Jobs.Near() -- (the Warlock's screen shows the number)
	w:advance(20)
	return w, d, cs
end
local function grouped(w, a, b) local g = w:player(a).group return g ~= nil and g == w:player(b).group end
local function record(list, key) for _, r in ipairs(list) do if r.key == key then return r end end end

test("jobs: signed-up clickers of my zone are counted, those who want more or stand elsewhere are not", function()
	local w, d, cs = scene(4, { [2] = { min = 20000 }, [3] = { spot = "Orgrimmar" }, [4] = { on = false } })
	eq(d.W.Jobs.Pay(), 10000, "1g") eq(cs[1].W.Jobs.MinPay(), 5000, "50s")
	eq(d.W.Jobs.Near(), 1)
	d.W.Jobs.SetPay(20000)
	eq(d.W.Jobs.Near(), 2, "2g is enough for the second")
	ok(cs[1].W.Jobs.SetOn(false))
	w:advance(5)
	eq(d.W.Jobs.Near(), 1, "one signed off")
	clean(w)
end)

test("jobs: a Wuber Warlock sees a signed-up clicker, a Wuber clicker sees the call", function()
	local w, d, cs = scene(1)
	eq(d.W.Clickers.AvailList()[1].name, NAMES[1], "on Wuber's own board")
	local other = clicker(w, "Zed Ozone")
	settle(w)
	other.W.UI.Toggle(true)
	w:advance(5)
	ok(d.W.Jobs.Call())
	w:advance(70)
	ok(record(other.W.Clickers.List(), d.W.myKey), "the ask is on the board")
	clean(w)
end)

-- the Warlock's yes to the request that waits on her list
local function yes(w, d, r)
	local c
	ok(waitFor(w, function() c = d.W.Drive.customers[r.W.myKey] return c ~= nil end, 10), "the request is on the list")
	eq(c.state, "lead", "it waits for a yes") eq(r.W.ride.state, "requesting")
	return d.W.Drive.Invite(c)
end
local function book(w, d)
	local r = T.rider(w, RIDER, { class = "WARRIOR", money = 200000 })
	settle(w)
	r.W.UI.Toggle(true)
	local key = d.W.myKey
	ok(waitFor(w, function() return r.W.drivers[key] ~= nil end, 60), "the rider sees the Warlock")
	return r, key
end

test("jobs: the whole trip: booked, called, joined, clicked, paid by hand; both sides kept count", function()
	local w, d, cs = scene(3, { [2] = { auto = true }, [3] = { auto = true } })
	local r, key = book(w, d)
	eq(r.W.drivers[key].wait, true, "the row says there is no crew") eq(r.W.drivers[key].state, "busy")
	ok(r.W.RequestRide(key), "booked")
	d.W.Jobs.SetPay(12000)
	d.W.Listen("DRIVE_STATE", function(c) if c.state == "invited" then ok(not d.W.Drive.CrewShort(), "nobody is invited before the crew is here") end end)
	yes(w, d, r)
	ok(d.W.Drive.RoamWaiting(), "a rider waits for clickers")
	ok(d.W.Jobs.Calling(), "and they are called with the same click") eq(d.W.Jobs.Calling().need, 2)
	w:advance(4)
	eq(r.W.ride.state, "accepted") eq(r.W.ride.ritual and r.W.ride.ritual.phase, "w", "waiting for clickers")
	ok(waitFor(w, function() return not d.W.Drive.CrewShort() end, 60), "the crew is there")
	ok(waitFor(w, function() return d.W.Jobs.Calling() == nil end, 5), "the call is over")
	local on = {}
	for i, c in ipairs(cs) do if grouped(w, LOCK, NAMES[i]) then on[#on + 1] = c end end
	eq(#on, 2, "two came")
	eq(on[1], cs[2]) eq(on[2], cs[3], "the two who take it by themselves")
	ok(waitFor(w, function() return cs[1].W.Jobs.Offer() == nil end, 6), "the third is told it is filled")
	ok(cs[1].heard.offer and cs[1].heard.filled, "he had been asked")
	local job = on[1].W.Jobs.My()
	eq(job.name, LOCK) eq(job.pay, 12000) eq(job.place, "Ratchet") eq(job.joined, true) eq(job.owed, 0)
	-- the rider now
	ok(waitFor(w, function() return grouped(w, LOCK, RIDER) end, 20), "invited once the crew is here")
	local b = d.env.HailstoneDriveButton
	ok(waitFor(w, function() return H.visible(b) end, 10), "the button is up")
	local up
	for _ = 1, 5 do
		if up then break end
		d:clickOn(b)
		up = waitFor(w, function() local x = w.rituals and w.rituals[LOCK] return x and x.stage == "channel" end, 6)
	end
	ok(up, "the ritual is up")
	w:advance(1)
	for _, c in ipairs(on) do w:clickPortal(c) end
	w:advance(3)
	for _, c in ipairs(on) do
		local my = c.W.Jobs.My()
		eq(my.clicks, 1, "one click") eq(my.owed, 12000) eq(my.paid, 0)
		local o = record(d.W.Jobs.Owed(), c.W.myKey)
		eq(o and o.owed, 12000, "the Warlock's side") eq(o.clicks, 1)
	end
	-- one is paid, the other leaves unpaid
	ok(w:openTrade(d, on[1])) w:advance(1)
	w:tradeMoney(d, 12000) w:advance(1)
	w:tradeAccept(d) w:tradeAccept(on[1]) w:advance(3)
	eq(on[1].W.Jobs.My().owed, 0) eq(on[1].W.Jobs.My().paid, 12000)
	eq(record(d.W.Jobs.Owed(), on[1].W.myKey), nil, "paid")
	local log = on[1].W.db.portalLog
	eq(log[#log][4], 12000) eq(log[#log][5], "click")
	log = d.W.db.portalLog
	eq(log[#log][4], -12000) eq(log[#log][5], "click")
	on[2].W.Jobs.Quit()
	w:advance(20)
	eq(w:player(NAMES[3]).group, nil, "out of the group")
	eq(on[2].W.Drive.char().captain, "", "and out of the crew")
	eq(on[2].W.Jobs.My().owed, 12000, "still owed") eq(on[2].W.Jobs.My().ended, true)
	eq(record(d.W.Jobs.Owed(), on[2].W.myKey).owed, 12000)
	ok(not d.W.Drive.CrewEntry(on[2].W.myKey), "no crew of hers any more")
	ok(on[2].W.Jobs.On(), "still signed up")
	d.W.Jobs.Settle(on[2].W.myKey)
	eq(#d.W.Jobs.Owed(), 0, "settled by hand")
	on[2].W.Jobs.Quit()
	eq(on[2].W.Jobs.My(), nil)
	clean(w)
end)

test("jobs: at most five are asked at a time, then the next ones; a no is not asked again", function()
	local w, d, cs = scene(7)
	ok(d.W.Jobs.Call())
	w:advance(3)
	eq(d.W.Jobs.Calling().asked, 5) eq(#hj(w, "O"), 5)
	eq(d.W.Jobs.Calling().need, 2)
	for _, c in ipairs(cs) do c.W.Jobs.Pass() end
	w:advance(5)
	eq(#hj(w, "O"), 7, "the other two")
	for _, c in ipairs(cs) do c.W.Jobs.Pass() end
	w:advance(200)
	eq(#hj(w, "O"), 7, "nobody twice")
	ok(waitFor(w, function() return d.W.Jobs.Calling() == nil end, 60), "four minutes, then it ends")
	ok(d.W.Jobs.Call(), "called again")
	w:advance(3)
	for _, c in ipairs(cs) do eq(c.W.Jobs.Offer(), nil, "who said no is left alone for a while") end
	clean(w)
end)

test("jobs: who is asked first is drawn by lot, whatever the names", function()
	local seen = {}
	for seed = 1, 6 do
		local w, d = scene(7, { seed = seed })
		ok(d.W.Jobs.Call())
		w:advance(3)
		for _, e in ipairs(hj(w, "O")) do local n = tostring(e.target or e.to) seen[n] = (seen[n] or 0) + 1 end
		clean(w)
	end
	local n, all = 0, 0
	for _, c in pairs(seen) do n = n + 1 if c == 6 then all = all + 1 end end
	eq(n, 7, "each of the seven came up")
	ok(all < 5, "and it is not the same five each time")
end)

test("jobs: only the Warlock whose job was taken gets the clicker into a group by itself", function()
	local w, d, cs = scene(1)
	local x = warlock(w, "Xan Rogue")
	settle(w)
	ok(d.W.Jobs.Call())
	w:advance(2)
	ok(cs[1].W.Jobs.Offer(), "asked")
	x.W.Invite(NAMES[1])
	w:advance(1)
	eq(w:player(NAMES[1]).group, nil, "a stranger's invite waits for the player")
	w:withdrawInvite(x, NAMES[1])
	w:advance(1)
	ok(cs[1].W.Jobs.Take())
	eq(cs[1].W.Jobs.My().joined, false, "on the way")
	w:advance(5)
	ok(grouped(w, LOCK, NAMES[1]), "in the Warlock's group")
	eq(cs[1].W.Jobs.My().joined, true)
	clean(w)
end)

test("jobs: another group ends the sign-up; a driver, a rider and somebody's crew can't sign up", function()
	local w, d, cs = scene(1)
	w:addBot("Bob Stone", { spot = "Ratchet" })
	w:group({ "Bob Stone", NAMES[1] })
	w:advance(3)
	eq(cs[1].W.Jobs.On(), false, "a group that is not the job")
	local yes, why = cs[1].W.Jobs.SetOn(true)
	eq(yes, false) eq(why, "group")
	yes, why = d.W.Jobs.SetOn(true)
	eq(yes, false) eq(why, "driving")
	eq(select(2, cs[1].W.Jobs.CanCall()), "off", "and only an open Warlock calls")
	clean(w)
end)

test("jobs: forged and broken messages change nothing", function()
	local w, d, cs = scene(1)
	local c, J = cs[1], cs[1].W.Jobs
	local zone = hj(w, "S", NAMES[1])[1].text:match("~S~%u~(%d+)")
	w:addBot("Eve Forge", { spot = "Ratchet" })
	local function say(text, chat) w:inject("Eve Forge", text, chat or "WHISPER", c) w:advance(0.5) end
	local head = c.W.PROTO and tostring(c.W.PROTO) or nil
	local sample = hj(w, "S", NAMES[1])[1].text
	local pre = sample:match("^(.-)j1~")
	say(pre .. "j1~O~abc123~" .. zone .. "~10000~30~Ratchet")
	eq(J.Offer().name, "Eve Forge", "(a whole one counts)")
	J.Pass()
	w:advance(130)
	for _, bad in ipairs({ "O~abc12~" .. zone .. "~10000~30~Ratchet", "O~abc124~1~10000~30~Ratchet", "O~abc125~" .. zone .. "~-5~30~Ratchet",
		"O~abc126~" .. zone .. "~99999999999~30~Ratchet", "O~abc127~" .. zone .. "~4999~30~Ratchet", "O", "O~abc128", "G~abc123", "F~abc123", "Y~abc123", "M~abc123~Ratchet", "S~H~x~1", "Z~1" }) do
		say(pre .. "j1~" .. bad)
		eq(J.Offer(), nil, bad)
	end
	eq(J.My(), nil)
	-- a yes nobody was asked for
	w:inject("Eve Forge", pre .. "j1~Y~abc123", "WHISPER", d)
	w:advance(1)
	eq(w:player("Eve Forge").group, nil, "not invited") eq(#d.W.Jobs.Owed(), 0)
	clean(w)
end)

test("roam: the place goes with the Warlock; a rider with Hailstone keeps the ride, is told, and can still wait four minutes", function()
	local w, d = scene(0)
	local r, key = book(w, d)
	eq(r.W.drivers[key].dest, "Ratchet")
	ok(r.W.RequestRide(key))
	yes(w, d, r)
	w:advance(250)
	eq(r.W.ride.state, "accepted", "still waiting after four minutes")
	local moved
	r.W.Listen("RIDE_MOVED", function(x) moved = x end)
	w:move(LOCK, "Gadgetzan")
	ok(waitFor(w, function() return moved ~= nil end, 60), "told")
	eq(moved.movedFrom, "Ratchet") ok(moved.dest ~= "Ratchet", "the new place: " .. moved.dest)
	eq(r.W.ride.state, "accepted", "the ride goes on")
	w:advance(70)
	eq(r.W.drivers[key].dest, moved.dest, "the row too")
	ok(d.W.Drive.RoamWaiting(), "the Warlock still has the rider")
	d.W.Drive.SetRoam(false)
	w:advance(70)
	ok(r.W.drivers[key] == nil or r.W.drivers[key].state == "paused", "without it a Warlock with no crew is not open")
	clean(w)
end)

test("roam: a rider without Hailstone is let go when the Warlock moves on, as by any driver who leaves", function()
	local w, d = scene(0)
	local r, key = book(w, d)
	r.W.WireVersion = function() return "2.9.33" end -- stub: a Wuber rider
	ok(r.W.RequestRide(key))
	yes(w, d, r)
	w:advance(5)
	eq(r.W.ride.state, "accepted")
	w:move(LOCK, "Gadgetzan")
	ok(waitFor(w, function() return r.W.ride.state == "declined" end, 300), "let go: " .. r.W.ride.state) eq(r.W.ride.movedFrom, nil)
	clean(w)
end)

test("jobs: a /reload keeps the sign-up, the job and the count; a logout ends the sign-up", function()
	local w, d, cs = scene(2, { { auto = true }, { auto = true } })
	ok(d.W.Jobs.Call())
	ok(waitFor(w, function() return not d.W.Drive.CrewShort() end, 60), "the crew is there")
	cs[1].W.Fire("DRIVE_RITUAL", RIDER, "h", { helper = cs[1].W.myKey, caster = d.W.myKey })
	d.W.Fire("DRIVE_RITUAL", RIDER, "h", { helper = cs[1].W.myKey, caster = d.W.myKey })
	eq(cs[1].W.Jobs.My().owed, 10000)
	local a = w:reload(cs[1]) or w:clientOf(NAMES[1])
	d = w:reload(d) or w:clientOf(LOCK)
	d.crewRule = true
	w:advance(30)
	ok(a.W.Jobs.On(), "still signed up")
	local my = a.W.Jobs.My()
	eq(my.owed, 10000) eq(my.joined, true)
	eq(#d.W.Jobs.Owed(), 1) ok(not d.W.Drive.CrewShort(), "still her crew")
	a.W.Jobs.Quit()
	w:advance(20)
	ok(a.W.Jobs.On())
	eq(d.W.Drive.CrewEntry(a.W.myKey), nil)
	local saved = w:logout(a)
	w:advance(10)
	a = w:addClient(NAMES[1], { spot = "Ratchet", class = "PRIEST", saved = saved }) or w:clientOf(NAMES[1])
	settle(w)
	eq(a.W.Jobs.On(), false, "a logout ends it")
	clean(w)
end)

test("roam: the Warlock's no, silence and the rider's cancel end the request; with a crew nothing waits for a yes", function()
	local w, d = scene(0)
	local r, key = book(w, d)
	local mine = r.W.myKey
	local function row() return d.W.Drive.customers[mine] end
	ok(r.W.RequestRide(key)) w:advance(12)
	eq(row().state, "lead") eq(row().price, r.W.ride.price, "with the fare")
	d.W.Drive.Remove(row(), "drop") w:advance(3)
	eq(r.W.ride.state, "declined", "no")
	ok(r.W.RequestRide(key)) w:advance(60)
	eq(r.W.ride.state, "requesting", "a minute is not too long")
	w:advance(25)
	eq(r.W.ride.state, "declined", "no answer") eq(row(), nil)
	ok(r.W.RequestRide(key)) w:advance(5)
	eq(row().state, "lead")
	r.W.CancelRide() w:advance(3)
	eq(row(), nil, "cancelled")
	-- the crew is there
	d.crewRule = false
	w:advance(65)
	eq(r.W.drivers[key].wait, nil)
	ok(r.W.RequestRide(key)) w:advance(5)
	eq(row().state, "joined")
	clean(w)
end)
