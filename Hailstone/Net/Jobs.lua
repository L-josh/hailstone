-- Module: Net.Jobs
-- Purpose: clickers who are paid. A Warlock without a crew offers pay; players signed up as clickers in the same zone
--   are asked, join, click, and are paid by hand in a trade. Here is only the record of who is owed what.
-- API, all amounts in copper; keys as everywhere (W.Key):
--   The clicker
--     W.Jobs.On(), SetOn(bool)          signed up; ends at logout, or on joining a group that is not the job.
--                                       SetOn(true) returns false, why when it can't: "group", "driving", "crew" (I am in one,
--                                       or have my own), "asking" (I have a ride)
--     W.Jobs.MinPay(), SetMinPay(v)     the least I click for, per summon (50s until set)
--     W.Jobs.Auto(), SetAuto(bool)      take an offer by itself (off until set)
--     W.Jobs.Offer()                    { key, name, place, mapID, pay, untilAt } or nil; untilAt is W.Now() time
--     W.Jobs.Take(), Pass()             the answer to Offer(). Take: true, or false when it is gone
--     W.Jobs.My()                       { key, name, place, pay, clicks, owed, paid, joined } or nil. Stays after the job
--                                       ended (ended = true) while something is owed; joined is false until I am in the group
--     W.Jobs.Quit()                     leaves the job (and its group), or clears one that ended
--     W.Jobs.Now()                      "far" (away from the Warlock), "off" (the Warlock is offline), "portal" (it waits for my click) or nil; also for a friend's crew
--     W.Jobs.OwedMe()                   list of { key, name, place, clicks, owed, asked }: jobs that ended unpaid
--     W.Jobs.AskMacro(key), Asked(key)  "/w name ... you owe me", once in ten minutes, from a click; and that it was sent
--     W.Jobs.GotPaid(key)               by hand: this Warlock has paid me
--   The Warlock
--     W.Jobs.Pay(), SetPay(v)           what I offer each, per summon (1g until set, may be 0)
--     W.Jobs.Near()                     how many signed-up clickers are in my zone
--     W.Jobs.CanCall()                  true, or false, why: "off" (not open), "crew" (complete, or not mine), "lead" (I can't invite)
--     W.Jobs.Call()                     from a click; the same answers as CanCall
--     W.Jobs.Calling()                  { need (when I called), left, asked, yes = { names }, untilAt } or nil
--     W.Jobs.StopCall()
--     W.Jobs.Owed()                     list of { key, name, clicks, owed }, the most owed first; kept until paid
--     W.Jobs.Settle(key)                by hand: this clicker has been paid
--     W.Jobs.Owes(key)                  copper I owe this clicker: what they whisper is about that, not about a summon
-- Events: fires JOBS (what, key, copper, name): "job" (taken), "joined", "paid" (key and copper: gold for me), "group" (another group ended the
--   sign-up), "far" (my clicker key walked off), "ask" (key wants the gold I owe) and others
-- Wire: kind "HJ", unknown to Wuber (which drops it). zone: the map id of the zone. By channel:
--     j1~S~<H|A>~zone~<least pay>~<realm claim>    I click (also by whisper, answering a Q)
--     j1~E~<H|A>                                   no longer
--     j1~Q~<H|A>~zone~<pay>~<realm claim>          a Warlock looks for clickers
--   By whisper: O~id~zone~pay~<seconds>~place (the job), Y~id, N~id (N~id~b: can't now, nobody pressed No), G~id (you have it, the invite comes), F~id (filled)
--   A Wuber Warlock sees a signed-up clicker, and a Wuber clicker a call, by Net.Clickers' own messages.
-- Limits: at most 5 are asked at a time, in random order; nobody who said no twice in one call, nobody twice in a minute unless Hire is
--   pressed again. A Warlock who was turned down can't ask again for 10 minutes. Gold moves only by hand.

local _, W = ...
local Mod = W.Module("Net.Jobs", { "Net.Clickers" })
local J = {}
W.Jobs = J

local PROTO = "j1"
local PAY, MIN_PAY, MAX_PAY = 10000, 5000, 1000000
local EVERY, TTL, MOVE_GAP = 300, 660, 60        -- a sign-up goes out again every 5 minutes and lasts 11
local LOOK_EVERY, LOOK_WANTED, ANSWER_GAP = 60, 30, 110
local AT_ONCE, OFFER, JOIN, CALL = 5, 30, 45, 110 -- asked at a time; seconds an offer, a join and a call last
local AGAIN, SOON, MUTE = 60, 10, 600
local SETTLED = 900                               -- a paid record is kept this long: gold may still be handed back
local GONE = 15                                   -- out of the group this long: the job is over (a relog, a loading screen)
local KEEP = 7 * 86400                            -- a debt is forgotten after a week
local MAX_ROWS = 100

local function now() return W.Now() end
local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
end
local function dr(name, ...)
	local DR = W.Drive
	return try(type(DR) == "table" and DR[name] or nil, ...)
end
local function fire(what, key, copper, name) W.Fire("JOBS", what, key, copper, name) end
local function idOk(v) return type(v) == "string" and v:match("^%w%w%w%w%w%w$") ~= nil end
local function copper(v)
	v = W.Int(v)
	return v and v >= 0 and v <= MAX_PAY and v or nil
end
local function clean(v, low) return math.max(low, math.min(MAX_PAY, math.floor(tonumber(v) or low))) end

local function store()
	local c = W.Char()
	if type(c.jobs) ~= "table" then c.jobs = {} end
	local s = c.jobs
	if type(s.crew) ~= "table" then s.crew = {} end -- (Warlock) [key] = { name, place, pay, clicks, earned, paid, at, on }
	if type(s.mine) ~= "table" then s.mine = {} end -- (clicker) the same, by the Warlock's key
	return s
end
local function owes(r) return math.max(0, (tonumber(r.earned) or 0) - (tonumber(r.paid) or 0)) end
local function record(r)
	if r and owes(r) > 0 then return r end -- (what an earlier job still owes stays)
	return { id = W.NewRideId(), clicks = 0, earned = 0, paid = 0 }
end
-- One line in Trips a job: what was paid; once it is over also what was not.
local function note(list, r)
	local mine = list == store().mine
	local short = (r.over or not mine and not r.on) and owes(r) > 0 and r.earned or nil
	W.Call.Log(r.id or "job" .. (r.at or 0), r.place, r.name, (mine and 1 or -1) * (r.paid or 0), short, "click")
end
local function over(list, r)
	r.doneAt = time()
	note(list, r)
end

-- the zone's map: a cave or a city district counts as the zone around it
local function zoneOf(id)
	id = W.Num(id)
	for _ = 1, 4 do
		local info = id and W.Plain(try(type(C_Map) == "table" and C_Map.GetMapInfo or nil, id))
		if type(info) ~= "table" then return id end
		local kind, up = W.Num(info.mapType), W.Num(info.parentMapID)
		if not kind or kind <= 3 or not up or up == 0 then return id end
		id = up
	end
	return id
end
local function myZone() return zoneOf((W.MyPosition())) end

local function unwanted(key) return W.IsHidden(key) or (W.HiddenByMe and W.HiddenByMe(key)) or dr("BlockEntry", key) ~= nil end
local function elsewhere(tag) -- plays on another realm type: no whisper would get there
	local B = W.Mod("Net.Beacons")
	return B.claimType and select(2, B.claimType(tag)) and true or false
end
local function claim() return W.RealmClaimTag and W.RealmClaimTag() or "" end
local function send(to, sub, ...) return W.SendTo(to, "HJ", PROTO, sub, ...) end

---------------------------------------------------------------------------
-- The clicker
---------------------------------------------------------------------------

local on, saidAt, saidZone, sayBye = false, nil, nil, nil
local offer                 -- { key, name, addr, id, place, mapID, pay, untilAt }
local muted, offered = {}, {} -- [Warlock's key] = until / when
local told = {}             -- [Warlock's key] = when they were answered

function J.On() return on end
function J.MinPay() return clean(store().minPay or MIN_PAY, 0) end
function J.SetMinPay(v)
	store().minPay = clean(v, 0)
	saidAt = nil
	fire("settings")
end
function J.Auto() return store().auto == true end
function J.SetAuto(v)
	store().auto = v and true or nil
	fire("settings")
end

-- the job I am on (one that is not over)
local function current()
	for key, r in pairs(store().mine) do if not r.over then return key, r end end
end

local function driving() return dr("IsOpen") == true and dr("IsCaptain") == true end -- (a helper's window is open while the crew's is)
local function whyNot()
	if driving() then return "driving" end
	if W.RideActive() then return "asking" end
	local ch = dr("char")
	if not current() then
		if type(ch) == "table" and (ch.captain ~= "" or #ch.crew > 0) then return "crew" end
		if W.InGroup() then return "group" end
	end
end

function J.SetOn(v)
	v = v and true or false
	if v == on then return true end
	if v then
		local why = whyNot()
		if why then return false, why end
	end
	on, saidAt = v, nil
	store().on = v or nil
	if v then
		sayBye = nil
		try(W.Clickers.Available, true)
		Mod.tick()
	else
		if offer then J.Pass() end
		sayBye = now()
		try(W.Clickers.Available, false)
		Mod.tick()
	end
	fire("on")
	return true
end

function J.Offer() return offer end

local function dropOffer(what)
	if not offer then return end
	offer = nil
	fire(what)
end

local function startJob(o)
	local mine = store().mine
	local r = record(mine[o.key])
	r.name, r.place, r.pay, r.at, r.over, r.joined, r.doneAt = o.name, o.place, o.pay, time(), nil, nil, nil
	mine[o.key] = r
	local ch = dr("char")
	Mod.wait = { key = o.key, id = o.id, addr = o.addr, untilT = math.max(o.untilAt, now() + 20), wizard = type(ch) == "table" and ch.wizard or nil }
end

function J.Take()
	local o = offer
	if not o then return false end
	if now() > o.untilAt or whyNot() then
		dropOffer("gone")
		return false
	end
	offer = nil
	startJob(o)
	send(o.addr, "Y", o.id)
	fire("job")
	return true
end

function J.Pass()
	local o = offer
	if not o then return end
	muted[o.key] = now() + MUTE
	send(o.addr, "N", o.id)
	dropOffer("pass")
end

local function view(key, r)
	return { key = key, name = r.name, place = r.place, pay = r.pay, clicks = r.clicks, owed = owes(r), paid = r.paid,
		joined = r.joined and true or false, ended = r.over and true or nil }
end

function J.My()
	local key, r = current()
	if key then return view(key, r) end
	for k, m in pairs(store().mine) do
		if owes(m) > 0 and (not r or m.at > r.at or m.at == r.at and k < key) then key, r = k, m end
	end
	return key and view(key, r) or nil
end

-- the job is over: out of the crew, and out of the list unless something is owed
local function endJob(what)
	local key, r = current()
	if not key then return end
	r.over, Mod.wait, Mod.outAt = true, nil, nil
	local ch = dr("char")
	if type(ch) == "table" and ch.captain ~= "" and W.Key(ch.captain) == key then
		dr("LeaveCrew")
		ch.wizard = r.wizard
	end
	over(store().mine, r)
	fire(what)
end

function J.Quit()
	local key = current()
	if key then
		local together = W.InGroupWith(key)
		endJob("end")
		if together then W.LeaveGroup() end
		return
	end
	local m = J.My()
	if m then
		store().mine[m.key] = nil
		fire("end")
	end
end

function J.Owes(key)
	local r = store().crew[key or ""]
	return r and owes(r) or 0
end
function J.Deal(key) return store().crew[key] ~= nil end -- (gold from them is no fare)
W.On("CHAT_MSG_WHISPER", function(text, sender)
	text, sender = W.Str(text), W.Str(sender)
	local key = text and sender and W.Key(sender)
	if not key or J.Owes(key) == 0 then return end
	text = text:lower()
	if text:find("owe", 1, true) or text:find("pay", 1, true) or text:find("paid", 1, true) or text:find("gold", 1, true) or text:find("money", 1, true) then fire("ask", key) end
end)

function J.OwedMe()
	local out = {}
	for key, r in pairs(store().mine) do
		if r.over and owes(r) > 0 then out[#out + 1] = { key = key, name = r.name, place = r.place, clicks = r.clicks, owed = owes(r), asked = J.Asked(key) } end
	end
	table.sort(out, function(a, b)
		if a.owed ~= b.owed then return a.owed > b.owed end
		return a.key < b.key
	end)
	return out
end
function J.Asked(key)
	local r = store().mine[key]
	local at = r and tonumber(r.askedAt)
	return at ~= nil and at <= time() and time() - at < MUTE
end
function J.AskMacro(key)
	local r = store().mine[key]
	local to = r and not J.Asked(key) and W.MacroName(r.name)
	return to and W.WhisperMacro(to, ("You owe me %s for %d %s at %s."):format(W.Money(owes(r)), r.clicks, r.clicks == 1 and "click" or "clicks", r.place)) or nil
end
function J.AskSent(key)
	local r = store().mine[key]
	if r then r.askedAt = time() end
	fire("asked")
end
function J.GotPaid(key)
	local r = store().mine[key]
	local sum = r and owes(r) or 0
	if sum == 0 then return end
	r.paid = (r.paid or 0) + sum
	note(store().mine, r)
	fire("paid")
end

function J.Now()
	local key, r = current()
	if key and not r.joined then return nil end
	if not key and dr("Role") == "helper" then key = dr("CaptainKey") end
	local unit = key and W.Drive.units and W.Drive.units[key]
	if not unit then return nil end
	if W.Plain(try(UnitIsConnected, unit)) == false then return "off" end
	if not W.Beside(unit) then return "far" end
	local name, caster = dr("RitualBusy")
	local c = name and caster and caster ~= W.myKey and dr("Find", name)
	if c and not (c.helps and c.helps[W.myKey]) and not W.Call.Casting() then return "portal" end
end

-- Drive.Team asks when a Warlock's crew offer comes: the one whose job I took is answered yes by itself.
function Mod.expects(key)
	local mine = current()
	return mine ~= nil and mine == key
end

W.On("PARTY_INVITE_REQUEST", function(inviter)
	local w = Mod.wait
	if w and now() <= w.untilT and W.Key(W.Str(inviter) or "") == w.key and not W.InGroup() then W.AcceptInvite() end
end)

local function heardOffer(f, key, name, addr)
	local id, zone, pay, secs, place = f[3], W.Int(f[4]), copper(f[5]), W.Int(f[6]), W.CleanDest(f[7] or "")
	if not idOk(id) or not zone or not pay or not secs or secs < 5 or place == "" then return end
	local t = now()
	if not on or offer or current() or whyNot() or pay < J.MinPay() or zone ~= myZone() or unwanted(key)
		or (muted[key] or 0) > t or (offered[key] and t - offered[key] < SOON) then
		if (muted[key] or 0) > t then return send(addr, "N", id) end
		return send(addr, "N", id, "b")
	end
	offered[key] = t
	offer = { key = key, name = name, addr = addr, id = id, place = place, mapID = zone, pay = pay, untilAt = t + math.min(secs, OFFER) }
	if J.Auto() then
		J.Take()
	else
		fire("offer")
	end
end

local function sayOn(to)
	if to then return send(to, "S", W.Faction(), myZone() or 0, J.MinPay(), claim()) end
	return W.SendChannel("HJ", PROTO, "S", W.Faction(), myZone() or 0, J.MinPay(), claim())
end

local function clickerTick(t)
	if sayBye then
		if t - sayBye > 30 or W.SendChannel("HJ", PROTO, "E", W.Faction()) then sayBye = nil end
	end
	if offer and t > offer.untilAt then dropOffer("gone") end
	local key, r = current()
	if key then
		local here = W.InGroupWith(key)
		if here then
			Mod.outAt = nil
			if not r.joined then
				r.joined, r.wizard = true, Mod.wait and Mod.wait.wizard or nil
				Mod.wait = nil
				fire("joined")
			end
		elseif r.joined then
			Mod.outAt = Mod.outAt or t
			if t - Mod.outAt > (W.InGroup() and 5 or GONE) then endJob("end") end
		elseif not Mod.wait or t > Mod.wait.untilT + 5 or W.InGroup() then
			endJob("gone")
		end
	end
	if not on then return end
	if not current() and (W.InGroup() or driving()) then -- (a group that is not the job)
		local grouped = not driving()
		J.SetOn(false)
		if grouped then fire("group") end
		return
	end
	if current() then return end
	local zone = myZone()
	if zone and zone ~= 0 and (not saidAt or t - saidAt >= EVERY or zone ~= saidZone and t - saidAt >= MOVE_GAP) and sayOn() then
		saidAt, saidZone = t, zone
	end
	if W.Clickers.IsAvailable and not W.Clickers.IsAvailable() then try(W.Clickers.Available, true) end
end

---------------------------------------------------------------------------
-- The Warlock
---------------------------------------------------------------------------

local rows, rowCount = {}, 0  -- signed-up clickers: [key] = { name, addr, zone, min, at }
local asked = {}              -- [key] = when they were last asked
local nope = {}               -- [key] = when they said no
local call                    -- { need, left (still to find), asked, untilAt, yes (names), out = { [key] = {...} }, took = { [key] = {...} }, tried }
local lookedAt, wantedAt = nil, -1e9

function J.Pay() return clean(store().pay or PAY, 0) end
function J.SetPay(v)
	store().pay = clean(v, 0)
	fire("settings")
end

local function dropRow(key)
	if rows[key] then rows[key], rowCount = nil, rowCount - 1 end
end
local function fits(key, r, zone, t)
	return t - r.at <= TTL and r.zone == zone and r.min <= J.Pay() and not unwanted(key) and not W.InGroupWith(key)
end

function J.Near(still) -- (still: of those heard, nobody is asked on the channel)
	local n, t, zone = 0, now(), myZone()
	if not still then wantedAt = t end
	if not zone then return 0 end
	for key, r in pairs(rows) do if fits(key, r, zone, t) then n = n + 1 end end
	return n
end

local function hired(key) return W.Drive.units and W.Drive.units[key] and dr("CrewEntry", key) and true or false end

function J.CanCall()
	if dr("IsOpen") ~= true or dr("Mode") ~= "sell" then return false, "off" end
	if dr("IsCaptain") ~= true or dr("CrewShort") ~= true then return false, "crew" end
	if W.InGroup() and dr("IsLeader") ~= true then return false, "lead" end
	return true
end

function J.Calling() return call end

local function finish(what)
	local c = call
	if not c then return end
	call = nil
	for _, o in pairs(c.out) do send(o.addr, "F", o.id) end
	try(W.Clickers.Ask, false)
	fire(what)
end
function J.StopCall() finish("stop") end

local function askMore(t)
	local zone, list, out = myZone(), {}, 0
	for key, o in pairs(call.out) do
		if t > o.untilT then call.out[key], call.tried[key] = nil, nil else out = out + 1 end -- (missed it: asked again after a pause)
	end
	if not zone then return end
	for key, r in pairs(rows) do
		if not call.tried[key] and fits(key, r, zone, t) and not (asked[key] and t - asked[key] < AGAIN) then list[#list + 1] = key end
	end
	table.sort(list) -- (then drawn by lot: the order of a table is nobody's right)
	local place = (W.DestHere())
	while out < AT_ONCE and #list > 0 do
		local key = table.remove(list, math.random(1, #list))
		local r, id = rows[key], W.NewRideId()
		if send(r.addr, "O", id, zone, J.Pay(), OFFER, place) then
			call.out[key] = { id = id, addr = r.addr, name = r.name, pay = J.Pay(), place = place, untilT = t + OFFER + 5 }
			call.asked, out = call.asked + 1, out + 1
			asked[key] = t
		end
		call.tried[key] = true
	end
end

-- how many are still missing, with those on their way counted
local function count()
	local coming = 0
	call.yes = {}
	for key, y in pairs(call.took) do
		call.yes[#call.yes + 1] = y.name
		if not hired(key) then coming = coming + 1 end
	end
	table.sort(call.yes)
	call.left = math.max(0, (W.Drive.CREW_NEED or 3) - (dr("CrewHere") or 1) - coming)
	return coming
end

local function look(t)
	if lookedAt and t - lookedAt < LOOK_EVERY then return end
	local zone = myZone()
	if zone and W.SendChannel("HJ", PROTO, "Q", W.Faction(), zone, J.Pay(), claim()) then lookedAt = t end
end

function J.Call()
	local ok, why = J.CanCall()
	if not ok then return false, why end
	local t = now()
	if call then
		if call.early then call.early, call.untilAt = nil, t + CALL end -- (a rider waits now)
		return true
	end
	for key in pairs(asked) do if not nope[key] or t - nope[key] > MUTE then asked[key], nope[key] = nil, nil end end
	call = { asked = 0, untilAt = t + CALL, out = {}, took = {}, tried = {}, yes = {}, zone = myZone() }
	count()
	call.need = call.left
	try(W.Clickers.Ask, true)
	look(t)
	askMore(t)
	fire("call")
	return true
end

-- Start with Hire on: whoever stands here is taken at once, not only when a rider comes. They have five seconds to be heard.
local wasOpen, startAt
local function startTick(t)
	local open = dr("IsOpen") == true
	if open and wasOpen == false and dr("Roam") == true and J.CanCall() then
		startAt, lookedAt = t, nil
		look(t)
	end
	wasOpen = open
	if not open then startAt = nil end
	if not startAt or t - startAt < 5 then return end
	startAt = nil
	if call or J.Near(true) == 0 or not J.Call() then return end
	call.early = not dr("RoamWaiting") or nil
end

local function heardYes(id, key, name, addr)
	local o = call and call.out[key]
	if not o or o.id ~= id or now() > o.untilT or call.left == 0 then return send(addr, "F", id) end
	call.out[key] = nil
	local crew = store().crew
	local r = record(crew[key])
	r.name, r.place, r.pay, r.at, r.on, r.seen, r.doneAt = name, o.place, o.pay, time(), true, nil, nil
	crew[key] = r
	call.took[key] = { name = name, addr = addr, at = now(), tries = 1 }
	send(addr, "G", id)
	W.Invite(addr)
	dr("OfferCrew", name, nil, true)
	count()
	if call.left == 0 then
		for k, other in pairs(call.out) do
			send(other.addr, "F", other.id)
			call.out[k] = nil
		end
	end
	fire("yes")
end

local function callTick(t)
	-- I moved to another zone: the offers out there name the old place. They end, and whoever is here is asked.
	local zone = myZone()
	if zone and zone ~= 0 then
		if call.zone and call.zone ~= zone then
			for key, o in pairs(call.out) do
				send(o.addr, "F", o.id)
				asked[key] = nil
			end
			call.out, call.tried, lookedAt = {}, {}, nil
		end
		call.zone = zone
	end
	for key, y in pairs(call.took) do
		if W.InGroupWith(key) then y.here = true
		else
			if y.here or t - y.at > JOIN then
				call.took[key] = nil
				Mod.dismiss(key)
			elseif y.tries == 1 and t - y.at > 12 then
				y.tries = 2
				W.Invite(y.addr)
			end
		end
	end
	local was = call.left
	local coming = count()
	if dr("IsOpen") ~= true then return finish("stop") end
	if call.left == 0 and coming == 0 then return finish("done") end
	if t > call.untilAt and coming == 0 and next(call.out) == nil then return finish(call.early and "stop" or "late") end
	if call.left > 0 and t <= call.untilAt then
		look(t)
		askMore(t)
	end
	if was ~= call.left then fire("call") end
end

-- not my clicker any more; the record stays while something is owed
function Mod.dismiss(key)
	local r = store().crew[key]
	if not r or not r.on then return end
	r.on = nil
	if dr("CrewEntry", key) then dr("RemoveCrew", r.name) end
	over(store().crew, r)
	fire("left")
end

-- a clicker who walks off is told of once, until they are back
local farAt = {}
local function farTick(key, t)
	local unit = W.Drive.units and W.Drive.units[key]
	if not unit or W.Plain(try(UnitIsConnected, unit)) == false or W.Beside(unit) then
		farAt[key] = nil
		return
	end
	farAt[key] = farAt[key] or t
	if farAt[key] ~= 0 and t - farAt[key] > 3 then
		farAt[key] = 0
		fire("far", key, nil, store().crew[key].name)
	end
end

local gone, crewAsked = {}, {}
local function crewTick(t)
	local s = store()
	for _, list in ipairs({ s.crew, s.mine }) do
		for key, r in pairs(list) do
			local done = r.over or list == s.crew and not r.on
			if done and owes(r) == 0 and time() - (r.doneAt or 0) > SETTLED then list[key] = nil end
		end
	end
	for key, r in pairs(store().crew) do
		if r.on and not (call and call.took[key] and not r.seen) then
			if W.InGroupWith(key) then
				r.seen, gone[key] = true, nil
				farTick(key, t)
				if not dr("CrewEntry", key) and dr("IsCaptain") == true and t - (crewAsked[key] or -1e9) > 30 then
					crewAsked[key] = t
					dr("OfferCrew", r.name, nil, true)
				end
			else
				gone[key] = gone[key] or t
				if t - gone[key] > GONE then
					gone[key] = nil
					Mod.dismiss(key)
				end
			end
		end
	end
end

function J.Owed()
	local out = {}
	for key, r in pairs(store().crew) do
		if owes(r) > 0 then out[#out + 1] = { key = key, name = r.name, clicks = r.clicks, owed = owes(r) } end
	end
	table.sort(out, function(a, b)
		if a.owed ~= b.owed then return a.owed > b.owed end
		return a.key < b.key
	end)
	return out
end

-- sum below 0: gold handed back, never more than was paid
local function paid(list, key, sum)
	local r = list[key]
	if not r or sum < 0 and (r.paid or 0) == 0 then return false end
	r.paid = math.max(0, (r.paid or 0) + sum)
	r.doneAt = time()
	note(list, r)
	return r
end

function J.Settle(key)
	local r = store().crew[key]
	if r and paid(store().crew, key, owes(r)) then fire("paid") end
end

---------------------------------------------------------------------------
-- Clicks and gold
---------------------------------------------------------------------------

-- "h": a helper held this rider's portal (once a summon)
W.Listen("DRIVE_RITUAL", function(_, phase, data)
	if phase ~= "h" or type(data) ~= "table" then return end
	local s, r = store(), nil
	if data.helper == W.myKey then
		local key, mine = current()
		if key and mine.joined then r = mine end
	elseif data.helper then
		r = s.crew[data.helper]
		if r and not r.on then r = nil end
	end
	if not r then return end
	r.clicks, r.earned = r.clicks + 1, r.earned + r.pay
	fire("click")
end)

-- Net.Call reads every finished trade
W.Listen("TRADE_GOLD", function(key, name, gave, got)
	local s, net = store(), gave - got
	if net == 0 then return end
	local crew, mine = s.crew[key], s.mine[key]
	local list = net > 0 and (crew and owes(crew) > 0 and s.crew or mine and s.mine or s.crew) or net < 0 and (mine and owes(mine) > 0 and s.mine or crew and s.crew or s.mine)
	local r = paid(list, key, list == s.crew and net or -net)
	if not r then return end
	if net < 0 and list == s.mine then fire("paid", key, -net, name or r.name) else fire("paid") end
end)

---------------------------------------------------------------------------
-- Messages and the clock
---------------------------------------------------------------------------

function Mod.heard(addr, name, key, f, chan)
	if f[1] ~= PROTO or not key or key == W.myKey then return end
	local sub = f[2]
	if sub == "S" then
		local zone, min = W.Int(f[4]), copper(f[5])
		if f[3] ~= W.Faction() or not zone or zone < 1 or not min or elsewhere(f[6]) then return end
		if not rows[key] then
			if rowCount >= MAX_ROWS then
				local old
				for k, r in pairs(rows) do if not old or r.at < rows[old].at then old = k end end
				dropRow(old)
			end
			rowCount = rowCount + 1
		end
		rows[key] = { name = name, addr = addr, zone = zone, min = min, at = now() }
		fire("near")
	elseif sub == "E" then
		dropRow(key)
		fire("near")
	elseif sub == "Q" then
		local pay, t = copper(f[5]), now()
		if chan == "WHISPER" or not on or current() or f[3] ~= W.Faction() or not pay or pay < J.MinPay() or W.Int(f[4]) ~= myZone()
			or elsewhere(f[6]) or unwanted(key) or (told[key] and t - told[key] < ANSWER_GAP) then return end
		told[key] = t
		W.After(math.random() * 3, function() if on and not current() then sayOn(addr) end end)
	elseif chan ~= "WHISPER" then
		return
	elseif sub == "O" then
		heardOffer(f, key, name, addr)
	elseif sub == "Y" then
		if idOk(f[3]) then heardYes(f[3], key, name, addr) end
	elseif sub == "N" then
		local o = call and call.out[key]
		if o and o.id == f[3] then
			call.out[key] = nil
			if f[4] ~= "b" then nope[key] = now() end
		end
	elseif sub == "F" then
		if offer and offer.key == key and offer.id == f[3] then
			dropOffer("filled")
		elseif Mod.wait and Mod.wait.key == key and Mod.wait.id == f[3] then
			endJob("filled")
		end
	elseif sub == "M" then
		W.Mod("Drive.Roam").moved(key, f[3], f[4])
	elseif sub == "W" then
		W.Mod("Drive.Roam").asked(key, f[3])
	elseif sub == "D" or sub == "A" then
		local fn = W.Drive[sub == "D" and "HeardNo" or "HeardAgain"]
		if fn then fn(key, f[3], f[4]) end
	elseif sub == "P" then
		if W.Drive.HeardPaid then W.Drive.HeardPaid(key, f[3], copper(f[4]), f[5]) end
	elseif sub == "H" then
		W.Mod("Net.Rides").heldBack(key, f[3], f[4] == "x")
	elseif sub == "G" and Mod.wait and Mod.wait.key == key and Mod.wait.id == f[3] then
		Mod.wait.untilT = now() + JOIN
	end
end
W.NetKind("HJ", { channel = true, whisperToo = true }, function(...) return Mod.heard(...) end)

function Mod.tick()
	local t = now()
	clickerTick(t)
	startTick(t)
	if call then callTick(t) end
	crewTick(t)
	if not call and t - wantedAt < LOOK_WANTED and J.CanCall() then look(t) end
end

W.On("GROUP_ROSTER_UPDATE", function() if W.loggedIn then W.Safe("jobs", Mod.tick) end end)
W.On("PLAYER_ENTERING_WORLD", function(_, reload)
	if W.Plain(reload) == true then Mod.reloaded = true end
end)
W.OnLogin(function()
	local s = store()
	for _, list in ipairs({ s.crew, s.mine }) do
		for key, r in pairs(list) do
			if type(r) ~= "table" or type(r.at) ~= "number" or time() - r.at > KEEP then list[key] = nil end
		end
	end
	local was = s.on
	s.on = nil
	W.After(2, function() if was and Mod.reloaded then J.SetOn(true) end end)
	W.Every(1, function() W.Safe("jobs", Mod.tick) end)
end)
