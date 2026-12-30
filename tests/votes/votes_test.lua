-- Thumbs for a driver (Net/Votes.lua, W.Votes): one vote a trip and a voter, kept by everybody who heard it, and the
-- number shown is the middle of what several players counted.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local newWorld, rider, settle, clean = T.newWorld, T.rider, T.settle, T.clean
local LOCK = "Dora Lock"

local function hv(w, sub, from)
	local out = {}
	for _, e in ipairs(w:messages("HV", from)) do if e.text:match("~v1~(%u)") == sub then out[#out + 1] = e end end
	return out
end
-- an open driver, and n riders with their windows open
local function scene(n)
	local w = newWorld()
	local d = rider(w, LOCK, { class = "WARLOCK", spot = "Ratchet" })
	local cs = {}
	for i = 1, n do cs[i] = rider(w, ({ "Ana Smith", "Bob Stone", "Cal Brown", "Eli White", "Flo Black", "Gus Moor" })[i], { class = "WARRIOR" }) end
	settle(w)
	T.goOnline(d, { price = 6000 })
	for _, c in ipairs(cs) do c.W.UI.Toggle(true) end
	w:advance(65)
	return w, d, cs, d.W.myKey
end
local n = 0
local function rode(c, state)
	n = n + 1
	local r = { id = ("vt%04d"):format(n), driver = LOCK, driverKey = c.W.Key(LOCK), addr = LOCK, dest = "Ratchet", paid = 6000, price = 6000, state = state or "done", arrivedAt = 1 }
	c.W.ride = r
	c.W.Fire("RIDE", r)
	return r
end

test("votes: a paid trip that is over is asked about once; the vote is heard by everybody, Wuber's rating goes too", function()
	local w, d, cs, key = scene(3)
	local a, fired = cs[1], 0
	a.W.Listen("VOTES", function() fired = fired + 1 end)
	eq(a.W.Votes.Can(), false) eq(a.W.Votes.Of(key), nil)
	a.W.ride = { id = "vtopen", driver = LOCK, driverKey = key, dest = "Ratchet", state = "paying", paid = 6000 }
	a.W.Fire("RIDE", a.W.ride)
	eq(a.W.Votes.Can(), false, "not while it goes on")
	local r = rode(a)
	eq(a.W.Votes.Can(), true) eq(fired, 1)
	local t = a.W.Votes.Trip()
	eq(t.name, LOCK) eq(t.place, "Ratchet") eq(t.kind, "summon") ok(t == a.W.Votes.Trip(), "the same table each time")
	ok(a.W.Votes.Give(true))
	eq(a.W.Votes.Can(), false) eq(a.W.Votes.Give(true), false, "once")
	a.W.Fire("RIDE", r)
	eq(a.W.Votes.Can(), false, "not again for the same trip")
	w:advance(5)
	eq(#hv(w, "V"), 1)
	for _, c in ipairs(cs) do
		local pct, count = c.W.Votes.Of(key)
		eq(pct, 100, c.player.name) eq(count, 1)
	end
	eq(r.stars, 5, "Wuber's own rating")
	eq(#w:messages("T", "Ana Smith"), 1)
	clean(w)
end)

test("votes: an unpaid trip asks nothing; a paid one that never brought the rider there does", function()
	local w, _, cs, key = scene(1)
	local a = cs[1]
	local r = rode(a) r.paid = nil a.W.Votes.Give(true)
	a.W.ride = { id = "vtnone", driver = LOCK, driverKey = key, dest = "Ratchet", state = "done" }
	a.W.Fire("RIDE", a.W.ride)
	eq(a.W.Votes.Can(), false)
	rode(a, "failed")
	eq(a.W.Votes.Can(), true)
	ok(a.W.Votes.Give(false))
	eq((a.W.Votes.Of(key)), 0)
	clean(w)
end)

test("votes: one vote a voter, the last one counts; a driver can't vote for themselves", function()
	local w, d, cs, key = scene(2)
	rode(cs[1]) cs[1].W.Votes.Give(true) w:advance(3)
	rode(cs[1]) cs[1].W.Votes.Give(false) w:advance(3)
	local pct, count = cs[2].W.Votes.Of(key)
	eq(pct, 0) eq(count, 1)
	local pre = hv(w, "V")[1].text:match("^(.-)v1~")
	w:inject(LOCK, pre .. "v1~V~H~1~" .. LOCK, "CHANNEL", cs[2])
	w:advance(1)
	eq(select(2, cs[2].W.Votes.Of(key)), 1, "their own word is none")
	clean(w)
end)

test("votes: forged, broken and foreign votes and answers nobody asked for change nothing", function()
	local w, d, cs, key = scene(2)
	local b = cs[2]
	rode(cs[1]) cs[1].W.Votes.Give(true) w:advance(3)
	local pre = hv(w, "V")[1].text:match("^(.-)v1~")
	w:addBot("Eve Forge", {})
	for _, m in ipairs({ { "V~A~0~" .. LOCK, "CHANNEL" }, { "V~H~2~" .. LOCK, "CHANNEL" }, { "V~H~0~", "CHANNEL" }, { "V~H~0~Nobody Known", "CHANNEL" },
		{ "V~H~0~" .. LOCK, "WHISPER" }, { "T~" .. key .. ":0:50", "WHISPER" }, { "T", "WHISPER" }, { "A", "WHISPER" }, { "A~" .. ("x"):rep(60), "WHISPER" }, { "Z~1", "WHISPER" } }) do
		w:inject("Eve Forge", pre .. "v1~" .. m[1], m[2], b)
		w:advance(0.5)
	end
	local pct, count = b.W.Votes.Of(key)
	eq(pct, 100) eq(count, 1)
	eq(b.W.Votes.Of("nobody known"), nil)
	-- one voter: 8 an hour
	for i = 1, 12 do
		w:inject("Eve Forge", pre .. "v1~V~H~" .. (i % 2) .. "~" .. LOCK, "CHANNEL", b)
		w:advance(0.2)
	end
	eq(select(2, b.W.Votes.Of(key)), 2, "still one voter")
	clean(w)
end)

test("votes: a newcomer asks three players and shows the middle, so one liar moves little", function()
	local w, d, cs, key = scene(5)
	for i = 1, 4 do rode(cs[i]) cs[i].W.Votes.Give(i ~= 4) w:advance(3) end
	local new = rider(w, "Hal Moor", { class = "PRIEST" })
	settle(w)
	new.W.UI.Toggle(true)
	w:advance(65)
	eq(new.W.Votes.Of(key), nil, "heard nothing yet")
	-- one of those asked says something else
	cs[1].W.db.votes[key].v = { liar = -1, liar2 = -1 }
	for _, c in ipairs(cs) do new.W.Mod("Net.Votes").seen(c.W.myKey, c.player.name) end
	new.W.Votes.Ask({ key }) new.W.Votes.Ask({ key })
	w:advance(5)
	eq(#hv(w, "A", "Hal Moor"), 3, "three are asked, once")
	local pct, count = new.W.Votes.Of(key)
	eq(pct, 75) eq(count, 4)
	new.W.Votes.Ask({ key })
	w:advance(60)
	new.W.Votes.Ask({ key })
	w:advance(5)
	eq(#hv(w, "A", "Hal Moor"), 3, "not again for ten minutes")
	-- a driver is never asked about themselves, nor answers for themselves
	d.W.db.votes = { [key] = { at = 1, v = { a = 1, b = 1 } } }
	for _, e in ipairs(hv(w, "A")) do ok(tostring(e.target) ~= LOCK, "not the driver") end
	clean(w)
end)

test("votes: a portal trip is asked about too, and no rating is sent for it", function()
	local w, _, cs = scene(1)
	local a = cs[1]
	local P = a.W.Ports
	P.Trip = function() return { id = "vtport", key = "mia frost", name = "Mia Frost", place = "Undercity", paid = 5000, state = "done" } end -- stub: a trip that is over
	a.W.Fire("PORTS", "trip")
	local t = a.W.Votes.Trip()
	eq(t.kind, "portal") eq(t.place, "Undercity")
	ok(a.W.Votes.Give(true)) w:advance(3)
	eq(#w:messages("T", "Ana Smith"), 0)
	eq((a.W.Votes.Of("mia frost")), 100)
	clean(w)
end)

test("votes: a vote given while the channel is not there goes out later", function()
	local w, _, cs, key = scene(2)
	rode(cs[1])
	local Own = cs[1].W.Mod("Net.Own")
	local on = Own.Index
	Own.Index = function() return nil end
	ok(cs[1].W.Votes.Give(true)) w:advance(30)
	eq(#hv(w, "V"), 0)
	Own.Index = on
	w:advance(25)
	eq(#hv(w, "V"), 1)
	clean(w)
end)

test("votes: the row has the driver's trips (beacon field 22)", function()
	local w, d, cs, key = scene(1)
	eq(cs[1].W.drivers[key].trips, nil, "none said")
	d.W.Drive.RankCount = function() return 12 end -- stub: twelve summons on record
	d.W.SendBeacon() w:advance(70)
	eq(cs[1].W.drivers[key].trips, 12)
	clean(w)
end)

test("votes: a /reload keeps the trip to vote on; after half an hour it is gone and the screen hears it", function()
	local w, _, cs, key = scene(1)
	rode(cs[1])
	local a = w:reload(cs[1]) or w:clientOf("Ana Smith")
	w:advance(5)
	eq(a.W.Votes.Can(), true) eq(a.W.Votes.Trip().key, key)
	local late = 0
	a.W.Listen("VOTES", function(what) if what == "late" then late = late + 1 end end)
	a.W.Char().voteTrip.at = a.W.Char().voteTrip.at - 1790 -- (half an hour went by)
	w:advance(45)
	eq(late, 1) eq(a.W.Votes.Can(), false) eq(a.W.Votes.Give(true), false)
	clean(w)
end)
