-- Module: Net.Call
-- Purpose: "Call a Warlock": a group calls a Warlock near it to summon the ones who are missing. The group clicks the
--   portal itself, so a Warlock with no crew can do it.
-- API: W.Call.Missing, Toggle, Count, Place, Price, SetPrice, Why, Leads, Start, Again, Stop, State, Left, Due, Owes, List, Search, NextSearch,
--   WhisperMacro, Whispered, MakesRaid, Invite, Warlock, Portal, Casting, BackToParty, CanSummon, Answer, Job, Mate, JobDue, NextSummon, Summoned, EndJob,
--   SummonMacro, Log (one line in Trips for one deal, changed as gold moves)
-- Wire: kind "HC", unknown to Wuber (which drops it). By channel, and by whisper to a Warlock the caller wrote to:
--   c1~C~id~<H|A>~<how many>~<copper>~<place>~<map id>~<realm claim>     the call
--   c1~X~id~<t: another Warlock took it>                                 it is over
--   By whisper only: c1~Y~id (I'm in), c1~N~id (no)
-- Events: fires CALL (what: yes, said, over, portal, joined and others), CALL_HEARD (call), CALL_GONE (call, taken),
--   CALL_LATE (call: I said yes and no invite came), TRADE_GOLD (key, name, copper given, copper got; every finished trade)
-- Saved (W.Char().callSave, for ten minutes): the call and the job, over a /reload.
-- Limits: one click sends one whisper to one player, never the same one twice in half an hour. The /who runs in the
--   click. Nothing is paid here. A Warlock who said no gets no card from that caller for half an hour, one with riders none at all.
--   Only who came by the Warlock's portal is paid for: who walked in costs nothing.

local _, W = ...
local Mod = W.Module("Net.Call", { "Net.Who" })
local C = {}
W.Call = C

local PROTO = "c1"
local EVERY, LAST = 45, 600     -- the call goes out again every 45 s, for ten minutes
local AGAIN = 1800              -- nobody is whispered twice in half an hour
local MAX_FOUND, LEVEL = 30, 20 -- (Ritual of Summoning is learned at 20)
local CLICKERS = 2
local WAITS, LOST = 300, 10     -- a yes waits this long for the invite; out of the group this long: over
local SAVED, SETTLE = 600, 10   -- how long a saved call holds; the group is not read yet for so long after a login
local QUIET, PATIENCE = 60, 120 -- a no, and nothing in the minute after it: the call is over; a whisper is waited for this long
local BESIDE = { ["Blackrock Mountain"] = { 1428, "Burning Steppes", 1427, "Searing Gorge" } } -- a place between two zones

local call, off = nil, {}       -- the call under way; the missing ones left out
local portal                    -- since when the Warlock's portal stands here
local past = {}                 -- [Warlock's key] = a call that is over and was not all paid
local loadedAt                  -- a saved call or job came back then

local function now() return W.Now() end
local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if ok then return a, b end
end
local function fire(what) W.Fire("CALL", what) end
local function idOk(v) return type(v) == "string" and v:match("^%w%w%w%w%w%w$") ~= nil end
local function yes(v) return W.Plain(v) == true end

---------------------------------------------------------------------------
-- The group: who is here, who is missing
---------------------------------------------------------------------------

local function members()
	local out, raid = {}, yes(try(IsInRaid))
	for i = 1, raid and 40 or 4 do
		local unit = (raid and "raid" or "party") .. i
		local name = W.UnitName(unit)
		local key = name and W.Key(name)
		if key and key ~= W.myKey then
			local _, class = try(UnitClass, unit)
			local gone = W.Plain(try(UnitIsConnected, unit)) == false
			out[#out + 1] = { unit = unit, name = name, key = key, class = W.Str(class) or "", offline = gone or nil,
				seen = not gone and yes(try(UnitIsVisible, unit)), here = not gone and yes(try(UnitIsVisible, unit)) and W.Beside(unit) }
		end
	end
	return out
end

-- t: the call or the job. Whoever was summoned and is here now came by the portal.
local function arrivals(t, m)
	if not t.want[m.key] then return end
	if not m.here and C.Summoned(m) then t.aimed[m.key] = true end
	if m.here and t.aimed[m.key] then t.came[m.key] = true end
end

-- Those too far away to click. During a call: those it was made for (who joins later came to help).
function C.Missing()
	local out = {}
	for _, m in ipairs(members()) do
		if call then arrivals(call, m) end
		if not m.here and (not call or call.want[m.key] and not (call.came[m.key] and m.seen)) then
			m.on = call ~= nil or not off[m.key] and not m.offline
			out[#out + 1] = m
		end
	end
	return out
end

-- What is owed when only some of them were summoned: one who is offline or left is not waited for once somebody came.
-- Returns the sum, how many are still waited for, how many came. With nobody missing (nil): only for those who came.
local function share(price, n, came, missing)
	local wait, asleep, here = 0, 0, 0
	for _, m in ipairs(missing or {}) do if m.offline then asleep = asleep + 1 else wait = wait + 1 end end
	for _ in pairs(came) do here = here + 1 end
	if here == 0 then wait = wait + asleep end
	local all = here + wait
	return all >= n and price or math.floor(price * all / n / 100 + 0.5) * 100, wait, here
end
function C.Due() return share(call.price, call.n, call.came, C.Missing()) end

-- One line in Trips for one deal: copper is all that was paid so far (minus: by me), short the price while it is less than that.
function C.Log(id, place, name, copper, short, kind)
	C.logged = (C.logged or 0) + 1
	local log, e, at = type(W.db.portalLog) == "table" and W.db.portalLog or {}, nil, nil
	for i = #log, 1, -1 do if log[i].id == id then e, at = log[i], i break end end
	if copper == 0 and not short then
		if at then table.remove(log, at) end
		return
	end
	e = e or W.Ports.Log(place, name, copper, kind)
	e.id, e[4], e.unpaid = id, copper, short
end
function C.Toggle(key)
	off[key] = not off[key] or nil
	fire("group")
end
function C.Count()
	local n = 0
	for _, m in ipairs(C.Missing()) do if m.on then n = n + 1 end end
	return n
end
local function clickers()
	local n = 1
	for _, m in ipairs(members()) do if m.here then n = n + 1 end end
	return n
end

function C.Place() return (W.DestHere()) end
function C.Price() return math.max(W.MIN_PRICE, W.Int(W.Char().callPrice) or 10000) end
function C.SetPrice(v) W.Char().callPrice = math.max(W.MIN_PRICE, math.min(99999999, math.floor(tonumber(v) or 0))) end

local function leads()
	return yes(try(UnitIsGroupLeader, "player")) or yes(try(IsInRaid)) and yes(try(UnitIsGroupAssistant, "player"))
end

C.Leads = leads

-- Why no call can go out: "group", "lead", "missing", "clickers", "combat", "place"; nil when it can.
function C.Why()
	if W.InCombat() then return "combat" end
	if not W.InGroup() then return "group" end
	if not leads() then return "lead" end
	if C.Count() == 0 then return "missing" end
	if clickers() < CLICKERS then return "clickers" end
	if (C.Place() or "") == "" then return "place" end
end

---------------------------------------------------------------------------
-- The caller
---------------------------------------------------------------------------

function C.State() return call end

local function fields() return call.id, W.Faction(), call.n, call.price, call.place, call.map or "", W.RealmClaimTag and W.RealmClaimTag() or "" end

local function shout()
	call.sentAt = now()
	return W.SendChannel("HC", PROTO, "C", fields())
end

-- What /who is asked, one a click: the place, my zone, then the zones the place lies in, in the game's own language.
local function names()
	local _, spot = W.DestHere()
	local out, had = {}, {}
	local function put(name)
		if type(name) ~= "string" or name == "" or had[name] then return end
		had[name], out[#out + 1] = true, name
	end
	local function map(id, english)
		local info = type(C_Map) == "table" and try(C_Map.GetMapInfo, id)
		put(type(info) == "table" and W.Str(info.name) or english)
	end
	if type(spot) == "table" and spot.kind ~= "dungeon" then spot = nil end
	if spot then put(spot.name) end
	put(W.Str(try(GetRealZoneText)))
	if spot then
		map(spot.mapID)
		local b = BESIDE[spot.name] or {}
		for i = 1, #b, 2 do map(b[i], b[i + 1]) end
	end
	return out
end

function C.Start()
	local why = C.Why()
	if why then return false, why end
	local want = {}
	for _, m in ipairs(C.Missing()) do if m.on then want[m.key] = true end end
	call = { id = W.NewRideId(), at = now(), n = C.Count(), price = C.Price(), place = C.Place(), map = (W.MyPosition()), zones = names(), step = 0, found = {}, base = {}, want = want, came = {}, aimed = {} }
	for _, m in ipairs(members()) do call.base[m.key] = true end
	shout()
	fire("start")
	return true
end

-- Nobody came: the same call once more. A new id, so that whoever let the card go by is asked again.
function C.Again()
	if not call then return end
	call.id, call.at, call.over, call.noAt = W.NewRideId(), now(), nil, nil
	shout()
	fire("start")
end
function C.Left() return call and math.max(0, LAST - (now() - call.at)) or 0 end

-- to a Warlock who said yes: not needed any more
local function never(r, taken)
	r.yes, r.told = nil, nil
	W.SendTo(r.addr or r.name, "HC", PROTO, "X", call.id, taken and "t" or "")
end

-- What the Warlock of this call still gets for those they summoned: the sum, and who.
function C.Owes()
	local r = call and call.for_ and call.found[call.for_]
	if not r then return 0 end
	C.Missing()
	return math.max(0, (share(call.price, call.n, call.came)) - (r.paid or 0)), r
end
-- the deal with that Warlock is over: written down, also what was not paid
local function close()
	local left, r = C.Owes()
	if not r then return end
	local paid = r.paid or 0
	C.Log(call.id .. r.key, call.place, r.name, -paid, left > 0 and paid + left or nil, "summon")
	past[r.key] = left > 0 and { id = call.id .. r.key, place = call.place, name = r.name, paid = paid, due = paid + left } or nil
end

function C.Stop()
	if not call then return end
	close()
	if not C.Paid() then
		for _, r in pairs(call.found) do if r.yes then never(r) end end
		if not C.Warlock() then W.SendChannel("HC", PROTO, "X", call.id) end -- (whoever still has the card up)
	end
	call, portal = nil, nil
	fire("stop")
end

local function seen()
	local t = W.db.callAsked
	if type(t) ~= "table" then
		t = {}
		W.db.callAsked = t
	end
	for key, at in pairs(t) do if type(at) ~= "number" or time() - at > AGAIN or at > time() then t[key] = nil end end
	return t
end

-- Every Warlock known for this call: who said yes, then who answered, then as /who gave them.
function C.List()
	local out, asked = {}, seen()
	if not call then return out end
	for _, r in pairs(call.found) do
		r.here = W.InGroupWith(r.key)
		r.asked = asked[r.key] ~= nil
		r.rank = r.here and 1 or r.yes and 2 or r.no and 5 or r.said and 3 or 4
		out[#out + 1] = r
	end
	table.sort(out, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.n < b.n
	end)
	return out
end

local function add(name, level, area)
	local key = name and W.Key(name)
	if not key or key == W.myKey or W.IsHidden(key) then return nil end
	local r = call.found[key]
	if not r then
		call.total = (call.total or 0) + 1
		if call.total > MAX_FOUND then return nil end
		r = { key = key, name = name, n = call.total }
		call.found[key] = r
	end
	r.level, r.area = level or r.level, area or r.area
	return r
end

-- The zone the next click searches, or nil, the seconds to wait and the zone.
function C.NextSearch()
	if not call or #call.zones == 0 then return nil end
	local wait, zone = W.WhoWait(), call.zones[call.step % #call.zones + 1]
	if wait > 0 then return nil, wait, zone end
	return zone
end

-- Asks the game who is there: only ever from the player's click (the game refuses it otherwise).
function C.Search()
	local zone, mine = C.NextSearch(), call
	if not zone then return false end
	call.whoOpen, call.failed = true, nil
	local ok = W.Who(zone, "WARLOCK", LEVEL, function(...) if call == mine then add(...) end end, function(answered)
		mine.whoOpen = nil
		if answered then mine.step, mine.searched = mine.step + 1, zone else mine.failed = true end -- (the game said nothing: the same zone once more)
		fire("found")
	end)
	fire("search")
	return ok
end

-- "/w Nyx-Hollow [Hailstone] WTB summon to Dire Maul for 1 player, 1g total, clickers ready."
function C.WhisperMacro(r)
	if not call or seen()[r.key] then return nil end
	return W.WhisperMacro(W.MacroName(r.name), ("WTB summon to %s for %d %s, %s total, clickers ready."):format(call.place, call.n, call.n == 1 and "player" or "players", W.Money(call.price)))
end

-- The player's click sent it. One who has Hailstone also gets the card.
function C.Whispered(r)
	if not call then return end
	seen()[r.key], r.askedAt = time(), now()
	W.SendTo(r.name, "HC", PROTO, "C", fields())
	fire("found")
end

W.On("CHAT_MSG_WHISPER", function(text, sender)
	local key = call and W.Key(W.Str(sender) or "")
	local r = key and call.found[key]
	if not r or not seen()[key] then return end
	local ask, each = W.SaysPrice(text)
	local fresh = not r.said or r.no or ask ~= nil
	r.said, r.no, r.words = true, W.SaysNo(text), W.SaysWords(text)
	if ask then r.ask = each and ask * call.n or ask end
	fire(fresh and not r.no and "said" or "found")
end)

-- Would inviting one more turn the party into a raid?
function C.MakesRaid() return (W.Num((try(GetNumGroupMembers))) or 0) >= 5 and not yes(try(IsInRaid)) end

-- Invites one; the price they named is then the price. Five in the group make it a raid first. Returns ok, or false and "lead" or "combat".
function C.Invite(r)
	if not call then return false end
	if not (yes(try(UnitIsGroupLeader, "player")) or yes(try(UnitIsGroupAssistant, "player"))) then return false, "lead" end
	local party = rawget(_G, "C_PartyInfo")
	if C.MakesRaid() and W.InCombat() then return false, "combat" end
	r.invitedAt, r.deal = now(), r.ask
	if C.MakesRaid() then
		if type(party) ~= "table" then return false end
		call.raid = true
		W.Try("raid", party.ConvertToRaid)
		W.After(1, function() if call then W.Invite(r.addr or r.name) end end)
	else
		W.Invite(r.addr or r.name)
	end
	fire("found")
	return true
end

-- The Warlock of this call who is in my group, once there is one.
function C.Warlock()
	if not call then return nil end
	for _, m in ipairs(members()) do
		if m.class == "WARLOCK" and not call.base[m.key] then
			local r = call.found[m.key] or { key = m.key, name = m.name, n = 0 }
			call.found[m.key], r.unit, r.near = r, m.unit, m.here
			return r
		end
	end
end

-- the one who was paid in full, also once they have left
function C.Paid()
	if not call then return nil end
	local due = C.Due()
	for _, r in pairs(call.found) do if (r.paid or 0) > 0 and r.paid >= due then return r end end
end

-- Is this character at a cast or a channel (the portal's own is one)?
function C.Casting() return W.Str((try(rawget(_G, "UnitChannelInfo"), "player"))) ~= nil or W.Str((try(rawget(_G, "UnitCastingInfo"), "player"))) ~= nil end

-- Does the Warlock's portal stand here and wait for my click? The game may hide what another player casts: then it is theirs
-- when their target is somebody who is missing.
function C.Portal() return call ~= nil and portal ~= nil and now() - portal < 120 and not C.Casting() end
W.On("UNIT_SPELLCAST_CHANNEL_START", function(unit, _, spell)
	unit = W.Str(unit)
	local id, ritual = W.Num(spell), W.Drive.RITUAL_ID or 698
	if unit == "player" then -- (my own: whom I summon)
		local c, inIt = C.Job()
		local aim = inIt and id == ritual and W.UnitName("target")
		if aim and c.aimed then c.aimed[W.Key(aim)] = true end
		return
	end
	local r = call and C.Warlock()
	if not r or not unit or unit ~= r.unit then return end
	local aim, far = W.UnitName(unit .. "target"), nil
	local missing = C.Missing()
	for _, m in ipairs(missing) do if aim and m.key == W.Key(aim) then far = m.key end end
	if id and id ~= ritual or not id and not far then return end
	for _, m in ipairs(missing) do if not aim or m.key == far then call.aimed[m.key] = true end end -- (whom, the game hides sometimes)
	portal = now()
	fire("portal")
end)
W.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
	if not portal or not call then return end
	local r = C.Warlock()
	if r and W.Str(unit) ~= r.unit then return end
	portal = nil
	fire("closed")
end)

-- A raid cannot enter a dungeon: back to a party once it fits. True while that is still to do.
function C.BackToParty(go)
	if not yes(try(IsInRaid)) or (W.Num((try(GetNumGroupMembers))) or 0) > 5 or not yes(try(UnitIsGroupLeader, "player")) then return false end
	if go and W.InCombat() then W.UI.Toast(W.L["In combat"], "warn") return true end
	if go and not W.Try("party", C_PartyInfo.ConvertToParty) and W.UI then W.UI.Toast(W.L["Convert in the raid panel"], "warn") end
	return true
end

---------------------------------------------------------------------------
-- The Warlock
---------------------------------------------------------------------------

local heard = {} -- [caller's key] = { id, ... }, the last call from each
-- [caller's key] = when I said no; kept over a /reload
local function refused()
	local t = W.db.callNo
	if type(t) ~= "table" then
		t = {}
		W.db.callNo = t
	end
	for key, at in pairs(t) do if type(at) ~= "number" or at > time() or time() - at > AGAIN then t[key] = nil end end
	return t
end

local function canSummon()
	local _, class = try(UnitClass, "player")
	return W.Plain(class) == "WARLOCK" and (W.Num((try(UnitLevel, "player"))) or 0) >= LEVEL
end

local function heardCall(f, key, name, addr, chan)
	local id, n, price, place, map = f[3], W.Int(f[5]), W.Int(f[6]), W.CleanDest(f[7] or ""), W.Int(f[8])
	if not idOk(id) or f[4] ~= W.Faction() or not n or n < 1 or n > 39 or not price or price < 0 or price > 99999999 or place == "" then return end
	if not canSummon() or W.IsHidden(key) or W.InGroup() or W.RideActive() or W.InInstance() or C.Job() then return end
	if W.Drive.IsOpen() and W.Drive.UnfinishedCount() > 0 then return end -- (my own riders come first)
	local B = W.Mod("Net.Beacons")
	if B.claimType then
		local _, other = B.claimType(f[9])
		if other then return end
	end
	-- the channel reaches everyone: only those in the same zone are asked
	if chan ~= "WHISPER" then
		local mine, p = (W.MyPosition()), W.ExactPlace(place)
		if not mine or map ~= mine and not (p and p.mapID == mine) then return end
	end
	if refused()[key] then return end
	local had = heard[key]
	if had and (had.id == id and not had.taken or now() - had.at < 60) then return end
	local c = { id = id, key = key, name = name, addr = addr, n = n, price = price, place = place, at = now() }
	heard[key] = c
	W.Fire("CALL_HEARD", c)
end

-- The Warlock's click on the card. After a no that caller is not heard for half an hour.
function C.Answer(c, ok)
	if c.gone then return end
	c.answer = ok and true or false
	if ok then
		c.at, c.want, c.came, c.aimed = now(), {}, {}, {}
		if W.Drive.IsOpen() then -- (nobody else asks for a summon while I am with this group)
			W.Jobs.StopCall()
			if not W.Drive.IsPaused() then
				c.paused = true
				W.Drive.SetPaused(true)
			end
		end
	else
		refused()[c.key] = time()
	end
	W.SendTo(c.addr, "HC", PROTO, ok and "Y" or "N", c.id)
	fire("job")
end

-- The call I said yes to, until I am done, the caller called it off or I left the group. Then: whether I am in it.
function C.Job()
	for key, c in pairs(heard) do if c.answer and not c.gone then return c, W.InGroupWith(key) end end
end
-- Is this one of the group I summon for? They are never riders of mine (DR.NeverRider).
function C.Mate(key)
	local c, inIt = C.Job()
	return c ~= nil and inIt and W.InGroupWith(key)
end

-- Does this one pay me for their group, or did they?
function C.Deal(key)
	local c = heard[key]
	return c ~= nil and c.joined == true
end

local function jobLog(c)
	local due, got = share(c.price, c.n, c.came), c.got or 0
	C.Log(c.id .. c.key, c.place, c.name, got, got < due and due or nil, "summon")
end
-- The job is over: into Trips, also when it was not paid; my own riders go on.
local function endJob(c)
	c.gone = true
	jobLog(c)
	local DR = W.Drive
	if W.InGroup() then for _, m in ipairs(members()) do if DR.helpers and not DR.customers[m.key] then DR.helpers[m.key] = true end end end
	if c.paused and DR.IsOpen() and DR.IsPaused() then DR.SetPaused(false) end
	c.paused = nil
end
function C.EndJob()
	local c = C.Job()
	if c then
		if not c.joined then W.SendTo(c.addr, "HC", PROTO, "N", c.id) end -- (they wait no longer)
		endJob(c)
	end
	fire("job")
end
-- What the job brings, how many are still to summon, how many came. Called off: only who came counts.
function C.JobDue(c)
	local all = C.Missing()
	for _, m in ipairs(all) do c.want[m.key] = true end
	for _, m in ipairs(members()) do arrivals(c, m) end
	return share(c.price, c.n, c.came, not c.off and all or nil)
end
-- the box is on their screen, or they said yes: a second summon is a shard lost
function C.Summoned(m)
	local api = rawget(_G, "C_IncomingSummon")
	local n = type(api) == "table" and W.Num((try(api.IncomingSummonStatus, m.unit)))
	return n == 1 or n == 2
end
function C.NextSummon()
	local c = C.Job()
	if c and c.off then return nil end
	for _, m in ipairs(C.Missing()) do if not m.offline and not C.Summoned(m) then return m end end
end
function C.SummonMacro(m)
	return m.unit and "/target [@" .. m.unit .. "]\n/cast " .. (W.Str(try(W.Drive.Ritual)) or "Ritual of Summoning") or nil
end

-- The trade, read only: what was paid, for both sides' Trips.
local deal
local function readDeal()
	local name = W.UnitName("npc")
	deal = deal or { gave = 0, got = 0 }
	deal.key, deal.name = deal.key or name and W.Key(name), deal.name or name
	deal.gave = W.Num((try(GetPlayerTradeMoney))) or deal.gave
	deal.got = W.Num((try(GetTargetTradeMoney))) or deal.got
end
W.On("TRADE_SHOW", function() deal = nil readDeal() end)
for _, ev in ipairs({ "TRADE_MONEY_CHANGED", "PLAYER_TRADE_MONEY", "TRADE_ACCEPT_UPDATE" }) do W.On(ev, readDeal) end
W.On("UI_INFO_MESSAGE", function(_, text)
	if not deal or not deal.key or W.Str(text) ~= rawget(_G, "ERR_TRADE_COMPLETE") then return end
	local d = deal
	deal = nil
	W.Fire("TRADE_GOLD", d.key, d.name, d.gave, d.got)
	local r, c, p = call and call.found[d.key], heard[d.key], past[d.key]
	local net = d.gave - d.got -- (gold handed back counts)
	if net == 0 then return end
	if r then
		r.paid = math.max(0, (r.paid or 0) + net)
		C.Log(call.id .. r.key, call.place, r.name, -r.paid, nil, "summon")
		fire("paid")
	elseif p then -- (paid after all)
		p.paid = math.max(0, p.paid + net)
		C.Log(p.id, p.place, p.name, -p.paid, p.paid < p.due and p.due or nil, "summon")
		fire("paid")
	elseif c and c.answer and c.joined then
		c.got = math.max(0, (c.got or 0) - net)
		jobLog(c)
		fire("job")
	end
end)

-- The caller's invite is accepted as a driver's is.
W.On("PARTY_INVITE_REQUEST", function(inviter)
	local c = heard[W.Key(W.Str(inviter) or "") or ""]
	if c and c.answer and not c.gone and W.db and W.db.autoAccept ~= false then W.AcceptInvite() end
end)

function Mod.heard(addr, name, key, f, chan)
	if f[1] ~= PROTO or not key or key == W.myKey then return end
	local sub = f[2]
	if sub == "C" then return heardCall(f, key, name, addr, chan) end
	if sub == "X" then
		local c = heard[key]
		if not c or c.id ~= f[3] or c.gone then return end
		c.taken = f[4] == "t" or nil
		if c.answer and not c.off then
			local due = C.JobDue(c) and share(c.price, c.n, c.came)
			if c.joined and due > (c.got or 0) then c.off = true else endJob(c) end -- (what I am owed stays on the screen)
		elseif c.off then
			return
		else
			c.gone = true
		end
		return W.Fire("CALL_GONE", c, c.taken)
	end
	if chan ~= "WHISPER" or not idOk(f[3]) then return end
	local mine = call ~= nil and f[3] == call.id
	if sub == "Y" then
		if not mine or C.Warlock() or C.Paid() then -- (called off, or somebody else has it)
			if not W.InGroupWith(key) then W.SendTo(addr, "HC", PROTO, "X", f[3], mine and "t" or "") end
			return
		end
		local r = add(name)
		if r and not r.yes then
			r.yes, r.addr, r.no = true, addr, nil
			fire("yes")
		end
	elseif sub == "N" and mine then
		call.noAt = now()
		local r = call.found[key]
		if r then r.no, r.said, r.yes = true, true, nil end
		fire("found")
	end
end
W.NetKind("HC", { channel = true, whisperToo = true }, function(...) return Mod.heard(...) end)

-- Is anybody's answer still to come, or a yes to be taken up?
local function hope(t)
	for _, r in pairs(call.found) do
		if r.yes or r.said and not r.no or r.askedAt and not r.no and t - r.askedAt < PATIENCE then return true end
	end
	return false
end

local function jobTick(t)
	local c, inIt = C.Job()
	if not c then return end
	if inIt then
		c.joined, c.lostAt = true, nil
		C.JobDue(c)
	elseif c.joined or W.InGroup() then -- (left it, or in another group: no invite can reach me)
		c.lostAt = c.lostAt or t
		if t - c.lostAt > LOST then C.EndJob() end
	elseif t - c.at > WAITS then
		C.EndJob()
		W.Fire("CALL_LATE", c)
	end
end

-- The Warlock left the group: written down what they got. The others are called for again, at what is left of the price.
local function left(t)
	call.goneAt = call.goneAt or t
	if t - call.goneAt < LOST then return end
	local due, _, came = share(call.price, call.n, call.came)
	if #C.Missing() == 0 then return C.Stop() end
	close()
	call.with, call.for_, call.goneAt = nil, nil, nil
	call.n, call.price = math.max(1, call.n - came), math.max(W.MIN_PRICE, call.price - due)
	for key in pairs(call.came) do call.want[key] = nil end
	call.came, call.aimed, portal = {}, {}, nil
	C.Again()
end

function Mod.tick()
	local t = now()
	if loadedAt and t - loadedAt < SETTLE and not W.InGroup() then return end
	jobTick(t)
	if not call then return end
	if not W.InGroup() then return C.Stop() end
	local w = C.Warlock()
	if w then
		call.goneAt = nil
		for _, r in pairs(call.found) do if r.yes and r ~= w and not W.InGroupWith(r.key) then never(r, true) end end
		if call.with ~= w.key then
			call.with = w.key
			if call.for_ ~= w.key then
				call.for_, call.came, call.aimed = w.key, {}, {}
				if w.deal then call.price = w.deal end
			end
			fire("joined")
		end
		return
	end
	if C.Paid() then return end
	if call.with then return left(t) end
	if call.over then return end
	if t - call.at >= LAST and not hope(t) or call.noAt and t - call.noAt >= QUIET and not hope(t) then
		call.over = true
		return fire("over")
	end
	if t - call.at < LAST and t - call.sentAt >= EVERY then shout() end
end

-- A /reload keeps the call and the job. Times are moved to the new clock.
local TIMES = { "at", "sentAt", "noAt", "goneAt", "lostAt", "invitedAt", "askedAt" }
local function shift(x, by) for _, k in ipairs(TIMES) do if type(x[k]) == "number" then x[k] = x[k] + by end end end
W.On("PLAYER_LOGOUT", function()
	local c = C.Job()
	if call then
		call.whoOpen = nil
		for _, r in pairs(call.found) do r.unit = nil end
	end
	W.Char().callSave = (call or c) and { at = time(), clock = now(), call = call, job = c } or nil
end)
local function restore()
	local s = W.Char().callSave
	W.Char().callSave = nil
	if type(s) ~= "table" or type(s.at) ~= "number" or type(s.clock) ~= "number" or time() < s.at then return end
	local by = now() - s.clock - (time() - s.at)
	local x, j = s.call, s.job
	if type(x) == "table" and idOk(x.id) and type(x.found) == "table" and type(x.want) == "table" and type(x.at) == "number" then
		shift(x, by)
		for _, r in pairs(x.found) do shift(r, by) end
		call = x
	end
	if type(j) == "table" and idOk(j.id) and type(j.key) == "string" and type(j.came) == "table" and type(j.at) == "number" then
		shift(j, by)
		heard[j.key] = j
	end
	loadedAt = now()
	if time() - s.at <= SAVED then return end
	if call then -- (too long ago: only what was not paid is kept)
		close()
		call = nil
	end
	if C.Job() then endJob(C.Job()) end
end
W.OnLogin(function()
	W.Safe("call saved", restore)
	W.Every(2, function() W.Safe("call", Mod.tick) end)
end)
