-- Module: Net.Discovery
-- Purpose: Whisper rounds, the gossip mesh (K), known drivers and contacts, the community's members online.
-- API: W.NameFromKey, W.CommunitySeeds, W.KnownDrivers, W.IsKeptKnown, W.Contacts, W.WhisperRound,
--   NETK.{KEEP_ASK,KEEP_LOOK,OFFLINE_AGAIN,BOUNCE_KEEP,CHANNEL_FRESH,ROUND_MAX,ROUND_STEP,OPEN_EVERY,OPEN_BURST_GAP,OPEN_MAX,CLOSED_EVERY,CLOSED_OTHERS,SILENT_AFTER,REJOIN_GAP,Q_GAP,Q_CAP,OFFLINE_FOR,OFFLINE_TWICE,KNOWN_MAX,PEERS_MAX,GOSSIP_NAMES,GOSSIP_FRESH,GOSSIP_PEER_GAP,GOSSIP_CAP,GOSSIP_LIVE_MIN,GOSSIP_SEEN,GOSSIP_TOLD_KEEP,GOSSIP_AGED_ASK,UNCONFIRMED_MAX,UNCONFIRMED_TRIES,K_SEEN_FRESH,ADVERT_FRESH,MENTION_GAP,MENTION_CAP,MENTION_STEP,MENTION_QUEUE,MENTION_QUIET}
-- Internals: capLeft, goodName, gossipNames, heardGossip, keepAlive, maybeGossip, rememberPeer, round, sendMentionQ, tickWhisper,
--   held / newsFor (the names a peer holds already, from our Ks to her and hers to us: a K with nothing else is not sent; sets
--   Net.Transport.namesLeft)
-- Uses: Net.Base, Net.Community, Net.Transport, Net.Beacons, Net.Favourites
-- Later: (none)
-- Events: listens (none); fires (none)
-- Standalone: no
-- Test: tests/net/discovery_test.lua
-- From: Net.lua 3142-3851 (Wuber 2.2.1)
--
---------------------------------------------------------------------------
-- Being a rider: the whisper fallback and the gossip mesh
---------------------------------------------------------------------------
-- The channel is only a bonus. Every client keeps the drivers it knows (favourites,
-- trips, drivers heard in the last 14 days) and the Wuber users it has
-- whispered with ("contacts", 14 days), and asks them by whisper (Q) in small rounds. Two
-- clients that whisper may swap a K: up to 8 names of drivers each heard DIRECTLY (their
-- own D) in the last 30 min. A name from a K is only "unconfirmed": it is never shown as a
-- driver; we ask it (Q) and list it only when that character answers with its own D. So a
-- K can only suggest names to ask; price, state and dest always come from the driver.

local _, W = ...
local Mod = W.Module("Net.Discovery", { "Net.Base", "Net.Community", "Net.Transport", "Net.Beacons", "Net.Favourites" })
local BaseMod = W.Mod("Net.Base")
local CommunityMod = W.Mod("Net.Community")
local TransportMod = W.Mod("Net.Transport")
local BeaconsMod = W.Mod("Net.Beacons")
local FavouritesMod = W.Mod("Net.Favourites")
local NETK, address, call, clock, fb = BaseMod.NETK, BaseMod.address, BaseMod.call, BaseMod.clock, BaseMod.fb
local myKey, now, pruneSeen, seenList = BaseMod.myKey, BaseMod.now, BaseMod.pruneSeen, BaseMod.seenList
local CX, comm = CommunityMod.CX, CommunityMod.comm
local whisperKind = TransportMod.whisperKind
local beaconFor, whisperBeacon = BeaconsMod.beaconFor, BeaconsMod.whisperBeacon
local db = FavouritesMod.db
local plain, str, num = W.Plain, W.Str, W.Num

NETK.CHANNEL_FRESH = 90    -- a driver heard on the channel this recently needs no whispered Q
NETK.ROUND_MAX = 8         -- whispered Qs per round
NETK.ROUND_STEP = 1        -- seconds between them
NETK.OPEN_EVERY = 60       -- a round this often while the Wuber window is open
NETK.OPEN_BURST_GAP = 120  -- at most one full-pool opening burst per this many seconds
NETK.OPEN_MAX = 40         -- whispered Qs in one opening burst (every known driver)
NETK.CLOSED_EVERY = 300    -- ... and this often while it is closed (a smaller one)
NETK.CLOSED_OTHERS = 600   -- ... and this often for non-favourite drivers while closed
NETK.SILENT_AFTER = 75     -- a rider who heard nobody on the channel this long after its ping tries a rejoin, only if its own ping did not come back (2.6.5: no forced whisper round any more)
NETK.REJOIN_GAP = 300      -- channel rejoin is attempted at most once per this many seconds, and never if our own echo or another player was heard since joining
NETK.Q_GAP = 45            -- one whispered Q per driver per this (see qGap)
NETK.Q_CAP = 16            -- whispered Qs in any 60 s
NETK.OFFLINE_FOR = 300     -- "No player named": no Q to them for 5 min
NETK.OFFLINE_TWICE = 1800 -- ... 30 min for anybody whose name bounces a second time in a row
NETK.OFFLINE_AGAIN = 3600  -- ... an hour from the third bounce in a row on (a driver not heard for a day: from the second). A whisper from them ends the row.
NETK.BOUNCE_KEEP = 14400   -- a row of bounces (fb.bounced) is forgotten this long after its last one
NETK.KNOWN_MAX = 40        -- known drivers (confirmed) asked at most
NETK.PEERS_MAX = 30        -- contacts kept (W.db.peers)
NETK.GOSSIP_NAMES = 8      -- names in a K
NETK.GOSSIP_FRESH = 1800   -- only drivers heard directly in the last 30 min are passed on
NETK.GOSSIP_PEER_GAP = 600 -- a K to the same peer at most once per 10 min
NETK.GOSSIP_CAP = 6        -- Ks we send in any 60 s
NETK.GOSSIP_LIVE_MIN = 6   -- fewer live names than this: recently seen ones follow
NETK.GOSSIP_SEEN = 4       -- ... at most this many
NETK.GOSSIP_TOLD_KEEP = 1800 -- a K goes to a peer only when it holds a name she has not had from us, nor told us herself, in this long
NETK.GOSSIP_AGED_ASK = 10  -- a name a peer passes on as "seen N minutes ago" is asked only when N is under this (see heardGossip)
NETK.UNCONFIRMED_MAX = 60  -- names to confirm
NETK.UNCONFIRMED_TRIES = 2 -- Qs to an unconfirmed name before it is dropped (and ignored 30 min)
NETK.K_SEEN_FRESH = 10     -- a known driver not answering us, whom a whispered K saw this many minutes ago or less (or no age), is asked at once

