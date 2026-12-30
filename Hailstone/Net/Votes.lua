-- Module: Net.Votes
-- Purpose: thumbs up or down for a driver after a paid trip, as a percentage.
-- API: W.Votes
--     Can()          true when my last finished, paid trip (a summon, a portal or a food order) has no vote yet
--     Trip()         that trip: { key, name, place, kind = "summon"|"portal"|"food" } or nil
--     Give(up)       my vote for it; true when it counted
--     Of(key)        percent (0-100), count; nil while nobody voted
--     Ask(keys)      the drivers of a place are shown: asks a few other players for their counts (limited, call it freely)
-- Events: fires VOTES (what)
-- Fairness: votes are shown and never sort, filter or choose anything (tests/fairness).

-- Where the numbers come from: every client keeps the votes it hears itself, one a voter for a driver (the last one counts,
--   the voter is the event's sender). A driver's own file holds only what that client heard, and nobody asks a driver about
--   themselves. Of() is the median of my own count and those of up to 3 other players, asked at random.
-- Wire: kind "HV", unknown to Wuber (which drops it):
--     v1~V~<H|A>~<1|0>~<driver>     my vote (channel)
--     v1~A~<driver>~...             what have you heard of these? (whisper, 6 at most)
--     v1~T~<driver>:<up>:<down>~... the answer (whisper)
--   A Wuber driver gets its own rating message too (W.Rate: 5 stars or 1).
-- Limits: a vote counts only for a driver or Mage I know, 8 votes an hour from one voter. One question in 20 s, the same
--   driver again after 10 minutes. One answer a player in 15 s, 12 a minute in all.

local _, W = ...
local Mod = W.Module("Net.Votes", { "Net.Ports", "Net.Rides" })
local V = {}
W.Votes = V

local PROTO = "v1"
local WINDOW = 1800                         -- a trip can be voted on for half an hour
local MAX_DRIVERS, MAX_VOTERS = 200, 60     -- kept in the saved file
local KEEP = 90 * 86400
local HOUR_MAX = 8
local ASK_GAP, ASK_AGAIN, ASK_KEYS, ASK_PEERS = 20, 600, 6, 3
local ANSWER_GAP, ANSWER_MINUTE = 15, 12
local TOLD_KEEP = 3600
local MAX_PEERS = 80

local function now() return W.Now() end
local function fire(what) W.Fire("VOTES", what) end

-- [driver's key] = { at, v = { [voter's key] = time, negative for a thumb down } }
local function book()
	local db = W.db or W.InitDB()
	if type(db.votes) ~= "table" then db.votes = {} end
	return db.votes
end

---------------------------------------------------------------------------
-- My vote
---------------------------------------------------------------------------

local trip               -- the trip to vote on (W.Char().voteTrip: a /reload keeps it)
local pending            -- a vote the channel did not take yet: { up, name, at }

-- lost: paid in full, and it never came
local function offer(id, key, name, place, kind, lost)
	if not key or not name or W.Char().votedTrip == id or trip and trip.id == id then return end
	trip = { id = id, key = key, name = name, place = place, kind = kind, at = time(), lost = lost and tonumber(lost) or nil }
	W.Char().voteTrip = trip
	fire("trip")
end

local function over() trip, W.Char().voteTrip = nil, nil end
-- A portal or food that is over: a vote needs the whole price paid; gold handed back takes it away again.
local function settle(on, id, price, paid, ...)
	if on and (tonumber(paid) or 0) >= (tonumber(price) or 0) then return offer(id, ...) end
	if trip and trip.id == id then
		over()
		fire("late")
	end
end

function V.Trip()
	if trip and math.abs(time() - trip.at) > WINDOW then
		over()
		W.After(0, function() fire("late") end)
	end
	return trip
end
function V.Can() return V.Trip() ~= nil end

W.Listen("RIDE", function(r)
	-- (paid and over, also one that never brought the rider there: that is what a thumb down is for)
	if type(r) == "table" and r.id and r.paid and W.RIDE_ENDED[r.state] and not r.crewRide then offer(r.id, r.driverKey, r.driver, r.dest, "summon") end
end)
W.Listen("PORTS", function()
	local t = W.Ports.Trip()
	if not (t and t.id and W.Ports.ENDED[t.state]) then return end
	-- (who left by themselves is not asked)
	settle(t.state == "done" or t.state == "failed" and t.reason ~= "out", t.id, t.price, t.paid, t.key, t.name, t.place, "portal", t.state ~= "done" and t.paid)
end)

