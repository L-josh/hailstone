-- Module: Net.Ports
-- Purpose: Mage portals. A Mage opens for the cities they can reach at one price; riders see them in the same list as
--   Warlocks, book, join the group, go to the Mage, pay by trade and take the portal.
-- API: W.Ports.List, Heard, Trip, Book, Cancel, Clear, Active, CITIES, Known, IsMage, Open, IsOpen, Price, SetPrice, Cities,
--   ToggleCity, Paused, Riders, Accept, Decline, Remove, MarkPaid, Next, Unpaid, Owed, Owing, Away, Offline, Debts, Deal,
--   Standing, Casting, PortalSpell, Runes, Cooldown, Again, Took, Note
-- Wire: kind "HP", unknown to Wuber (which drops it). On the channel:
--   p1~B~<1|0>~<H|A>~<copper>~<city letters>~<where the Mage stands>~<map id>~<realm claim>   the Mage's offer
--   p1~Q~<H|A>                                                                               a rider asks who is open
--   By whisper: p1~R~id~city~copper (book), A~id, N~id~why, C~id~why (cancel, either side), O~id~seconds (portal is up),
--   P~id (paid), L~id (landed), G~id (the rider missed the portal and asks again), W~id~why (paid, and has to wait: "rune", or
--   nothing when it goes on).
-- Saved (W.Char().portSave): on logout, for ten minutes: whether the Mage is open, their riders, the rider's trip.
-- Events: fires PORTS (what); with the rider as well: again, left (paid, then left), missed (the portal closed), late (never paid)
-- Fairness: this file makes no order. The list is ordered with the Warlocks by UI.Offers, by price.

local _, W = ...
local Mod = W.Module("Net.Ports", {})
local P = {}
W.Ports = P

local PROTO = "p1"
local EVERY, TTL = 60, 150          -- the Mage's offer goes out once a minute and lasts two and a half
local ASK_EVERY, ANSWER_GAP = 60, 20
local WAIT, GROUP_WAIT, TRIP_MAX = 45, 120, 1200
local STANDS = 60                   -- a portal stands for a minute
local SAVED, SETTLE = 600, 10       -- how long a saved state holds; the group is not read yet for so long after a login
local LATE, OWE, UNPAID = 120, 600, 300 -- a trade still counts after the end; what I owe stays on the list; how long a place is held unpaid
local MAX_RIDERS, MAX_MAGES = 4, 60

-- letter, place, spell, side
P.CITIES = {
	{ "S", "Stormwind", 10059, "A" }, { "I", "Ironforge", 11416, "A" }, { "D", "Darnassus", 11419, "A" },
	{ "O", "Orgrimmar", 11417, "H" }, { "U", "Undercity", 11418, "H" }, { "T", "Thunder Bluff", 11420, "H" },
}
local BY_LETTER, BY_SPELL, BY_PLACE = {}, {}, {}
for _, c in ipairs(P.CITIES) do BY_LETTER[c[1]], BY_SPELL[c[3]], BY_PLACE[c[2]] = c, c, c end
local RUNE = 17032 -- Rune of Portals

local function now() return W.Now() end
local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
end
local function str(v)
	v = W.Str(v)
	return v ~= "" and v or nil
end
local function copper(v)
	v = W.Int(v)
	return v and v >= 0 and v <= 99999999 and v or nil
end
local function idOk(v) return type(v) == "string" and v:match("^%w%w%w%w%w%w$") ~= nil end
local function fire(what) W.Fire("PORTS", what) end
local function send(to, sub, ...) return W.SendTo(to, "HP", PROTO, sub, ...) end

---------------------------------------------------------------------------
-- The rider: Mages heard, and one trip
---------------------------------------------------------------------------

local mages, mageCount = {}, 0
local trip
local askedAt
local loadedAt -- a saved trip or list came back then
local function settling() return loadedAt ~= nil and now() - loadedAt < SETTLE end

local function drop(key)
	if not mages[key] then return end
	mages[key] = nil
	mageCount = mageCount - 1
	fire("list")
end