fb.unconfirmed = {} -- key -> { key, name, at, from, tries }
fb.rejected = fb.rejected or {}    -- key -> when an unconfirmed or unreachable name was dropped (not taken again for 30 min)
fb.direct = {}      -- key -> { name, at, ruleset, said (it is their own word) }: drivers whose own D we heard (for K)
fb.kSentTo = {}     -- key -> when we last sent them a K
fb.kSent = {}       -- times of our Ks, for the cap
fb.advertHeard = {} -- key -> { name, at, channel, confirmed }: senders of "[Wuber]" lines in public chat
fb.routeHeard = {}  -- key -> when a guild/group K named this known driver (to prompt a quick Q)

NETK.MENTION_GAP = 3600   -- a name that says "wuber" in public chat gets one hidden Q per this (seconds)
NETK.MENTION_CAP = 12      -- ... and at most this many such Qs in any hour
NETK.MENTION_STEP = 10     -- ... at most one per this many seconds
NETK.MENTION_QUEUE = 5     -- ... at most this many wait to be sent (more mentions are dropped)
NETK.MENTION_QUIET = 60    -- ... none in the first this many seconds after login or reload
NETK.ADVERT_FRESH = 120    -- a "[Wuber]" line's sender is asked (Q) in the next rounds for this long

-- "anita lift" -> "Anita Lift": a name to whisper when only the key is known.
function W.NameFromKey(key)
	key = str(key)
	if not key then return nil end
	return (key:gsub("(%a)([^%s%-]*)", function(a, b) return a:upper() .. b end))
end