W.Listen("EATS", function(what, id)
	local o = (what == "ended" or what == "late") and W.Eats.Order(id)
	if o and o.role == "buyer" then settle(o.state ~= "cancelled", o.id, o.fee, o.paid, o.mage, o.mageName, nil, "food", o.state ~= "delivered" and o.paid) end
end)

local function count(driver, voter, up)
	local b = book()
	local d = b[driver]
	if type(d) ~= "table" or type(d.v) ~= "table" then
		d = { v = {} }
		b[driver] = d
		local n, old = 0, nil
		for k, x in pairs(b) do
			n = n + 1
			if k ~= driver and (not old or (x.at or 0) < (b[old].at or 0) or (x.at or 0) == (b[old].at or 0) and k < old) then old = k end
		end
		if n > MAX_DRIVERS then b[old] = nil end
	end
	d.at = time()
	d.v[voter] = up and time() or -time()
	local n, old = 0, nil
	for k, at in pairs(d.v) do
		n = n + 1
		if not old or math.abs(at) < math.abs(d.v[old]) or math.abs(at) == math.abs(d.v[old]) and k < old then old = k end
	end
	if n > MAX_VOTERS then d.v[old] = nil end
end

local function say()
	if not pending then return end
	if now() - pending.at > WINDOW or W.SendChannel("HV", PROTO, "V", W.Faction(), pending.up and "1" or "0", pending.name) then pending = nil end
end

function V.Give(up)
	local t = V.Trip()
	if not t then return false end
	over()
	W.Char().votedTrip = t.id
	count(t.key, W.myKey, up and true or false)
	pending = { up = up, name = t.name, at = now() }
	say()
	if t.kind == "summon" and W.ride and W.ride.id == t.id then W.Rate(up and 5 or 1) end
	fire("given")
	return true
end

---------------------------------------------------------------------------
-- What others say
---------------------------------------------------------------------------