local function heardOffer(f, key, name, addr)
	if f[3] ~= "1" then return drop(key) end
	local side = W.Faction()
	if side ~= "" and f[4] ~= side then return end
	local price = copper(f[5])
	local cities = {}
	for letter in tostring(f[6] or ""):gmatch("%u") do
		if BY_LETTER[letter] then cities[#cities + 1] = BY_LETTER[letter][2] end
	end
	if not price or price < W.MIN_PRICE or #cities == 0 then return drop(key) end
	local B = W.Mod("Net.Beacons")
	if B.claimType then
		local _, other = B.claimType(f[9])
		if other then return drop(key) end -- plays on another realm type: no whisper would get there
	end
	if not mages[key] then
		if mageCount >= MAX_MAGES then return end
		mageCount = mageCount + 1
	end
	mages[key] = { key = key, name = name, addr = addr, price = price, cities = cities, at = now(),
		from = W.CleanDest(f[7] or ""), mapID = W.Int(f[8]) }
	fire("list")
end

-- One row for each city a Mage goes to: { kind = "portal", key, name, addr, place, from, price }
function P.List()
	local out, t, me = {}, now(), W.myKey
	for key, m in pairs(mages) do
		if t - m.at <= TTL and key ~= me and not W.IsHidden(key) then
			for _, city in ipairs(m.cities) do
				if not W.SamePlace(city, m.from) then
					out[#out + 1] = { kind = "portal", key = key, name = m.name, addr = m.addr, place = city, from = m.from,
						mapID = m.mapID, price = m.price, state = "open" }
				end
			end
		end
	end
	return out
end

function P.Heard(key) return mages[key] ~= nil end -- a Mage who said they are open, this session

-- Asks the channel who is open (the window opened). At most once a minute.
function P.Ask()
	local t, side = now(), W.Faction()
	if side == "" or P.IsOpen() or (askedAt and t - askedAt < ASK_EVERY) then return false end
	if W.SendChannel("HP", PROTO, "Q", side) then
		askedAt = t
		return true
	end
	return false
end

local ENDED = { done = true, declined = true, cancelled = true, timeout = true, failed = true }
P.ENDED = ENDED
function P.Trip() return trip end
function P.Active() return trip ~= nil and not ENDED[trip.state] end

-- One line in Trips for a trip or a rider (o): written, or put right when a later trade changes it. Nothing left: the line goes,
-- unless `keep`. Returns the line.
function P.Note(o, city, name, copper, kind, keep)
	local log = (W.db or W.InitDB()).portalLog
	P.noted = (P.noted or 0) + 1
	for i = o.logAt and type(log) == "table" and #log or 0, 1, -1 do
		local e = log[i]
		if e[1] == o.logAt and e[3] == name then
			e[4] = copper
			if copper ~= 0 or keep then return e end
			table.remove(log, i)
			o.logAt = nil
			return nil
		end
	end
	if copper == 0 and not keep then return nil end
	local e = P.Log(city, name, copper, kind)
	o.logAt = e[1]
	return e
end

local deal -- the open trade: { key, gave, got }
local last -- my trip that ended last: a trade that was open then still counts
-- What I paid for a trip, in Trips.
local function write(t)
	local paid = t.paid or 0
	if t.state ~= "done" then
		local e = P.Note(t, t.place, t.name, -paid)
		if e then e.ended = true end -- (paid for nothing: that is written down too)
		return
	end
	local e = t.entry or { at = time(), driver = t.name, driverKey = t.key, dest = t.place, price = t.price, fromZone = t.from, service = "portal" }
	e.paid, e.unpaid = paid, paid < t.price or nil
	if not t.entry and type(W.AddTrip) == "function" then
		t.entry = e
		W.Safe("portal trip", W.AddTrip, e)
	end
end

local function setTrip(state, reason)
	if not trip or trip.state == state then return end
	trip.state, trip.stateAt, trip.reason = state, now(), reason
	if ENDED[state] then
		last = trip
		write(trip)
		if not trip.grouped then local t = trip W.After(3, function() Mod.leave(t) end) end
	end
	fire("trip")
end

-- What the Mage has of me: the gold I gave less what came back, or all of it when they say so.
local function countPaid(t)
	t.paid = math.max(0, t.gave or 0, t.byMage and t.price or 0)
	t.paidAt = t.paid >= t.price and (t.paidAt or now()) or nil
	if ENDED[t.state] then write(t) end
	fire("trip")
end

-- I stand where the portal goes: by the place's name, or on its map.
local function there()
	if W.SamePlace((W.DestHere()), trip.place) then return true end
	local p, map = W.ExactPlace(trip.place), (W.MyPosition())
	return type(p) == "table" and p.mapID ~= nil and p.mapID == map and map ~= trip.mapID
end

-- Out of the Mage's group again (Settings: leave after a paid ride), only if the trip put me there. Waits for combat to end.
function Mod.leave(t)
	if not t or not (W.db and W.db.autoLeave) or P.Active() or W.RideActive() or not W.InGroupWith(t.key) then return end
	if deal and deal.key == t.key then return W.After(3, function() Mod.leave(t) end) end
	if t.state == "failed" and (t.paid or 0) > 0 then return end -- (paid and let down: the gold can still be asked back)
	if W.InCombat() then return W.AfterCombat(function() Mod.leave(t) end) end
	W.LeaveGroup()
end

-- Books a Mage's portal. Returns the trip, or nil and why.
function P.Book(key, place, price)
	local m = mages[key]
	if P.Active() or W.RideActive() then return nil, "active" end
	if not m or now() - m.at > TTL then return nil, "gone" end
	if W.BookPause(key) > 0 then return nil, "soon" end
	if price and m.price > price then return nil, "price" end
	if W.net and W.net.cantSend then return nil, "nonet" end
	if W.InGroup() and not W.InGroupWith(key) then return nil, "group" end
	if W.SamePlace((W.DestHere()), place) then return nil, "here" end
	trip = { id = W.NewRideId(), key = key, name = m.name, addr = m.addr, place = place, from = m.from, mapID = m.mapID,
		price = m.price, state = "requesting", at = now(), stateAt = now(), grouped = W.InGroup() }
	if not send(m.addr, "R", trip.id, BY_PLACE[place][1], m.price) then
		trip = nil
		return nil, "nonet"
	end
	fire("trip")
	return trip
end

-- "/w Selwyn-Frost WTB portal to Darnassus for 80s": sent by the rider's own click.
function P.RequestMacro(key, place)
	local m = mages[key]
	if not m then return nil end
	return W.WhisperMacro(W.MacroName(m.name), "WTB portal to " .. place .. " for " .. W.Money(m.price))
end

-- The portal closed before I was through: the same Mage is asked once more.
function P.Again()
	if not trip or trip.state ~= "ingroup" or not trip.missed or trip.asked then return false end
	trip.asked = send(trip.addr, "G", trip.id) and true or nil
	fire("trip")
	return trip.asked == true
end

function P.Cancel()
	if not P.Active() then return false end
	send(trip.addr, "C", trip.id)
	W.NoteOff(trip.key)
	setTrip("cancelled")
	return true
end

function P.Clear()
	if P.Active() then P.Cancel() end
	trip = nil
	fire("trip")
end

local function tripTick(t)
	if not trip or ENDED[trip.state] then return end
	local age = t - trip.stateAt
	local with = W.InGroupWith(trip.key)
	if trip.state ~= "requesting" and there() and not W.SamePlace(trip.from, trip.place) then
		send(trip.addr, "L", trip.id)
		return setTrip("done")
	end
	if trip.state == "requesting" then
		if age > WAIT then
			send(trip.addr, "C", trip.id)
			return setTrip("timeout")
		end
	elseif trip.state == "accepted" then
		if with then return setTrip("ingroup") end
		if age > GROUP_WAIT then return setTrip("failed") end
	elseif trip.state == "ingroup" then
		if not with and not settling() then return setTrip("failed", W.InGroup() and "gone" or "out") end
		if t - (trip.paidAt or trip.at) > TRIP_MAX then return setTrip("failed", "late") end
	elseif trip.state == "portal" and t >= (trip.upTill or 0) then -- gone, and I am still here
		if not with then return setTrip("failed", W.InGroup() and "gone" or "out") end
		trip.missed, trip.asked, trip.upTill = true, nil, nil
		if trip.paidAt then trip.paidAt = t end
		setTrip("ingroup")
	end
	local here = W.SamePlace((W.DestHere()), trip.from)
	if here ~= trip.here then
		trip.here = here
		fire("trip")
	end
end

---------------------------------------------------------------------------
-- The Mage: open, riders, the portal
---------------------------------------------------------------------------

local open, nextAt, answeredAt = false, nil, nil
local quiet           -- why nothing is offered although I am open: "rune", "group", "away"
local riders = {}     -- in the order they booked
local gone = {}       -- riders off the list lately: { ..., off, owe = true when I took them off and have their gold }
local standing = {}   -- [city letter] = { till, map }: my portals that are up
local casting         -- { spell, till }: a portal I am casting

function P.IsMage()
	local _, class = call(UnitClass, "player")
	return W.Plain(class) == "MAGE"
end

local function spellKnown(id)
	local v = call(IsPlayerSpell, id)
	if v == nil and type(C_SpellBook) == "table" then v = call(C_SpellBook.IsSpellKnown, id) end
	if v == nil then v = call(IsSpellKnown, id) end
	return W.Plain(v) == true
end

-- The cities this Mage has the portal for.
function P.Known()
	local out = {}
	if not P.IsMage() then return out end
	for _, c in ipairs(P.CITIES) do if spellKnown(c[3]) then out[#out + 1] = c end end
	return out
end

local function char()
	local c = W.Char()
	if type(c.portOff) ~= "table" then c.portOff = {} end
	return c
end

-- The cities on offer (every known one unless switched off).
function P.Cities()
	local out, off = {}, char().portOff
	for _, c in ipairs(P.Known()) do if not off[c[1]] then out[#out + 1] = c end end
	return out
end

function P.CityOn(letter) return not char().portOff[letter] end
function P.ToggleCity(letter)
	local off = char().portOff
	off[letter] = not off[letter] or nil
	nextAt = nil
	fire("open")
end

function P.Price() return math.max(W.MIN_PRICE, W.Int(char().portPrice) or W.DEFAULT_PRICE) end
function P.SetPrice(v)
	char().portPrice = math.max(W.MIN_PRICE, math.min(99999999, math.floor(tonumber(v) or 0)))
	nextAt = nil
	fire("open")
	return char().portPrice
end

function P.IsOpen() return open end
function P.CityOfSpell(spell) return BY_SPELL[W.Num(spell) or 0] end

-- In a group where I cannot invite.
local lostLead
local function follows()
	local no = W.InGroup() and not settling() and W.Plain(call(UnitIsGroupLeader, "player")) ~= true
		and not (W.Plain(call(IsInRaid)) == true and W.Plain(call(UnitIsGroupAssistant, "player")) == true)
	lostLead = no and (lostLead or now()) or nil
	return no and now() - lostLead >= 2 -- (a group that just forms has no leader yet)
end

-- Open, but nobody can book: no Rune of Portals, in a group I do not lead, or away (Settings: Pause when AFK).
function P.Paused()
	if P.Runes() == 0 then return "rune" end
	if follows() then return "group" end
	local DR = W.Drive
	if type(DR) == "table" and type(DR.Opt) == "function" and DR.Opt("autoPause") == false then return nil end
	return W.Plain(call(UnitIsAFK, "player")) == true and "away" or nil
end

local function offer(on)
	local letters = {}
	for _, c in ipairs(P.Cities()) do letters[#letters + 1] = c[1] end
	if on and #letters == 0 then return false end
	local here = W.DestHere()
	local mapID = W.MyPosition()
	return W.SendChannel("HP", PROTO, "B", on and "1" or "0", W.Faction(), P.Price(), table.concat(letters), here, mapID or "",
		W.RealmClaimTag and W.RealmClaimTag() or "")
end

function P.Open(on)
	on = on and true or false
	if on == open then return true end
	if on and #P.Cities() == 0 then return false, "none" end
	open, nextAt, quiet = on, nil, on and P.Paused() or nil
	if not on then
		offer(false)
		for i = #riders, 1, -1 do
			if riders[i].state == "asking" then
				send(riders[i].addr, "N", riders[i].id, "closed")
				table.remove(riders, i)
			end
		end
	end
	fire("open")
	return true
end

function P.Riders() return riders end
local function rider(key, id)
	for i, r in ipairs(riders) do if r.key == key and (id == nil or r.id == id) then return r, i end end
end

local function autoAccept()
	local DR = W.Drive
	return type(DR) ~= "table" or type(DR.Opt) ~= "function" or DR.Opt("autoAccept") ~= false
end

local function setRider(r, state)
	if r.state == state then return end
	r.state, r.stateAt = state, now()
	fire("riders")
end

-- What a rider still has to pay.
function P.Owed(r) return r.paid and 0 or math.max(0, r.price - (r.got or 0)) end

local function mapOf(unit) return type(C_Map) == "table" and W.Num(call(C_Map.GetBestMapForUnit, unit)) or nil end
local function unitOf(key)
	for i = 1, 44 do
		local unit = i <= 4 and "party" .. i or "raid" .. i - 4
		local name = W.UnitName(unit)
		if name and W.Key(name) == key then return unit end
	end
end
-- The map a rider is on, when it is another one than mine (or than `map`) and they are not beside me; else nil.
local function elsewhere(r, map)
	local unit = unitOf(r.key)
	if not unit or W.Beside(unit) then return nil end
	local at = mapOf(unit)
	map = map or mapOf("player")
	return at and map and at ~= map and at or nil
end
function P.Away(r)
	local at = elsewhere(r)
	local info = at and call(C_Map.GetMapInfo, at)
	return at and (type(info) == "table" and W.Str(info.name) or "?") or nil
end

function P.Offline(r)
	local unit = unitOf(r.key)
	return unit ~= nil and W.Plain(call(UnitIsConnected, unit)) == false
end

-- Seconds a portal of mine to this city still stands, or nil.
function P.Standing(city)
	local s = standing[city[1]]
	local left = s and s.till - now()
	if left and left > 0 then return left end
end
-- The spell of a portal I am casting now.
function P.Casting() return casting and casting.till > now() and casting.spell or nil end

-- A portal to where they want to go is up: they can take it.
local function takeIt(r)
	local left = P.Standing(r.city)
	if not left or left < 4 or r.state ~= "ingroup" or not r.paid or P.Offline(r) or elsewhere(r, standing[r.city[1]].map) then return end
	send(r.addr, "O", r.id, math.floor(left))
	r.map, r.upTill, r.told = standing[r.city[1]].map, standing[r.city[1]].till, nil
	setRider(r, "sent")
end

-- What a rider paid, in Trips. Who went through a portal of mine without paying is written down too.
local function writeRider(r)
	local got = r.got or 0
	local e = P.Note(r, r.city[2], r.name, got, nil, r.through)
	if not e then return end
	e.unpaid = got < r.price and r.price or nil
	e.ended = r.off and not r.through or nil
end

-- An unpaid rider went through a portal of mine: it stands, or did a moment ago.
local function slipped(r)
	local s = standing[r.city[1]]
	return not r.paid and s ~= nil and s.till > now() - 15
end

-- Off the list. owe: it was me who took them off, and what they paid is theirs.
local function forget(i, owe)
	local r = table.remove(riders, i)
	r.off = now()
	r.through = r.through or r.paid and (r.state == "sent" or r.state == "gone") or nil
	r.owe = owe and not r.through or nil
	if r.through or (r.got or 0) > 0 then writeRider(r) end
	gone[#gone + 1] = r
	while #gone > 10 do table.remove(gone, 1) end
	fire("riders")
	return r
end

-- Whom I still owe gold, for ten minutes: { key, name, got, ... }
function P.Debts()
	local out = {}
	for _, r in ipairs(gone) do if r.owe and (r.got or 0) > 0 and now() - r.off < OWE then out[#out + 1] = r end end
	return out
end

function P.Accept(r)
	if not rider(r.key) or r.state ~= "asking" then return false end
	send(r.addr, "A", r.id)
	setRider(r, W.InGroupWith(r.key) and "ingroup" or "invited")
	if r.state == "invited" then W.Invite(r.name) end
	return true
end

function P.Remove(r, why)
	local _, i = rider(r.key)
	if not i then return end
	forget(i, true)
	if r.state == "asking" then send(r.addr, "N", r.id, (why == "declined" or why == "group") and why or "closed")
	elseif r.state ~= "sent" and r.state ~= "gone" then send(r.addr, "C", r.id, why or "closed") end
end
function P.Decline(r) P.Remove(r, "declined") end

-- What a Mage earned, for Trips: { at, place (nil: food), name, copper, kind (nil: portal), unpaid = the price when it was not
-- all paid, ended = true when it was paid but never came }, the last 200. Returns the entry.
function P.Log(city, name, copper, kind)
	local db = W.db or W.InitDB()
	if type(db.portalLog) ~= "table" then db.portalLog = {} end
	local log = db.portalLog
	local e = { time(), city, name, copper, kind }
	log[#log + 1] = e
	while #log > 200 do table.remove(log, 1) end
	return e
end

function P.MarkPaid(r)
	if r.paid then return end
	r.paid = true
	if (r.got or 0) == 0 then r.got = r.price end
	send(r.addr, "P", r.id)
	writeRider(r)
	fire("riders")
	takeIt(r)
end

local function heardBook(f, key, name, addr)
	local id, city, price = f[3], BY_LETTER[f[4] or ""], copper(f[5])
	if not idOk(id) or not city or not price then return end
	if W.IsBlocked and W.Drive and W.Drive.BlockEntry and W.Drive.BlockEntry(key) then return send(addr, "N", id, "closed") end
	local old = rider(key)
	if old then
		if old.id == id then return end
		if old.state ~= "asking" then return send(addr, "N", id, "busy") end
		P.Remove(old)
	end
	local offered = false
	for _, c in ipairs(P.Cities()) do if c == city then offered = true end end
	local why = P.Paused()
	if why == "group" and W.InGroupWith(key) then why = nil end
	if not open or not offered or why then return send(addr, "N", id, open and offered and why ~= "away" and why or "closed") end
	if price < P.Price() then return send(addr, "N", id, "price") end
	if #riders >= MAX_RIDERS then return send(addr, "N", id, "full") end
	local r = { key = key, name = name, addr = addr, id = id, city = city, price = price, state = "asking", at = now(), stateAt = now() }
	riders[#riders + 1] = r
	W.Sound("ping")
	fire("riders")
	if autoAccept() then P.Accept(r) end
end

-- The first of them in the group, those near me before those who are in another zone.
local function first(paid)
	local away
	for _, r in ipairs(riders) do
		if r.state == "ingroup" and (r.paid == true) == paid and not P.Offline(r) then
			if not elsewhere(r) then return r end
			away = away or r
		end
	end
	return away
end
-- The rider the big button works for: first booked, first served, of those who are in the group and have paid.
function P.Next() return first(true) end
-- The first one still to pay.
function P.Unpaid() return first(false) end
-- Who in the group booked this city and has not paid: the portal takes them too.
function P.Owing(city)
	for _, r in ipairs(riders) do if r.city == city and r.state == "ingroup" and not r.paid and not P.Offline(r) and not elsewhere(r) then return r end end
end

function P.PortalSpell(city)
	if type(C_Spell) == "table" and C_Spell.GetSpellName then return str(call(C_Spell.GetSpellName, city[3])) end
	return str(call(GetSpellInfo, city[3]))
end

function P.Runes()
	if type(C_Item) == "table" and C_Item.GetItemCount then return W.Num(call(C_Item.GetItemCount, RUNE)) or 0 end
	return W.Num(call(GetItemCount, RUNE)) or 0
end

-- Seconds until the portal spell may be cast again (0: now).
function P.Cooldown(city)
	local start, length
	if type(C_Spell) == "table" and C_Spell.GetSpellCooldown then
		local info = W.Plain(call(C_Spell.GetSpellCooldown, city[3]))
		if type(info) == "table" then start, length = W.Num(info.startTime), W.Num(info.duration) end
	else
		start, length = call(GetSpellCooldown, city[3])
		start, length = W.Num(start), W.Num(length)
	end
	if not start or not length or start <= 0 or length <= 1.5 then return 0 end
	return math.max(0, start + length - now())
end

local function mageTick(t)
	if open and #P.Cities() == 0 and not settling() then P.Open(false) end
	local why = open and P.Paused() or nil
	if why ~= quiet then
		if why and not quiet then offer(false) end
		quiet, nextAt = why, nil
		fire("open")
	end
	if open and not quiet and (not nextAt or t >= nextAt) then nextAt = t + (offer(true) and EVERY or settling() and 2 or 12) end
	local stuck = #riders > 0 and P.Paused() or nil
	for i = #riders, 1, -1 do
		local r = riders[i]
		local age, with = t - r.stateAt, W.InGroupWith(r.key)
		if r.state == "invited" and with then setRider(r, "ingroup")
		elseif (r.state == "asking" and age > WAIT) or (r.state == "invited" and age > GROUP_WAIT) then P.Remove(r)
		elseif stuck == "group" and not with and (r.state == "asking" or r.state == "invited") then P.Remove(r, "group")
		elseif r.state == "ingroup" and not with then
			if not settling() then
				forget(i)
				if r.paid then W.Fire("PORTS", "left", r) end
			end
		elseif r.state == "ingroup" and not r.paid then
			local unit, to = unitOf(r.key), W.ExactPlace(r.city[2])
			if slipped(r) and unit and type(to) == "table" and to.mapID and mapOf(unit) == to.mapID and not W.Beside(unit) then
				r.through = true
				setRider(r, "gone")
			elseif age > UNPAID and (r.got or 0) == 0 and not (deal and deal.key == r.key) then
				P.Remove(r, "late")
				W.Fire("PORTS", "late", r)
			end
		elseif r.state == "ingroup" then
			takeIt(r)
			local wait = r.state == "ingroup" and stuck == "rune" and "rune" or nil
			if r.told ~= wait then
				r.told = wait
				send(r.addr, "W", r.id, wait or "")
			end
		elseif r.state == "sent" then
			if not with and not settling() or elsewhere(r, r.map) then setRider(r, "gone") -- through it
			elseif t >= (r.upTill or 0) then -- it closed and they are still here
				setRider(r, "ingroup")
				W.Fire("PORTS", "missed", r)
			end
		elseif r.state == "gone" and age > 5 then forget(i) end
	end
end

for _, ev in ipairs({ "START", "STOP", "INTERRUPTED" }) do
	W.On("UNIT_SPELLCAST_" .. ev, function(unit, _, spell)
		spell = W.Num(spell) or 0
		if W.Plain(unit) ~= "player" or not BY_SPELL[spell] then return end
		casting = ev == "START" and { spell = spell, till = now() + 11 } or nil
		fire("riders")
	end)
end

W.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
	if W.Plain(unit) ~= "player" then return end
	local city = BY_SPELL[W.Num(spell) or 0]
	if not city then return end
	casting, standing[city[1]] = nil, { till = now() + STANDS, map = mapOf("player") }
	for _, r in ipairs(riders) do if r.city == city then takeIt(r) end end
	fire("riders")
end)

---------------------------------------------------------------------------
-- The trade: whose gold went where. Read only, nothing is put in or accepted here.
---------------------------------------------------------------------------

local function partner()
	local name = W.UnitName("npc")
	return name and W.Key(name) or nil
end
local function readDeal()
	if not deal then return end
	deal.key = deal.key or partner()
	deal.gave = W.Num(call(GetPlayerTradeMoney)) or deal.gave
	deal.got = W.Num(call(GetTargetTradeMoney)) or deal.got
end
W.On("TRADE_SHOW", function() deal = { key = partner(), gave = 0, got = 0 } end)
W.On("TRADE_MONEY_CHANGED", readDeal)
W.On("PLAYER_TRADE_MONEY", readDeal) -- (what I typed myself)
W.On("TRADE_PLAYER_ITEM_CHANGED", readDeal)
W.On("TRADE_ACCEPT_UPDATE", readDeal)
-- The copper in the open trade with this player: theirs less mine; nil when there is none.
function P.Deal(key) return deal and deal.key == key and deal.got - deal.gave or nil end

-- What of the trade that just ended with this player was for a portal. With a food order between us as well, only what the
-- portal still costs: the rest is for the food. Once a trip is over: no more than was missing, and no more back than was paid.
local took = {}
function P.Took(key) return took.key == key and now() - took.at < 2 and took.copper or 0 end
local function share(key, net, price, had, over)
	local E = W.Eats
	local owed = math.max(0, price - had)
	if net > 0 and (over == "done" or type(E) == "table" and type(E.OrderWith) == "function" and (E.OrderWith(key) or E.LateWith(key) and E.Owed(E.LateWith(key)) > 0)) then net = math.min(net, owed) end
	if over and net < 0 then net = math.max(net, -had) end
	took = { key = key, at = now(), copper = net }
	return net
end
-- a trade after the end: for a while, longer when gold goes back; never when something new between the two waits for it
local function still(endedAt, back) return now() - (endedAt or 0) < (back and OWE or LATE) end
local function lateTrip(key, net)
	if last and last ~= (P.Active() and trip or nil) and last.key == key and still(last.stateAt, net < 0) and (net < 0 and (last.paid or 0) > 0 or net > 0 and not P.Active()) then return last end
end
local function lateRider(key, net)
	for i = #gone, 1, -1 do
		local r = gone[i]
		if r.key == key and still(r.off, net > 0) and (net < 0 or (r.got or 0) > 0) then return r end
	end
end
W.On("UI_INFO_MESSAGE", function(_, text)
	if not deal or W.Str(text) ~= rawget(_G, "ERR_TRADE_COMPLETE") then return end
	local d = deal
	deal = nil
	if not d.key then return end
	local net = d.gave - d.got -- (change that was handed back is not paid)
	if net == 0 then return end
	local mine = trip and trip.key == d.key and P.Active() and not (net < 0 and (trip.paid or 0) == 0) and trip or lateTrip(d.key, net)
	if mine then
		local had = mine.paid or 0
		local n = share(d.key, net, mine.price, had, ENDED[mine.state] and mine.state)
		mine.gave = (mine.gave or mine.byMage and had or 0) + n
		if n < 0 then mine.byMage = nil end
		if n ~= 0 then countPaid(mine) end
	end
	local r = rider(d.key)
	if r and (r.state == "asking" or net > 0 and (r.got or 0) == 0) then r = nil end
	r = r or lateRider(d.key, net)
	if not r then return end
	local had = r.got or 0
	r.got = math.max(0, had + share(d.key, -net, r.price, had, r.off and (r.through and "done" or "failed")))
	if r.off then
		if r.got ~= had then writeRider(r) end
		if had == 0 and not r.through then r.owe = true end
	elseif r.paid then
		writeRider(r)
		if r.got < r.price and r.state == "ingroup" then r.paid = nil end -- (given back)
	elseif r.got >= r.price then return P.MarkPaid(r) end
	fire("riders")
end)
W.On("TRADE_CLOSED", function() local d = deal W.After(3, function() if deal == d then deal = nil end end) end)

---------------------------------------------------------------------------
-- What comes in
---------------------------------------------------------------------------

function Mod.heard(addr, name, key, f, chan)
	if f[1] ~= PROTO or not key or key == W.myKey then return end
	local sub = f[2]
	if sub == "B" then return heardOffer(f, key, name, addr) end
	if sub == "Q" then
		local t = now()
		if open and not quiet and f[3] == W.Faction() and not (answeredAt and t - answeredAt < ANSWER_GAP) then
			answeredAt = t
			nextAt = t + math.random() * 2
		end
		return
	end
	if chan ~= "WHISPER" then return end -- the rest is between two players
	local id = f[3]
	if sub == "R" then return heardBook(f, key, name, addr) end
	if trip and trip.key == key and trip.id == id and P.Active() then
		if sub == "A" and trip.state == "requesting" then setTrip("accepted")
		elseif sub == "N" then setTrip("declined", str(f[4]))
		elseif sub == "C" then setTrip("failed", str(f[4]))
		elseif sub == "O" and trip.state ~= "requesting" then
			trip.upTill = now() + math.max(1, math.min(STANDS, W.Int(f[4]) or STANDS))
			trip.missed, trip.asked, trip.wait = nil, nil, nil
			if trip.state == "portal" then fire("trip") else setTrip("portal") end
		elseif sub == "P" then
			trip.byMage = true
			countPaid(trip)
		elseif sub == "W" then
			trip.wait = str(f[4])
			fire("trip")
		end
		return
	end
	local r, i = rider(key, id)
	if not r then return end
	if sub == "C" then
		forget(i)
	elseif sub == "L" then
		r.through = r.paid or slipped(r) or nil
		setRider(r, "gone")
	elseif sub == "G" and r.paid and (r.state == "sent" or r.state == "ingroup") then
		setRider(r, "ingroup")
		takeIt(r)
		W.Fire("PORTS", "again", r)
	end
end
W.NetKind("HP", { channel = true, whisperToo = true }, function(...) return Mod.heard(...) end)

function Mod.tick()
	local t = now()
	tripTick(t)
	mageTick(t)
	for key, m in pairs(mages) do if t - m.at > TTL then drop(key) end end
end

-- A /reload keeps the Mage open with their riders, and the rider's trip. Times are saved as ages.
local FIELDS = { "key", "name", "addr", "id", "price", "state", "place", "from", "mapID", "map", "paid", "got", "gave", "logAt", "byMage", "grouped", "missed",
	"through", "owe", "wait", "told" }
local TIMES = { "at", "stateAt", "upTill", "paidAt", "off" }
local function pack(x)
	local out = { ages = {} }
	for _, k in ipairs(FIELDS) do
		local v = x[k]
		if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then out[k] = v end
	end
	for _, k in ipairs(TIMES) do if x[k] then out.ages[k] = now() - x[k] end end
	out.city = x.city and x.city[1] or nil
	return out
end
local function unpackOne(s, gap)
	if type(s) ~= "table" or type(s.ages) ~= "table" or type(s.key) ~= "string" or type(s.name) ~= "string" or type(s.addr) ~= "string"
		or not idOk(s.id) or not copper(s.price) or type(s.state) ~= "string" then return nil end
	local out = {}
	for _, k in ipairs(FIELDS) do out[k] = s[k] end
	for _, k in ipairs(TIMES) do if type(s.ages[k]) == "number" then out[k] = now() - s.ages[k] - gap end end
	out.at, out.stateAt = out.at or now(), out.stateAt or now()
	out.city = BY_LETTER[s.city or ""]
	return out
end
W.On("PLAYER_LOGOUT", function()
	local list = {}
	for _, r in ipairs(riders) do list[#list + 1] = pack(r) end
	local mine = trip and P.Active() and pack(trip) or nil
	local owed = {}
	for _, r in ipairs(P.Debts()) do owed[#owed + 1] = pack(r) end
	W.Char().portSave = (open or #list > 0 or mine or #owed > 0) and { at = time(), open = open, riders = list, trip = mine, owed = owed } or nil
end)
local function restore()
	local c = W.Char()
	local s = c.portSave
	c.portSave = nil
	if type(s) ~= "table" or type(s.at) ~= "number" or time() < s.at or time() - s.at > SAVED then return end
	loadedAt = now()
	local gap = time() - s.at
	for _, x in ipairs(P.IsMage() and type(s.riders) == "table" and s.riders or {}) do
		local r = unpackOne(x, gap)
		if r and r.city and #riders < MAX_RIDERS then riders[#riders + 1] = r end
	end
	for _, x in ipairs(P.IsMage() and type(s.owed) == "table" and s.owed or {}) do
		local r = unpackOne(x, gap)
		if r and r.city and r.off then gone[#gone + 1] = r end
	end
	open = P.IsMage() and s.open == true
	local t = unpackOne(s.trip, gap)
	if t and BY_PLACE[t.place or ""] and not ENDED[t.state] then trip = t end
end

W.OnLogin(function()
	W.Safe("ports saved", restore)
	W.Every(1, function() W.Safe("ports", Mod.tick) end)
end)

-- The trip's group invite is accepted as a Warlock's is (Settings: Join my driver's group).
W.On("PARTY_INVITE_REQUEST", function(inviter)
	if not trip or trip.state ~= "accepted" or W.Key(W.Str(inviter) or "") ~= trip.key then return end
	fire("trip")
	if W.db and W.db.autoAccept ~= false then W.AcceptInvite() end
end)