-- A character name fit to whisper: "First Surname" (letters, ' and - in each part), at most
-- 40 bytes; else nil.
local function goodName(name)
	name = W.CleanName(name)
	if not name or #name > 40 then return nil end
	local first, last = name:match("^(%S+) (%S+)$")
	if not first then return nil end
	local part = "^[%a\128-\255][%a\128-\255'%-]*$"
	if not (first:match(part) and last:match(part)) or W.OddSpelling(name) then return nil end
	return name
end
Mod.goodName = goodName

-- The Wuber community's members online now: whisper seeds that
-- reach across Forever's internal realms. Up to 10, Warlocks first, then the latest asked
-- least; { key, name, addr, lock }. Read again at most once a minute; every field guarded
-- (a secret or missing field just leaves that member out).
function W.CommunitySeeds()
	if comm.state ~= "member" or not comm.clubId then return {} end
	local t = now()
	if CX.seeds and t - (CX.seedsAt or -1000) < 60 then return CX.seeds end
	local out, locks, others = {}, {}, {}
	local okc, ids = CX.call("GetClubMembers", comm.clubId)
	if okc and type(plain(ids)) == "table" then
		local E = type(Enum) == "table" and type(Enum.ClubMemberPresence) == "table" and Enum.ClubMemberPresence or {}
		local off = num(E.Offline) or 3
		local me = myKey()
		for i, mid in ipairs(ids) do
			if i > 500 then break end
			local okm, info = CX.call("GetMemberInfo", comm.clubId, plain(mid))
			info = okm and plain(info) or nil
			if type(info) == "table" then
				local raw = str(info.name)
				local pres = num(info.presence)
				local key = raw and W.Key(raw)
				local name = raw and goodName(raw)
				if key and name and key ~= me and plain(info.isSelf) ~= true and pres and pres ~= off and pres ~= 0
					and not W.IsHidden(key) then
					local e = { key = key, name = name, addr = address(raw) or name, lock = num(info.classID) == 9 }
					if e.lock then locks[#locks + 1] = e else others[#others + 1] = e end
				end
			end
		end
	end
	local function byAsked(a, b)
		local qa, qb = fb.qAt[a.key] or -1, fb.qAt[b.key] or -1
		if qa ~= qb then return qa < qb end
		return a.key < b.key
	end
	table.sort(locks, byAsked)
	table.sort(others, byAsked)
	for _, list in ipairs({ locks, others }) do
		for _, e in ipairs(list) do
			if #out < CX.SEEDS_MAX then out[#out + 1] = e end
		end
	end
	CX.seeds, CX.seedsAt = out, t
	return out
end

-- The saved contacts: W.db.peers[key] = { name, addr, at = time(), ruleset (new entries), heardOn (the server; W.SeenHere) }.
local function peerList()
	local d0 = db()
	if type(d0.peers) ~= "table" then d0.peers = {} end
	return d0.peers
end

-- Forgets contacts not heard for SEEN_KEEP and the oldest past PEERS_MAX.
local function prunePeers(stamp)
	local list = peerList()
	local n = 0
	for k, e in pairs(list) do
		if type(e) ~= "table" or not num(e.at) or stamp - e.at > NETK.SEEN_KEEP or type(k) ~= "string" then
			list[k] = nil
		else
			n = n + 1
		end
	end
	while n > NETK.PEERS_MAX do
		local oldKey, oldAt
		for k, e in pairs(list) do
			if not oldAt or e.at < oldAt or (e.at == oldAt and k < oldKey) then oldKey, oldAt = k, e.at end
		end
		list[oldKey] = nil
		n = n - 1
	end
end

local function rememberPeer(key, name, addr)
	local list, stamp = peerList(), clock()
	local p = list[key]
	local isNew = type(p) ~= "table"
	if isNew then
		p = { ruleset = W.Ruleset() }
	elseif p.ruleset then
		p.ruleset = W.Ruleset() or p.ruleset -- heard here now; an old untagged entry stays untagged
	end
	p.heardOn = (isNew or p.heardOn or p.ruleset) and W.ServerId() or nil -- (W.SeenHere: the tag is my type, not their word)
	p.name, p.addr, p.at = name, addr, stamp
	list[key] = p
	prunePeers(stamp)
end

-- Two names alike in all that counts: this player's own steady number (W.TieRank), so no name is asked first by everybody.
local function tieBefore(a, b)
	local ta, tb = W.TieRank(a.key), W.TieRank(b.key)
	if ta ~= tb then return ta < tb end
	return a.key < b.key
end

-- The drivers this client knows and may ask by whisper: favourites, the community's members online,
-- drivers heard in the last 14 days (W.db.seenDrivers, 60 at most; 40 kept here) and from the trip
-- history (40 in all), then the unconfirmed names from gossip; never ourselves or a hidden
-- driver. A list of { key, name, addr, fav, club, seen (time() last heard), trip,
-- unconfirmed }: favourites and members first, then the latest heard.
function W.KnownDrivers()
	local me = myKey()
	local out, by = {}, {}
	local function entry(key, make)
		key = W.Key(key)
		if not key or key == me or key == "?" or W.IsHidden(key) then return nil end
		local e = by[key]
		if not e and make then
			e = { key = key }
			by[key] = e
			out[#out + 1] = e
		end
		return e
	end
	local function named(e, name, addr)
		if not e then return end
		if not e.name then e.name = goodName(name) end
		if not e.addr then e.addr = address(addr) end
	end
	for key, on in pairs(db().favs) do
		local e = on and W.FavHere(key) and entry(key, true)
		if e then e.fav = true end
	end
	-- the Wuber community's members online, across internal realms
	local okS, club = pcall(W.CommunitySeeds)
	for _, m in ipairs(okS and club or {}) do
		local e = entry(m.key, true)
		if e then
			e.club = true
			e.name = e.name or m.name
			e.addr = e.addr or m.addr
		end
	end
	pruneSeen()
	for key, s in pairs(seenList()) do
		local e = W.SeenHere(s) and entry(key, true)
		if e then e.seen = s.at end
	end
	local rides = db().rides
	for i = #rides, 1, -1 do
		local t = rides[i]
		if type(t) == "table" and W.SeenHere(t) then
			local e = entry(t.driverKey or t.driver, true)
			if e then e.trip = true end
		end
	end
	-- names and addresses: as last heard, then as saved, then from the key
	for key, d in pairs(W.drivers) do named(entry(key), d.name, d.addr) end
	for key, s in pairs(seenList()) do
		if W.SeenHere(s) then named(entry(key), s.name, s.addr) end
	end
	for i = #rides, 1, -1 do
		local t = rides[i]
		if type(t) == "table" and W.SeenHere(t) then named(entry(t.driverKey or t.driver), t.driver, nil) end
	end
	local stamp, usuallyOn = clock(), W.DriverUsuallyOn
	-- The sort asks every comparison for a driver's usual hours (hundreds of times for a full list, and this list is
	-- built for every list of names a peer sends): worked out once a driver, when first asked.
	local onOf = {}
	local function usually(e)
		local u = onOf[e]
		if u == nil then
			u = usuallyOn(e.key, stamp)
			onOf[e] = u
		end
		return u
	end
	table.sort(out, function(a, b)
		local ma, mb = (a.fav or a.club) and true or false, (b.fav or b.club) and true or false
		if ma ~= mb then return ma end
		if usuallyOn then
			local ua, ub = usually(a), usually(b)
			if ua ~= ub then return ua end
		end
		local sa, sb = num(a.seen) or 0, num(b.seen) or 0
		if sa ~= sb then return sa > sb end
		return tieBefore(a, b)
	end)
	while #out > NETK.KNOWN_MAX do table.remove(out) end
	by = {} -- the drivers trimmed out are no longer known (AUD-35)
	for _, e in ipairs(out) do
		e.name = e.name or goodName(W.NameFromKey(e.key)) or W.NameFromKey(e.key)
		e.addr = e.addr or e.name
		by[e.key] = e
	end
	-- unconfirmed names last, oldest first (they wait their turn)
	local un = {}
	for key, u in pairs(fb.unconfirmed) do
		if not by[key] and key ~= me and not W.IsHidden(key) then un[#un + 1] = u end
	end
	-- (fresh before stale, a name a peer heard live goes before one seen hours ago)
	table.sort(un, function(a, b)
		local fa, fb2 = (a.age or 0) < 60, (b.age or 0) < 60
		if fa ~= fb2 then return fa end
		if a.at ~= b.at then return a.at < b.at end
		return tieBefore(a, b)
	end)
	for _, u in ipairs(un) do
		out[#out + 1] = { key = u.key, name = u.name, addr = u.name, unconfirmed = true }
	end
	return out
end

-- The contacts (Wuber users we whispered with) of this ruleset, latest first: { key, name, addr, contact = true }.
function W.Contacts()
	local out, me = {}, myKey()
	prunePeers(clock())
	for key, p in pairs(peerList()) do
		if key ~= me and W.SeenHere(p) then
			local name = goodName(p.name) or goodName(W.NameFromKey(key))
			if name then out[#out + 1] = { key = key, name = name, addr = address(p.addr) or name, contact = true, at = p.at } end
		end
	end
	table.sort(out, function(a, b)
		if a.at ~= b.at then return a.at > b.at end
		return tieBefore(a, b)
	end)
	return out
end

local round = { loginAt = nil, loginDone = false, lastFull = -1000, lastCore = -1000, lastOpen = -1000, shown = false, pruneAt = 0, confirmAt = nil, silentPingAt = nil }

local function capLeft(list, t, cap, window)
	for i = #list, 1, -1 do
		if t - list[i] >= (window or 60) then table.remove(list, i) end
	end
	return cap - #list
end

-- How long since our last Q to this one before another: 15 s for "Ping drivers"; while the
-- window is closed 5 min (favourites) or 10 min (contacts); else 10 min for a
-- contact, 5 min for a driver who didn't answer our last Q (not driving now: they whisper
-- us when they go online), 100 s for one who answers (their changes come to us anyway),
-- otherwise 45 s.
local function qGap(e, scope, force, opening)
	if force then return 15 end
	-- a "[Wuber]" advert newer than our last Q: he is on now, ask soon
	local adv, q0 = fb.advertHeard[e.key], fb.qAt[e.key]
	if adv and now() - adv.at < NETK.ADVERT_FRESH and (not q0 or adv.at > q0) then return 15 end
	-- a guild/group K newer than our last Q: respect the per-driver Q_GAP cooldown
	local rh = fb.routeHeard[e.key]
	if rh and now() - rh < NETK.ADVERT_FRESH and (not q0 or rh > q0) then return NETK.Q_GAP end
	if e.contact then return 600 end
	if scope == "core" and not e.unconfirmed then
		if W.AnyWatch and W.AnyWatch() then return (e.fav or e.seen) and 300 or NETK.CLOSED_OTHERS end
		return e.fav and 300 or NETK.CLOSED_OTHERS
	end
	if opening and not e.unconfirmed then return 60 end
	local q, a = fb.qAt[e.key], fb.answeredAt[e.key]
	if q and not (a and a >= q) then return 300 end
	if a then return 100 end
	return NETK.Q_GAP
end

local function askable(e, t, scope, force, opening)
	local key = e.key
	local heard = fb.chanHeard[key]
	if heard and t - heard < NETK.CHANNEL_FRESH and W.drivers[key] then return false end
	if BaseMod.away(key, t) then return false end
	local q = fb.qAt[key]
	if q and t - q < qGap(e, scope, force, opening) then return false end
	return true
end

-- One round of whispered Qs: to up to 8 known drivers (or 40 on an opening burst)
-- not heard on the channel in the last 90 s, not known to be offline and not asked too
-- lately, a second apart; 16 at most in any minute (except the opening burst). scope: "full"
-- (window open, login, "Ping drivers"), "core" (window closed: favourites, contacts,
-- unconfirmed, community, and seen drivers heard in the last day or usually on at this hour),
-- "confirm" (unconfirmed names only, just after a K).
-- Returns how many were queued.
function W.WhisperRound(scope, force, opening)
	if not W.db or W.net.cantSend then return 0 end
	-- (a rider whose ride is under way has booked: no Qs, so no answers)
	if W.RideActive and W.RideActive() then return 0 end
	local t = now()
	if opening then round.lastOpen = t end
	if scope == "full" then round.lastFull = t end
	if scope ~= "confirm" then round.lastCore = t end
	if W.RINGS_ON and W.Mod("Net.RingRider").hold(scope, force, t, opening) then return 0 end -- rings
	local list = {}
	local function consider(e)
		if W.RINGS_ON and W.Mod("Net.RingRider").skip(e, scope, force, list) then return end -- rings
		local adv = fb.advertHeard[e.key]
		local advFresh = adv ~= nil and t - adv.at < NETK.ADVERT_FRESH and not W.drivers[e.key]
		local rh = fb.routeHeard[e.key]
		local routeFresh = rh ~= nil and t - rh < NETK.ADVERT_FRESH and (not fb.qAt[e.key] or rh > fb.qAt[e.key]) and not W.drivers[e.key]
		-- (window closed: a saved driver last heard over a day ago waits until the player looks; Net.Base longGone)
		local fits = scope == "full" or e.unconfirmed or advFresh or routeFresh
			or (scope == "core" and (e.fav or e.contact or e.club or (e.seen and not BaseMod.longGone(e.key))))
		if scope == "confirm" then fits = e.unconfirmed or advFresh or routeFresh end
		if fits and e.addr and askable(e, t, scope, force, opening) then
			e.order = #list + 1
			list[#list + 1] = e
		end
	end
	local knownDrivers = W.KnownDrivers()
	local known = {}
	for _, e in ipairs(knownDrivers) do
		known[e.key] = true
		consider(e)
	end
	for _, e in ipairs(W.Contacts()) do
		if not known[e.key] and not W.IsHidden(e.key) then consider(e) end
	end
	local function tier(e)
		if e.fav then return 1 end
		if e.club then return 2 end
		local a = fb.answeredAt[e.key]
		if a and t - a < 300 then return 2 end
		if e.unconfirmed then return 4 end
		if e.contact then return 5 end
		return 3
	end
	if W.RINGS_ON then tier = W.Mod("Net.RingRider").tier(tier, t) end -- rings
	local stamp, usuallyOn = clock(), W.DriverUsuallyOn
	table.sort(list, function(a, b)
		local ta, tb = tier(a), tier(b)
		if ta ~= tb then return ta < tb end
		if opening then
			local sa, sb = a.seen or 0, b.seen or 0
			if sa ~= sb then return sa > sb end
		end
		if (ta == 1 or ta == 3) and usuallyOn then
			local ua, ub = usuallyOn(a.key, stamp), usuallyOn(b.key, stamp)
			if ua ~= ub then return ua end
		end
		local qa, qb = fb.qAt[a.key] or -1, fb.qAt[b.key] or -1
		if qa ~= qb then return qa < qb end
		return a.order < b.order
	end)
	-- (counted when planned; sent within 8 s: a 70 s window keeps any 60 s of sends to 16)
	local left = capLeft(fb.qSent, t, NETK.Q_CAP, 70)
	-- names from a K never use the whole allowance: half is kept for the drivers we know
	-- (a peer flooding K could otherwise keep every real Q from going out)
	if scope == "confirm" then left = left - NETK.ROUND_MAX end
	local maxQ
	if opening then
		maxQ = NETK.OPEN_MAX
	else
		maxQ = math.min(NETK.ROUND_MAX, math.max(0, left))
	end
	local picked = {}
	for i = 1, math.min(#list, maxQ) do picked[i] = list[i] end
	for i = 1, #picked do
		local e = picked[i]
		fb.qAt[e.key] = t
		fb.qSent[#fb.qSent + 1] = t
		if e.unconfirmed then
			local u = fb.unconfirmed[e.key]
			if u then u.tries = (u.tries or 0) + 1 end
		end
		local function send()
			if W.RideActive and W.RideActive() then return end -- booked meanwhile (an A came)
			-- heard on the channel meanwhile, or found offline: no Q
			local h = fb.chanHeard[e.key]
			if h and now() - h < NETK.CHANNEL_FRESH and W.drivers[e.key] then return end
			if BaseMod.away(e.key, now()) then return end
			fb.qAddr[e.key] = e.addr
			whisperKind(e.addr, "Q", unpack(BeaconsMod.qArgs())) -- (the fields of every question, 2.6.5 version included: Net.Beacons qArgs)
		end
		if i == 1 then send() else W.After((i - 1) * NETK.ROUND_STEP + math.random() * 0.3, send) end
	end
	return #picked
end

-- The drivers we heard directly in the last 30 min, latest first, as names for a K (not
-- `except`, not ourselves, not hidden), fitting one message.
local function gossipNames(except)
	if W.RINGS_ON then return W.Mod("Net.Rings").names(except) end -- rings
	local t, me, rs, list = now(), myKey(), W.RulesetSure(), {} -- (2.9.6: never a guess)
	if rs == "" then rs = nil end
	for key, e in pairs(fb.direct) do
		if t - e.at > NETK.GOSSIP_FRESH then
			fb.direct[key] = nil
		elseif key ~= except and key ~= me and not W.IsHidden(key) and goodName(e.name)
			and not (rs and e.ruleset and e.ruleset ~= "" and e.ruleset ~= rs) then
			list[#list + 1] = { key = key, name = goodName(e.name), at = e.at }
		end
	end
	table.sort(list, function(a, b)
		if a.at ~= b.at then return a.at > b.at end
		return tieBefore(a, b)
	end)
	-- (with few drivers live, up to 4 seen in the last 24 h follow,
	-- each as "Name Surname:minutes" since last heard; old clients skip those names)
	if #list < NETK.GOSSIP_LIVE_MIN then
		local stamp, old, have = num(call(time)) or 0, {}, {}
		for _, e in ipairs(list) do have[e.key] = true end
		for key, sd in pairs(seenList()) do
			local at = type(sd) == "table" and W.SeenHere(sd) and num(sd.at)
			local name = at and goodName(sd.name)
			if name and not have[key] and key ~= except and key ~= me and not sd.unlisted and not W.IsHidden(key)
				and stamp - at >= 0 and stamp - at < 86400 then
				old[#old + 1] = { key = key, name = name, age = math.floor((stamp - at) / 60) }
			end
		end
		table.sort(old, function(a, b)
			if a.age ~= b.age then return a.age < b.age end
			return tieBefore(a, b)
		end)
		for i = 1, math.min(#old, NETK.GOSSIP_SEEN) do
			list[#list + 1] = { key = old[i].key, name = old[i].name .. ":" .. old[i].age, at = -1 }
		end
	end
	local names, size = {}, #W.Encode("K")
	for _, e in ipairs(list) do
		if #names >= NETK.GOSSIP_NAMES or size + 1 + #e.name > NETK.MAX_BYTES then break end
		names[#names + 1] = e.name
		size = size + 1 + #e.name
	end
	return names
end

-- What a peer holds already: the names our Ks to her carried (noted when a K leaves, so one given up on a full outbox does
-- not count) and the names of her own Ks to us. A K of nothing but such names tells her nothing: a client of any version
-- skips a name it knows, and a name it could not confirm it would only ask once more. Such a K is not sent, so on a busy
-- driver the Ks that do go are the ones somebody can use. After GOSSIP_TOLD_KEEP a name counts as new to her again (that is
-- how long a client leaves a name alone that did not answer).
local held = { told = {}, heard = {} } -- [peer key] = { [name key] = when }
local function nameKey(name)
	name = tostring(name or "")
	return W.Key(goodName(name:match("^(.-):%d+$") or name)) -- ("Name Surname:minutes": the name)
end
local function noteNames(map, key, names, t)
	if not key then return end
	local row = map[key]
	for i = 1, math.min(#names, NETK.GOSSIP_NAMES) do
		local k = nameKey(names[i])
		if k then
			if not row then
				row = {}
				map[key] = row
			end
			row[k] = t
		end
	end
end
local function newsFor(key, names, t)
	local told, heard = held.told[key], held.heard[key]
	for _, name in ipairs(names) do
		local k = nameKey(name)
		if k then
			local a, b = told and told[k], heard and heard[k]
			if not ((a and t - a < NETK.GOSSIP_TOLD_KEEP) or (b and t - b < NETK.GOSSIP_TOLD_KEEP)) then return true end
		end
	end
	return false
end
local function pruneHeld(t)
	for _, map in pairs(held) do
		for key, row in pairs(map) do
			for k, at in pairs(row) do
				if t - at >= NETK.GOSSIP_TOLD_KEEP then row[k] = nil end
			end
			if not next(row) then map[key] = nil end
		end
	end
end
TransportMod.namesLeft = function(key, text)
	local kind, _, f = W.Decode(text)
	if kind == "K" and type(f) == "table" then noteNames(held.told, key, f, now()) end
end
Mod.held = held -- (read by the tests)

-- After any Wuber whisper from a peer: our K to them, if we have names she does not hold yet and haven't
-- looked at what to tell her in 10 min (6 Ks a minute at most), a moment later.
local function maybeGossip(addr, key, kind, f)
	-- (2.6.5) a table question (a list question that says its version) is answered by an open driver with her table, which
	-- names the other open drivers: no names (K) go with it. Any other question gets the names as before, also one that says
	-- its version: an asker whose own lists are off (the switches, a /reload after the update, the pause after malformed lists)
	-- never asks for a table, and her names come only this way. A player who is not driving still answers with names.
	-- While my lists are off (the switches, or the pause after malformed lists) no table goes: the names go as before.
	local tables = false
	if W.RINGS_ON then tables = W.Mod("Net.RingList").on() == true end -- rings
	if W.RINGS_ON and tables and kind == "Q" and type(f) == "table" and W.Mod("Net.RingList").turnQ(f) and W.DriverBeacon and W.DriverBeacon() then return end -- rings
	local t = now()
	if W.RINGS_ON and tables and W.Mod("Net.Rings").namesKnown(key, kind, f) then return end -- rings
	local last = fb.kSentTo[key]
	if last and t - last < NETK.GOSSIP_PEER_GAP then return end
	local names = gossipNames(key)
	if #names == 0 then return end
	if not newsFor(key, names, t) then
		fb.kSentTo[key] = t -- nothing new for her: looked at again when the gap is over, and no K counted
		return
	end
	if capLeft(fb.kSent, t, NETK.GOSSIP_CAP) <= 0 then return end
	if TransportMod.kRoom and not TransportMod.kRoom() then return end
	fb.kSentTo[key] = t
	fb.kSent[#fb.kSent + 1] = t
	W.After(0.5 + math.random() * 1.5, function()
		if TransportMod.kRoom and not TransportMod.kRoom() then return end
		local fresh = gossipNames(key)
		if #fresh > 0 and newsFor(key, fresh, now()) then W.SendTo(addr, "K", unpack(fresh)) end
	end)
end

-- K: names of drivers (whisper only, from any Wuber user). Unknown good names become
-- unconfirmed (asked soon; listed only when they answer with their own D).
-- A name passed on as "seen N minutes ago" (releases up to 2.6.3 add up to four of them to a K) is a driver the peer knows
-- and has NOT heard in the last half hour, though it asks her every few minutes: she has almost always logged off, and a
-- question to her comes back "No player named". Real traffic (11 December 2026, counts only): a name passed on with N of
-- 30 or more was 18 times as often a player whose whisper bounced as an open driver, a name with N under 15 was 14 times
-- as often an open driver, and every open driver was also passed on as heard just now. So a name of NETK.GOSSIP_AGED_ASK
-- minutes or more is not taken on that word (a younger one is: a peer who has just logged in knows her drivers only that
-- way), and neither is any "seen N minutes ago" name whose whisper from here bounced (fb.bounced: until she is heard herself).
-- A seen driver counts as known only while he is inside the kept 40 (AUD-36).
function W.IsKeptKnown(key)
	if not seenList()[key] then return false end
	for _, e in ipairs(W.KnownDrivers()) do
		if e.key == key then return not e.unconfirmed end
	end
	return false
end

local function heardGossip(key, f, allowSelf, source)
	local t, me = now(), myKey()
	local rs, seen = W.RulesetSure(), seenList() -- (2.9.6: never a guess: a name is left out only on what I know)
	if rs == "" then rs = nil end
	noteNames(held.heard, key, f, t) -- (she holds these: our K need not tell her)
	local cap = NETK.UNCONFIRMED_MAX
	local n, theirs = 0, 0
	for _, u in pairs(fb.unconfirmed) do
		n = n + 1
		if u.from == key then theirs = theirs + 1 end
	end
	-- One player's names wait in at most as many places as one K has names, so the names of others always find room (a K comes
	-- once in ten minutes from one player, and its names are asked and gone by then).
	local room = NETK.GOSSIP_NAMES
	local known = {}
	for k in pairs(W.drivers) do known[k] = true end
	for _, e in ipairs(W.KnownDrivers()) do
		if not e.unconfirmed then known[e.key] = true end
	end
	for _, e in ipairs(W.Contacts()) do known[e.key] = true end
	local added = 0
	for i = 1, math.min(#f, NETK.GOSSIP_NAMES) do
		-- "Name Surname:minutes": a driver the peer saw that long ago
		local raw, age = f[i], nil
		local base, mins = tostring(raw or ""):match("^(.-):(%d+)$")
		if base then raw, age = base, math.min(1440, tonumber(mins) or 1440) end
		local name = goodName(raw)
		local k = name and W.Key(name)
		local rej = k and fb.rejected[k]
		local stale = age ~= nil and k ~= nil and (age >= NETK.GOSSIP_AGED_ASK or fb.bounced[k] ~= nil)
		-- 2.6.5: a driver we know whose last Q from us went unanswered (the rounds leave her alone for 5 min), named in a
		-- whispered K as seen lately (no age: a 2.6.3/2.6.4 K), is asked at once (the 12 Dec steps: a rider with
		-- no channel ignored seven lists naming its last driver). The confirm round asks her,
		-- Q_GAP apart; only her own D lists her. One never asked, or answered, is the rounds' business as before.
		local q, a = k and fb.qAt[k], k and fb.answeredAt[k]
		local seenLately = k and known[k] and not allowSelf and (not age or age <= NETK.K_SEEN_FRESH)
			and q ~= nil and not (a and a >= q)
		local sd = k and seen[k]
		local srs = type(sd) == "table" and sd.ruleset or nil
		local wrongRuleset = rs ~= nil and srs ~= nil and srs ~= "" and srs ~= rs
		if k and k ~= me and (allowSelf or k ~= key)
			and not W.IsHidden(k) and not wrongRuleset then
			if not known[k] then
				if not stale and not fb.unconfirmed[k] and not (rej and t - rej < NETK.GOSSIP_FRESH) and n < cap and theirs < room then
					fb.unconfirmed[k] = { key = k, name = name, at = t, from = key, tries = 0, age = age or 0 }
					if W.FindLog then W.FindLog.Hint(k, source or "gossip") end
					n, theirs, added = n + 1, theirs + 1, added + 1
				end
			elseif ((allowSelf and (k == key or not age)) or seenLately) and not W.drivers[k] then
				fb.routeHeard[k] = t
				if W.FindLog then W.FindLog.Hint(k, source or "gossip") end
				added = added + 1
			end
		end
	end
	if added > 0 and not round.confirmAt then round.confirmAt = t + 3 + math.random() * 2 end
end

local function uiShown()
	local UI = W.UI
	if type(UI) ~= "table" or type(UI.IsShown) ~= "function" then return false end
	local ok, shown = pcall(UI.IsShown)
	return ok and shown == true
end

-- W.net.byWhisper, W.net.whisperOnly (see W.net).
local function health(t)
	local n = 0
	for _, d in pairs(W.drivers) do
		if d.via == "WHISPER" then n = n + 1 end
	end
	if W.RINGS_ON then n = n - W.Mod("Net.RingRider").whisperTold() end -- rings
	W.net.byWhisper = n
	local since = fb.joinedAt
	local quiet = since ~= nil and t - since >= 180 and (fb.chanOthersAt == nil or t - fb.chanOthersAt >= 180) and W.OnNetwork()
	local answered = false
	for _, a in pairs(fb.answeredAt) do
		if t - a < 180 then
			answered = true
			break
		end
	end
	W.net.whisperOnly = (quiet and answered) and true or false
	local u = 0
	for _ in pairs(fb.unconfirmed) do u = u + 1 end
	W.net.unconfirmed = u
end

-- Leaves and joins the channel again once a session (and at most once per REJOIN_GAP),
-- only when a rider's own channel question did not come back and nobody else was heard on the channel;
-- a client that has heard its own message or anyone else since it joined never leaves.
local function maybeRejoin(t)
	if W.net.rejoined or not W.OnNetwork() then return end
	if fb.pingHeld then return end -- (2.6.5 Net.ChannelSlots: the rider's Q never went on the channel, so no echo to judge by)
	local since = fb.joinedAt
	if not since then return end
	if fb.rejoinAt and t - fb.rejoinAt < NETK.REJOIN_GAP then return end
	if fb.chanOthersAt and t - fb.chanOthersAt < 300 then return end
	if (fb.echoAt and fb.echoAt >= since) or (fb.chanOthersAt and fb.chanOthersAt >= since) then return end
	local isRider = not (W.DriverBeacon and W.DriverBeacon())
	local pingAt = fb.pingAt
	if not (isRider and pingAt and pingAt >= since and t - pingAt >= NETK.SILENT_AFTER) then return end
	if W.InCombat() or type(LeaveChannelByName) ~= "function" then return end
	-- (Net.Base rejoin: the one channel repair at a time; it writes the find log's "rejoin isolated", leaves, and joins
	-- again 3 s later. False while another repair runs or at the session's cap: the next second looks again.)
	if not BaseMod.rejoin("isolated", 0) then return end
	W.net.rejoined = true
	fb.rejoinAt = t
end

local function pruneFallback(t)
	local function older(map, age)
		for k, v in pairs(map) do
			local at = type(v) == "table" and v.at or v
			if type(at) ~= "number" or t - at > age then map[k] = nil end
		end
	end
	older(fb.chanHeard, 600)
	older(fb.whispered, 60)
	older(fb.qAt, 1800)
	older(fb.answeredAt, 1800)
	older(fb.lastBeacon, 330)
	older(fb.prices, NETK.PRICE_KEEP)
	older(fb.replyAt, 60)
	older(fb.booked, NETK.BOOKED_FOR or 600) -- booked() only clears the one it is asked about
	older(fb.ended or {}, NETK.BOOKED_FOR or 600) -- (when that ride ended: of no use once its booking is gone)
	for k in pairs(fb.qAddr) do -- only read while its Q is within RIDER_KEEP (Bounty, Rides)
		local q = fb.qAt[k]
		if not q or t - q > (NETK.RIDER_KEEP or 330) then fb.qAddr[k] = nil end
	end
	older(fb.riders, 330) -- (RIDER_KEEP) a client that never drives would keep every asker
	older(fb.kSentTo, NETK.GOSSIP_PEER_GAP)
	pruneHeld(t)
	older(fb.rejected, NETK.GOSSIP_FRESH)
	for k in pairs(fb.saidOther or {}) do if not fb.rejected[k] then fb.saidOther[k] = nil end end -- (Net.Beacons otherType)
	for k in pairs(fb.saidWrong or {}) do if not fb.rejected[k] then fb.saidWrong[k] = nil end end -- (Net.Beacons saysMine)
	if fb.reachPingAt then older(fb.reachPingAt, NETK.REACH_PING_GAP or 1800) end
	older(fb.direct, NETK.GOSSIP_FRESH)
	older(fb.routeHeard, NETK.ADVERT_FRESH)
	older(fb.bounced, NETK.BOUNCE_KEEP)
	older(fb.bounceAt, NETK.BOUNCE_KEEP)
	older(fb.unreached, NETK.BOUNCE_KEEP)
	for k, until_ in pairs(fb.offlineUntil) do
		if t >= until_ then fb.offlineUntil[k] = nil end
	end
	for k, until_ in pairs(fb.wasOff) do
		if t >= until_ then fb.wasOff[k] = nil end
	end
	for k, u in pairs(fb.unconfirmed) do
		local q = fb.qAt[k]
		if (u.tries or 0) >= NETK.UNCONFIRMED_TRIES and q and t - q > 20 then -- no D within 20 s
			fb.unconfirmed[k] = nil
			fb.rejected[k] = t
		elseif t - u.at > NETK.GOSSIP_FRESH then
			fb.unconfirmed[k] = nil
		end
	end
end

local keepAlive -- (below: it sends with sendMentionQ)

-- Every second: the rounds (10 s after login; when the window opens; every 60 s while it is
-- open, every 5 min while closed; unconfirmed names a few seconds after a K), the health
-- figures and the rejoin check.
local function tickWhisper()
	local t = now()
	round.loginAt = round.loginAt or t
	local shown = uiShown()
	local wasLoginDone = round.loginDone
	if not round.loginDone then
		-- (with the window open the first round goes at once)
		if t - round.loginAt >= 10 or (shown and t - round.loginAt >= 1.5) then
			round.loginDone = true
			W.WhisperRound("full")
		end
	elseif shown and (not round.shown or t - round.lastFull >= NETK.OPEN_EVERY) then
		if not round.shown and t - round.lastOpen > NETK.OPEN_BURST_GAP then
			W.WhisperRound("full", false, true)
		else
			W.WhisperRound("full")
		end
	elseif not shown and t - round.lastCore >= NETK.CLOSED_EVERY then
		W.WhisperRound("core")
	elseif round.confirmAt and t >= round.confirmAt then
		round.confirmAt = nil
		W.WhisperRound("confirm")
	end
	-- (2.6.5: no forced whisper round 75 s after a channel ping nobody answered: a rider with the window open asks open
	-- drivers in turn, and the rounds of the window and the login go on as before)
	if wasLoginDone then round.shown = shown end
	health(t)
	maybeRejoin(t)
	if t >= (round.keepAt or 0) then
		round.keepAt = t + NETK.KEEP_LOOK
		keepAlive(t)
	end
	if t >= round.pruneAt then
		round.pruneAt = t + 15
		pruneFallback(t)
	end
end

-- One hidden Q to a name that mentioned Wuber in public chat (Net.Outreach decides who and when and
-- re-checks its rules just before): it counts against the normal whispered-Q cap, like a round's Q.
local function sendMentionQ(key, addr)
	local t = now()
	if capLeft(fb.qSent, t, NETK.Q_CAP, 70) <= 0 then return false end
	fb.qSent[#fb.qSent + 1] = t
	fb.qAt[key] = t
	fb.qAddr[key] = addr
	whisperKind(addr, "Q", unpack(BeaconsMod.qArgs())) -- (the fields of every question: Net.Beacons qArgs)
	return true
end

---------------------------------------------------------------------------
-- A driver heard only by whisper is asked once more before her row lapses
---------------------------------------------------------------------------
-- A driver listed from her own whispered D leaves the list NETK.DRIVER_TTL_WHISPER (660 s) after it (W.ExpireDrivers), and
-- nothing made sure she was asked again before that: a
-- closed window asks at most every 10 min in rounds that come every 5, a round can be full. So a driver who was open all
-- along dropped off at 11 min and came back at the next answer, minutes later. Now, NETK.KEEP_ASK seconds
-- before such a row would lapse, she is asked ONE plain Q (the same three fields as any whispered Q, inside the same
-- per-minute cap and booked like one, so no round asks her again on top), if her row matters to somebody now: the window
-- is open, or she is a favourite or at a watched place. An open driver answers with her D and
-- stays; a closed one does not answer, and her row lapses when it always did: no row lives longer than before unless the
-- driver herself said she is open. A ring member (her row is the ring's) and a row told by another driver are not asked.
-- (2.9.20) While the window is open, a favourite who was heard on the channel is asked in the same way, before
-- the row lapses: a channel left behind, or a D that did not come, else left them to what other drivers' tables say.
NETK.KEEP_ASK = 90
NETK.KEEP_LOOK = 5 -- seconds between two looks for such rows
keepAlive = function(t)
	if not W.db or W.net.cantSend or (W.RideActive and W.RideActive()) then return end
	local ttl = NETK.DRIVER_TTL_WHISPER
	local due, lapsed = {}, nil
	if W.RINGS_ON then lapsed = uiShown() and W.Mod("Net.Rings").lapsed end -- rings
	for key, d in pairs(W.drivers) do
		local at = d.whisperAt
		if at and d.via == "WHISPER" and not d.told and t - at >= ttl - NETK.KEEP_ASK and t - at <= ttl
			and t - (d.heard or 0) >= ttl - NETK.KEEP_ASK then
			local q = fb.qAt[key]
			if not (q and q >= at) and not BaseMod.away(key, t) then due[#due + 1] = d end
		elseif lapsed and not d.told and d.via ~= "WHISPER" and d.heard and W.IsFav(key) and lapsed(d, t + NETK.KEEP_ASK) then
			local q = fb.qAt[key]
			if not (q and q >= d.heard) and not BaseMod.away(key, t) then due[#due + 1] = d end
		end
	end
	if #due == 0 then return end
	table.sort(due, function(a, b)
		local x, y = a.whisperAt or 0, b.whisperAt or 0 -- (those of the channel first)
		if x ~= y then return x < y end
		return tieBefore(a, b)
	end)
	local looking = uiShown()
	local sent = 0
	for _, d in ipairs(due) do
		if sent >= 2 then break end
		local matters = looking or (db().favs[d.key] and W.FavHere(d.key))
			or (W.IsWatched and d.dest and W.IsWatched(d.dest) == true)
		local member = false
		if W.RINGS_ON then member = W.Mod("Net.Rings").ttl(d) ~= nil end -- rings
		local addr = address(d.addr or d.name)
		if matters and not member and addr then
			if not sendMentionQ(d.key, addr) then break end -- (the minute's questions are used up: the next look tries again)
			sent = sent + 1
		end
	end
end

-- for the Net modules that load after this one (REFACTOR-MAP section 2)
Mod.capLeft, Mod.goodName, Mod.heardGossip, Mod.maybeGossip, Mod.rememberPeer, Mod.round = capLeft, goodName, heardGossip, maybeGossip, rememberPeer, round
Mod.keepAlive = keepAlive
Mod.sendMentionQ = sendMentionQ
Mod.gossipNames = gossipNames -- (Net.GroupRoute: the names of its K)
Mod.tickWhisper = tickWhisper