local told = {}          -- [driver's key] = { [player's key] = { up, down, at } }
local peers, peerCount = {}, 0 -- players heard with Hailstone: [key] = { addr, at }
local askedAt, askedKey, waits = nil, {}, {} -- waits: [player's key] = { [driver's key] = true }: only what I asked counts
local lately = {}        -- [voter's key] = times of their votes in the last hour

local function known(key)
	if W.drivers[key] or W.hiddenDrivers and W.hiddenDrivers[key] then return true end
	local seen = W.db and W.db.seenDrivers
	if type(seen) == "table" and seen[key] ~= nil or W.Ports.Heard(key) then return true end
	for _, c in ipairs(W.Eats and W.Eats.Couriers and W.Eats.Couriers() or {}) do if c.key == key then return true end end
	return false
end

local function mine(key)
	local d = book()[key]
	local up, down = 0, 0
	for _, at in pairs(type(d) == "table" and type(d.v) == "table" and d.v or {}) do
		if at > 0 then up = up + 1 else down = down + 1 end
	end
	return up, down
end

local function middle(list)
	table.sort(list)
	local n = #list
	return n % 2 == 1 and list[(n + 1) / 2] or (list[n / 2] + list[n / 2 + 1]) / 2
end

function V.Of(key)
	local share, size = {}, {}
	local function add(up, down)
		if up + down > 0 then share[#share + 1], size[#size + 1] = up / (up + down), up + down end
	end
	add(mine(key))
	for _, a in pairs(told[key] or {}) do if now() - a.at <= TOLD_KEEP then add(a.up, a.down) end end
	if #share == 0 then return nil end
	return math.floor(middle(share) * 100 + 0.5), math.floor(middle(size))
end

function V.Ask(keys)
	local t = now()
	if type(keys) ~= "table" or askedAt and t - askedAt < ASK_GAP then return end
	local want = {}
	for _, key in ipairs(keys) do
		if #want < ASK_KEYS and type(key) == "string" and not (askedKey[key] and t - askedKey[key] < ASK_AGAIN) then want[#want + 1] = key end
	end
	if #want == 0 then return end
	local list = {}
	for key, p in pairs(peers) do
		if t - p.at < 1800 and not W.IsHidden(key) then
			local about = false
			for _, k in ipairs(want) do if k == key then about = true end end -- (nobody is asked about themselves)
			if not about then list[#list + 1] = key end
		end
	end
	if #list == 0 then return end
	table.sort(list)
	askedAt = t
	for _, key in ipairs(want) do askedKey[key] = t end
	for _ = 1, math.min(ASK_PEERS, #list) do
		local key = table.remove(list, math.random(1, #list))
		waits[key] = { at = t }
		for _, k in ipairs(want) do waits[key][k] = true end
		W.SendTo(peers[key].addr, "HV", PROTO, "A", unpack(want))
	end
end

local answered, minute, inMinute = {}, 0, 0
local function answer(addr, key, f)
	local t = now()
	if answered[key] and t - answered[key] < ANSWER_GAP then return end
	if t - minute >= 60 then minute, inMinute = t, 0 end
	if inMinute >= ANSWER_MINUTE then return end
	local out = {}
	for i = 3, 2 + ASK_KEYS do
		local k = f[i]
		if type(k) == "string" and k ~= "" and #k <= 48 and k ~= W.myKey then
			local up, down = mine(k)
			if up + down > 0 then out[#out + 1] = k .. ":" .. up .. ":" .. down end
		end
	end
	if #out == 0 then return end
	answered[key], inMinute = t, inMinute + 1
	W.SendTo(addr, "HV", PROTO, "T", unpack(out))
end

local function heardAnswer(key, f)
	local w, got = waits[key], false
	if not w or now() - w.at > 60 then return end
	for i = 3, 2 + ASK_KEYS do
		local k, up, down = (f[i] or ""):match("^([^:]+):(%d%d?):(%d%d?)$")
		up, down = W.Int(up), W.Int(down)
		if k and w[k] == true and k ~= key and up and down and up + down > 0 and up + down <= MAX_VOTERS then
			told[k] = told[k] or {}
			told[k][key] = { up = up, down = down, at = now() }
			w[k], got = nil, true
		end
	end
	if got then fire("heard") end
end

local function heardVote(key, f)
	local up, name = f[4], W.Clean(f[5] or "", 48)
	local driver = name ~= "" and W.Key(name)
	if f[3] ~= W.Faction() or up ~= "1" and up ~= "0" or not driver or driver == key or driver ~= W.myKey and not known(driver) or W.IsHidden(key) then return end
	local t, list = now(), {}
	for _, at in ipairs(lately[key] or {}) do if t - at < 3600 then list[#list + 1] = at end end
	if #list >= HOUR_MAX then return end
	list[#list + 1] = t
	lately[key] = list
	count(driver, key, up == "1")
	fire("heard")
end

-- A player whose message only Hailstone sends (Net.Inbox).
function Mod.seen(key, addr)
	if not peers[key] then
		if peerCount >= MAX_PEERS then
			local old
			for k, p in pairs(peers) do if not old or p.at < peers[old].at then old = k end end
			peers[old], peerCount = nil, peerCount - 1
		end
		peerCount = peerCount + 1
	end
	peers[key] = { addr = addr, at = now() }
end

function Mod.heard(addr, name, key, f, chan)
	if f[1] ~= PROTO or not key or key == W.myKey then return end
	if f[2] == "V" then
		if chan == "CHANNEL" then heardVote(key, f) end
	elseif chan == "WHISPER" then
		if f[2] == "A" then answer(addr, key, f) elseif f[2] == "T" then heardAnswer(key, f) end
	end
end
W.NetKind("HV", { channel = true, whisperToo = true }, function(...) return Mod.heard(...) end)

W.OnLogin(function()
	local b, t = book(), time()
	for k, d in pairs(b) do
		if type(d) ~= "table" or type(d.v) ~= "table" or type(d.at) ~= "number" or t - d.at > KEEP then
			b[k] = nil
		else
			for voter, at in pairs(d.v) do if type(at) ~= "number" then d.v[voter] = nil end end
		end
	end
	local t0 = W.Char().voteTrip
	if type(t0) == "table" and type(t0.at) == "number" and type(t0.key) == "string" and type(t0.name) == "string" then
		trip = t0
		if V.Trip() then fire("trip") end
	end
	W.Every(20, function()
		W.Safe("votes", say)
		V.Trip()
	end)
end)
