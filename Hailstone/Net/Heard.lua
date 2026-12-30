-- Module: Net.Heard
-- Purpose: Sellers heard in public chat, by me or by another player with Hailstone (setting heardSellers, "Show offers from chat"):
--   a short-lived list in memory for Travel's "From chat" rows. Not drivers: nothing here reaches W.drivers, a count or a ride record.
-- API: W.Heard (On, List, Line, Whisper, CapLeft, Whispered, WasWhispered, Hide, Clear, Card, SayThanks, CardDone, DropCard, THANKS),
--   NETK.{HEARD_TTL, HEARD_MAX, HEARD_WHISPER_GAP, HEARD_WHISPER_CAP, HEARD_LINE_MAX, HEARD_READ_RATE, THANKS_TTL, THANKS_LAND,
--   THANKS_MAX, HEARD_INVITE_FOR}, NETK.OFFER_{AGAIN, GAP, QUEUE, OLD, BEHIND}
-- Internals: (none)
-- Uses: Net.Base, Net.Beacons, Net.Rides
-- Wire: kind "HO", unknown to Wuber (which drops it), on the channel only: o1~<H|A>~<seller>~<place>~<copper, or empty>~<s since heard>
-- Later: Drive.Careful (DR.SellerLine at run time, through W.Drive, with a nil check), Drive.Book (DR.HasWuber), Drive.Chat
--   (DR.ChatMode, DR.ChatBox), Drive.Ready (DR.BlockEntry), Net.Discovery (goodName), Net.Who (W.SaysNo), the same way
-- Events: listens On CHAT_MSG_CHANNEL, On CHAT_MSG_SAY, On CHAT_MSG_YELL, On CHAT_MSG_WHISPER_INFORM, On CONFIRM_SUMMON,
--   On CHAT_MSG_WHISPER, On PARTY_INVITE_REQUEST (from the first whisper with acceptSeller on), On CANCEL_SUMMON, On ZONE_CHANGED, On ZONE_CHANGED_INDOORS, On ZONE_CHANGED_NEW_AREA, On PLAYER_ENTERING_WORLD,
--   On PLAYER_REGEN_DISABLED, On PLAYER_REGEN_ENABLED, Listen SETTINGS, Listen RIDE, login (hooks ConfirmSummon); fires HEARD, HEARD_THANKS
-- Standalone: no
-- Test: tests/heard/e_selling_words_test.lua, tests/stories/chat_offers_test.lua, tests/interop/wuber_test.lua
-- From: new in Wuber 2.4.7
--
-- What it keeps: one row per sender { key, name, place, price, at, where, text }, newest first, at most NETK.HEARD_MAX, each for
-- NETK.HEARD_TTL seconds after the sender's last line. The rows live in this file's own tables: never in W.db,
-- gone at a /reload or logout. "Hide" is the same (this session only), and so is a seller who answered a whisper with a no.
-- What it sends: HO, the offers I heard myself, for riders who are elsewhere: who, where to, how much, how long ago; never a word of
-- the line itself, never what came in from others. Many hear the same line: each waits 2 to 20 s and stays silent when somebody has
-- told it. NETK.OFFER_*: the same seller and place again after AGAIN s, one message in GAP s, QUEUE waiting, none older than OLD s,
-- none in combat or an instance; two of the four side messages a minute stay free for the rest (Net.ChannelSlots K.SIDE_KEPT).
-- What it believes (the sellers never signed up, and anybody can say anything): every field is checked; one player stands behind
-- NETK.OFFER_BEHIND sellers at most; the first word about a seller holds until the same player says a newer one or two players agree
-- on another; my own ears win. What a cheat can still do: put up four names at a time that sell nothing, each for five minutes.
-- A whisper leaves only by the rider's own real click: W.Heard.Whisper(key) gives its words and the name, built from the name, the
-- place table and W.Money only; no character of the seller's text is in it. W.Heard.Whispered(key) books the click.
-- With the switch off no line is read at all; with it on a line is read only when it holds "sum" or "taxi", at most
-- NETK.HEARD_READ_RATE lines a second, and a line over NETK.HEARD_LINE_MAX bytes is not read.
--
-- "Say thanks" (setting thankSellers, on by default): a seller the rider whispered from here, who is not on Wuber, summoned them.
-- The whisper is remembered NETK.THANKS_TTL seconds, in memory (a /reload forgets it). The card is made only when all of it is
-- true: no Wuber ride is on, the summon box named that seller or someone in the seller's group, the player accepted the box, and
-- now stands at the place the seller sold (W.DestHere, as a ride's arrival). UI.Rider.Done draws it on the Ride tab.
-- Wuber NEVER sends this thank you: Blizzard's add-on policy does not let an add-on advertise or bother other players. The button
-- puts Heard.THANKS in the player's own chat box (DR.ChatBox); the player reads it and presses Enter, or does not.
-- "Accept the invite of a seller I whispered" (setting acceptSeller, OFF by default, apart from W.db.autoAccept): the group invite is
-- accepted for the rider, only from the player whispered from here in the last NETK.HEARD_INVITE_FOR seconds, once per whisper, never
-- in a group, with a Wuber ride or booking on, in combat, in an instance or while driving. Wuber cannot check a seller, so it is the
-- player's own choice. In memory only. Off, nothing waits and no invite event is listened to.
-- The one thing saved: W.db.sellersThanked[key] = time, for sellers already thanked or answered with Done, so nobody is asked
-- about twice (at most NETK.THANKS_MAX, the oldest goes first).

local _, W = ...
local Mod = W.Module("Net.Heard", { "Net.Base", "Net.Beacons", "Net.Rides" })
local BaseMod = W.Mod("Net.Base")
local NETK, address, isOurChannel, myKey, now = BaseMod.NETK, BaseMod.address, BaseMod.isOurChannel, BaseMod.myKey, BaseMod.now
local str = W.Str
local RidesMod = W.Mod("Net.Rides")

NETK.HEARD_TTL = 300
NETK.HEARD_MAX = 20
NETK.HEARD_WHISPER_GAP = 300
NETK.HEARD_WHISPER_CAP = 3
NETK.HEARD_LINE_MAX = 160
NETK.HEARD_READ_RATE = 5
NETK.THANKS_TTL = 1800 -- how long a whisper, and then the card, is remembered
NETK.THANKS_LAND = 120 -- from accepting the summon box to standing there (a long loading screen counts)
NETK.THANKS_MAX = 200
NETK.HEARD_INVITE_FOR = 300 -- an invite from the seller whispered this recently is accepted for the rider (once)
NETK.OFFER_AGAIN, NETK.OFFER_GAP, NETK.OFFER_QUEUE, NETK.OFFER_OLD, NETK.OFFER_BEHIND = 240, 15, 4, 90, 4

local Heard = {}
W.Heard = Heard

local rows = {}        -- newest first
local net = {}         -- what others heard: [seller's key] = { key, name, place, price, at, by, got, other = { by, place, price, got } }
local queue = {}       -- what I will tell: { key, due }
local hidden = {}      -- keys hidden this session
local whispered = {}   -- key -> time of the last click's whisper
local sentAt = {}      -- the times of the last whispers (for the cap)
local asked = {}       -- key -> { key, name, place, at }: the sellers whispered from here ("Say thanks")
local box = nil        -- the summon box that is up, or was just accepted: { by, seller, accepted }
local waiting = nil    -- key -> time of the whisper: the sellers whose invite is accepted (acceptSeller); nil while there is none
local listening = false -- the invite event is listened to
local waitInvite       -- (below)
local card = nil       -- the card: { key, name, place, zone, at, clicked }
local readSecond, readCount = -1, 0
local lastFire, firePending = -1000, false

function Heard.On()
	return type(W.db) == "table" and W.db.heardSellers == true
end

local function fire()
	local t = now()
	if t - lastFire >= 1 then
		lastFire = t
		W.Fire("HEARD")
	elseif not firePending and type(W.After) == "function" then
		firePending = true
		W.After(1, function()
			firePending = false
			lastFire = now()
			W.Fire("HEARD")
		end)
	end
end

local function prune()
	local t = now()
	local changed = false
	local function over(r) return t - r.at >= NETK.HEARD_TTL or W.drivers[r.key] or W.IsHidden(r.key) or hidden[r.key] end
	for i = #rows, 1, -1 do
		if over(rows[i]) then
			table.remove(rows, i)
			changed = true
		end
	end
	for key, r in pairs(net) do
		if over(r) then net[key], changed = nil, true end
	end
	return changed
end

-- My own row of this seller, else what others say
local function rowOf(key)
	for _, r in ipairs(rows) do if r.key == key then return r end end
	return net[key]
end

-- The rows now (newest first); the ones past their time, or whose sender became a Wuber driver, are dropped first.
function Heard.List()
	if not Heard.On() then return {} end
	prune()
	local out, more = {}, {}
	for i, r in ipairs(rows) do out[i] = r end
	for key, r in pairs(net) do if rowOf(key) == r then more[#more + 1] = r end end
	table.sort(more, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.key < b.key end)
	for _, r in ipairs(more) do if #out < NETK.HEARD_MAX then out[#out + 1] = r end end
	return out
end

function Heard.Clear()
	local had = #rows > 0 or next(net) ~= nil
	rows, net, queue = {}, {}, {}
	if had then fire() end
end

function Heard.Hide(key)
	if type(key) ~= "string" then return end
	hidden[key] = true
	if waiting then waiting[key] = nil end
	for i = #rows, 1, -1 do
		if rows[i].key == key then table.remove(rows, i) end
	end
	net[key] = nil
	fire()
end

---------------------------------------------------------------------------
-- HO: what one heard, for the others
---------------------------------------------------------------------------

local PROTO = "o1"
local told = {}        -- [seller's key > place] = when I told it
local lastTold = -1000
local lastFrom = {}    -- [player's key] = when an HO of theirs came
local armed = false

-- The sellers this player stands behind
local function behind(by)
	local n = 0
	for _, r in pairs(net) do if r.by == by then n = n + 1 end end
	return n
end

-- by says: this seller, this place, this price, heard at `at`. Returns true when the list says so now.
local function take(by, key, name, place, price, at)
	prune()
	local t, n = now(), net[key]
	if n and n.place == place and n.price == price then
		n.at, n.got = math.max(n.at, at), t
		return true
	end
	if n and n.by == by then
		if at <= n.at then return false end
	else
		if behind(by) >= NETK.OFFER_BEHIND then return false end
		local o = n and n.other
		if n and not (o and o.by ~= by and o.place == place and o.price == price and t - o.got < NETK.HEARD_TTL) then
			n.other = { by = by, place = place, price = price, got = t }
			return false
		end
	end
	net[key] = { key = key, name = name, place = place, price = price, at = at, by = by, got = t }
	local count, old = 0, nil
	for k, r in pairs(net) do
		count = count + 1
		if not old or r.at < net[old].at or r.at == net[old].at and k < old then old = k end
	end
	if count > NETK.HEARD_MAX then net[old] = nil end
	return true
end

-- Somebody told it a moment ago, or I did.
local function known(r)
	local t, n = now(), net[r.key]
	local at = told[r.key .. ">" .. r.place]
	return at ~= nil and t - at < NETK.OFFER_AGAIN
		or n ~= nil and n.place == r.place and n.price == r.price and t - n.got < NETK.OFFER_AGAIN and n.got - n.at <= NETK.OFFER_OLD
end

local function tell(r)
	local p, side = W.ExactPlace(r.place), W.Faction()
	local name = W.Mod("Net.Discovery").goodName(r.name)
	local n = net[r.key]
	if not p or not name or side ~= "H" and side ~= "A" or r.price and r.price < W.MIN_PRICE or W.PlaceUsable(p) == false
		or not (n and n.by == W.myKey) and behind(W.myKey) >= NETK.OFFER_BEHIND then return true end -- (nothing to tell)
	local t = now()
	if not W.SendChannel("HO", PROTO, side, name, p.name, r.price or "", math.floor(t - r.at)) then return false end
	for k, at in pairs(told) do if t - at >= NETK.OFFER_AGAIN then told[k] = nil end end
	lastTold, told[r.key .. ">" .. r.place] = t, t
	take(W.myKey, r.key, r.name, r.place, r.price, r.at)
	return true
end

local pump
local function arm(wait)
	if armed or #queue == 0 then return end
	local t, due = now(), math.huge
	for _, e in ipairs(queue) do due = math.min(due, e.due) end
	armed = true
	W.After(math.max(0.5, wait or 0, due - t, lastTold + NETK.OFFER_GAP - t), function() pump() end)
end

function pump()
	armed = false
	if not Heard.On() then queue = {} return end
	prune()
	local t = now()
	for i = #queue, 1, -1 do
		local r = rowOf(queue[i].key)
		if not r or r.by or t - r.at > NETK.OFFER_OLD or known(r) then table.remove(queue, i) end
	end
	if W.InCombat() or W.InInstance() then return arm(5) end
	if t - lastTold < NETK.OFFER_GAP then return arm() end
	for i, e in ipairs(queue) do
		if e.due <= t then
			if not tell(rowOf(e.key)) then return arm(5) end
			table.remove(queue, i)
			break
		end
	end
	arm()
end

-- I heard this one: the others hear of it, unless somebody else is quicker.
local function share(r)
	if known(r) then return end
	for _, e in ipairs(queue) do if e.key == r.key then return end end
	-- (most wait long and few are quick, so the first of fifty is alone too: about 3 messages a minute for 10 sellers, not 8)
	queue[#queue + 1] = { key = r.key, due = now() + 2 + 18 * math.max(0, 1 + math.log(1 - math.random()) / math.log(500)) }
	if #queue > NETK.OFFER_QUEUE then table.remove(queue, 1) end
	arm()
end

local function ignored(name)
	local F = rawget(_G, "C_FriendList")
	if type(F) ~= "table" or type(F.IsIgnored) ~= "function" then return false end
	local ok, yes = pcall(F.IsIgnored, name)
	return ok and W.Plain(yes) == true
end

function Mod.heard(_, _, key, f, chan)
	if chan ~= "CHANNEL" or f[1] ~= PROTO or not key or key == myKey() or not Heard.On() then return end
	local t, side = now(), W.Faction()
	if side ~= "H" and side ~= "A" or f[2] ~= side or W.HiddenByMe(key) or lastFrom[key] and t - lastFrom[key] < NETK.OFFER_GAP - 5 then return end
	for k, at in pairs(lastFrom) do if t - at > 60 then lastFrom[k] = nil end end
	lastFrom[key] = t
	local name = W.Mod("Net.Discovery").goodName(f[3])
	local seller, p = name and W.Key(name), W.ExactPlace(f[4])
	local price, age = W.Int(f[5]), W.Int(f[6])
	if not seller or name ~= f[3] or seller == key or seller == myKey() or not p or p.name ~= f[4] or W.PlaceUsable(p) == false then return end
	if f[5] ~= "" and not (price and price >= W.MIN_PRICE and price <= NETK.MAX_PRICE) or not age or age < 0 or age >= NETK.HEARD_TTL then return end
	local DR = W.Drive
	if W.drivers[seller] or W.IsHidden(seller) or hidden[seller] or DR and DR.BlockEntry and DR.BlockEntry(seller) or ignored(name) then return end
	if take(key, seller, name, p.name, price, t - age) then fire() end
end

-- A public line. Returns the row it made or refreshed, or nil.
function Heard.Line(text, sender, guid, chanName, chanBase)
	if not Heard.On() then return nil end
	text = str(text)
	if not text or #text > NETK.HEARD_LINE_MAX then return nil end
	local low = text:lower()
	-- (#337) "tp" as a whole word reads like "summon" ("WTS tp to Undercity"), never inside "http" or "setup"
	if not (low:find("sum", 1, true) or low:find("taxi", 1, true) or (" " .. low:gsub("[^%a%d']+", " ") .. " "):find(" tp ", 1, true)) then return nil end
	if W.DriverTag(low) then return nil end
	local DR = W.Drive
	if not (type(DR) == "table" and type(DR.SellerLine) == "function") then return nil end
	guid = str(guid)
	if not (guid and guid:find("^Player%-")) then return nil end
	if isOurChannel(chanName) or isOurChannel(chanBase) then return nil end
	local t = now()
	local second = math.floor(t)
	if second ~= readSecond then readSecond, readCount = second, 0 end
	if readCount >= NETK.HEARD_READ_RATE then return nil end
	readCount = readCount + 1
	local name = W.CleanName(address(sender))
	local key = name and W.Key(name)
	if not key or key == "?" or key == myKey() then return nil end
	if W.drivers[key] or W.IsHidden(key) or hidden[key] then return nil end
	local ok, place, price = pcall(DR.SellerLine, text)
	if not ok or type(place) ~= "string" then return nil end
	local row = { key = key, name = name, place = place, price = price, at = t,
		where = str(chanBase) or str(chanName) or "chat", text = W.Clean(W.Plain(text) or "", 120) }
	for i = #rows, 1, -1 do
		if rows[i].key == key then table.remove(rows, i) end
	end
	table.insert(rows, 1, row)
	while #rows > NETK.HEARD_MAX do table.remove(rows) end
	share(row)
	fire()
	return row
end

-- Seconds until the next whisper may go when HEARD_WHISPER_CAP went in the last minute; nil: one may go now.
function Heard.CapLeft()
	local t = now()
	local recent = {}
	for _, at in ipairs(sentAt) do
		if t - at < 60 then recent[#recent + 1] = at end
	end
	local frees = recent[#recent - NETK.HEARD_WHISPER_CAP + 1]
	return frees and 60 - (t - frees) or nil
end

-- The whisper a click may send for this seller: its words and the name to whisper, or nil and why ("gone", "gap", "cap", "off").
-- Nothing is booked here: the click's PostClick calls Heard.Whispered.
function Heard.Whisper(key)
	if not Heard.On() then return nil, "off" end
	prune()
	local row = rowOf(key)
	if not row then return nil, "gone" end
	local t = now()
	if whispered[key] and t - whispered[key] < NETK.HEARD_WHISPER_GAP then return nil, "gap" end
	if Heard.CapLeft() then return nil, "cap" end
	local to = W.MacroName(row.name)
	if not to then return nil, "gone" end
	local line = "WTB summon to " .. row.place
	if row.price then line = line .. " for " .. W.Money(row.price) end
	return line, to
end

-- The click's whisper went: book it (one per seller per HEARD_WHISPER_GAP, three in a minute).
function Heard.Whispered(key)
	local t = now()
	whispered[key] = t
	local r = rowOf(key)
	if r then asked[key] = { key = key, name = r.name, place = r.place, at = t } end
	if W.db.acceptSeller == true then waitInvite(key, t) end
	sentAt[#sentAt + 1] = t
	while #sentAt > 8 do table.remove(sentAt, 1) end
	fire()
end

-- Whether this seller was whispered lately (the row says so).
function Heard.WasWhispered(key)
	local at = whispered[key]
	return at ~= nil and now() - at < NETK.HEARD_WHISPER_GAP
end

W.On("CHAT_MSG_CHANNEL", function(text, sender, _, chanName, _, _, _, _, chanBase, _, _, guid)
	Heard.Line(text, sender, guid, chanName, chanBase)
end)
W.On("CHAT_MSG_SAY", function(text, sender, _, _, _, _, _, _, _, _, _, guid) Heard.Line(text, sender, guid, nil, "say") end)
W.On("CHAT_MSG_YELL", function(text, sender, _, _, _, _, _, _, _, _, _, guid) Heard.Line(text, sender, guid, nil, "yell") end)

-- A whispered seller's plain no: off my list.
W.On("CHAT_MSG_WHISPER", function(text, sender)
	local key = next(asked) and W.Key(W.CleanName(sender))
	local a = key and asked[key]
	if a and now() - a.at < NETK.THANKS_TTL and W.SaysNo(text) then Heard.Hide(key) end
end)

-- The switch went off: nothing stays in memory.
W.Listen("SETTINGS", function(key)
	if key == "heardSellers" and not Heard.On() then
		Heard.Clear()
		asked, box, waiting = {}, nil, nil
		Heard.DropCard()
	elseif key == "acceptSeller" and W.db.acceptSeller ~= true then
		waiting = nil
	elseif key == "hidden" and waiting then
		for k in pairs(waiting) do
			if W.HiddenByMe(k) then waiting[k] = nil end
		end
	end
end)

---------------------------------------------------------------------------
-- The whispered seller's group invite (setting acceptSeller, off by default)
---------------------------------------------------------------------------

-- The player drives: open, or closed with a rider still on the way (when in doubt: yes, and the invite is theirs to answer).
local function driving()
	local DR = W.Drive
	if type(DR) ~= "table" or type(DR.IsOpen) ~= "function" or type(DR.Busy) ~= "function" then return false end
	local okO, open = pcall(DR.IsOpen)
	local okB, busy = pcall(DR.Busy)
	return not (okO and okB) or open == true or busy == true
end

-- (Net.Rides' handler ran first: it has declined an invite the rider moved on from.)
local function invited(inviter)
	if not waiting then return end
	local key = W.Key(W.CleanName(inviter))
	local at = key and waiting[key]
	if not at then return end
	if W.db.acceptSeller ~= true or now() - at > NETK.HEARD_INVITE_FOR or W.HiddenByMe(key) then
		waiting[key] = nil
		return
	end
	if W.RideActive() or W.Booking.State().active or W.InCombat() or W.InInstance() or driving() then return end
	if RidesMod.acceptInvite() then waiting[key] = nil end
end

-- A whisper went with the setting on: this seller's next invite is accepted.
function waitInvite(key, t)
	waiting = waiting or {}
	waiting[key] = t
	if listening then return end
	listening = true
	W.On("PARTY_INVITE_REQUEST", invited)
end

---------------------------------------------------------------------------
-- "Say thanks": the seller's summon worked
---------------------------------------------------------------------------

-- The player's own words (they press Enter): a thank you, never an advert. English, as the request whisper above.
Heard.THANKS = "Thanks for the summon! I found you with the Hailstone addon."

local function changed() W.Fire("HEARD_THANKS") end

-- Whether Wuber knows this player as a user (when in doubt: yes, and no card).
local function onWuber(key, name)
	if W.HeardDriver(key) then return true end
	local DR = W.Drive
	if type(DR) ~= "table" or type(DR.HasWuber) ~= "function" then return false end
	local okH, why = pcall(DR.HasWuber, name)
	return not okH or why ~= nil
end

local function thanked()
	local t = type(W.db) == "table" and W.db.sellersThanked or nil
	return type(t) == "table" and t or {}
end

local function remember(key)
	if type(W.db) ~= "table" then return end
	local t = thanked()
	W.db.sellersThanked = t
	t[key] = time()
	local n, oldest = 0, nil
	for k, at in pairs(t) do
		n = n + 1
		if k ~= key and (not oldest or (tonumber(at) or 0) < (tonumber(t[oldest]) or 0)) then oldest = k end
	end
	if n > NETK.THANKS_MAX and oldest then t[oldest] = nil end
end

-- The whispered seller this summon is from: the caster, else the one whispered last who is in the caster's group (which is
-- ours: only a group member can summon). nil for anyone else, and for a caster who is a Wuber user: that is no seller's summon.
local function sellerOf(by)
	local t = now()
	for k, a in pairs(asked) do
		if t - a.at >= NETK.THANKS_TTL then asked[k] = nil end
	end
	if onWuber(by, by) then return nil end
	if asked[by] then return asked[by] end
	if not W.InGroupWith(by) then return nil end
	local best
	for k, a in pairs(asked) do
		if (not best or a.at > best.at) and W.InGroupWith(k) then best = a end
	end
	return best
end

-- The accepted summon has landed: the same sign as a ride's arrival (W.CheckArrival), we stand at the place.
local function landed()
	local b = box
	if not (b and b.accepted) then return end
	if now() - b.accepted > NETK.THANKS_LAND then
		box = nil
		return
	end
	local s = b.seller
	if not s or not W.HereIs(s.place) then return end
	box, asked[s.key] = nil, nil
	if thanked()[s.key] then return end
	card = { key = s.key, name = s.name, place = s.place, zone = W.ZoneHere(), at = now() }
	changed()
end

-- The player said yes to the box (Wuber's button or the game's own: both call ConfirmSummon).
local function accepted()
	if RidesMod.tookBox then RidesMod.tookBox() end -- (2.9.31) the ride's own summon
	if not box or box.accepted then return end
	box.accepted = now()
	W.After(2, landed)
	W.After(5, landed)
end

W.OnLogin(function()
	if type(hooksecurefunc) ~= "function" then return end
	local SI = rawget(_G, "C_SummonInfo")
	if type(SI) == "table" and type(SI.ConfirmSummon) == "function" then
		pcall(hooksecurefunc, SI, "ConfirmSummon", accepted)
	elseif type(rawget(_G, "ConfirmSummon")) == "function" then
		pcall(hooksecurefunc, "ConfirmSummon", accepted)
	end
end)

-- (Net.Rides' own handler ran first: a ride this summon belongs to is active by now)
W.On("CONFIRM_SUMMON", function()
	box = nil
	if W.RideActive() or next(asked) == nil then return end
	local b = {}
	box = b
	local function name(n)
		if box ~= b then return end
		b.by = RidesMod.askSummoner()
		if b.by then
			b.seller = sellerOf(b.by)
		elseif n < 5 then
			W.After(1, function() name(n + 1) end)
		end
	end
	name(0)
end)
W.On("CANCEL_SUMMON", function()
	if box and not box.accepted then box = nil end
end)

-- The card to show now, or nil: { key, name, place }.
function Heard.Card()
	local c = card
	if not c then return nil end
	if now() - c.at >= NETK.THANKS_TTL then
		card = nil
		return nil
	end
	if not Heard.On() or W.db.thankSellers == false or W.InCombat() or W.InInstance() then return nil end
	if thanked()[c.key] or W.HiddenByMe(c.key) or onWuber(c.key, c.name) then return nil end
	local DR = W.Drive
	if type(DR) ~= "table" or type(DR.ChatBox) ~= "function" or (type(DR.ChatMode) == "function" and DR.ChatMode() == "off") then return nil end
	if W.ZoneHere() ~= c.zone then return nil end -- ("You're here" must be true)
	return c
end

-- The button: the words go into the player's chat box. Nothing is sent here.
function Heard.SayThanks()
	local c = Heard.Card()
	local to = c and W.MacroName(c.name)
	if not to then return false end
	c.clicked = true
	return W.Drive.ChatBox(W.WhisperMacro(to, Heard.THANKS))
end

-- Done, or thanked: never asked about this seller again.
function Heard.CardDone()
	if not card then return end
	remember(card.key)
	card = nil
	changed()
end

-- The player went somewhere else in the window, or a Wuber ride began: the card is put away, nothing is saved.
function Heard.DropCard()
	if not card then return end
	card = nil
	changed()
end

-- The player's own whisper to the seller went out after the button: thanked.
W.On("CHAT_MSG_WHISPER_INFORM", function(_, target)
	if card and card.clicked and W.Key(W.CleanName(target)) == card.key then Heard.CardDone() end
end)

local function look()
	landed()
	if card then changed() end
end
for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
	"PLAYER_REGEN_ENABLED" }) do
	W.On(ev, look)
end
-- a real Wuber ride always wins: over the summon under way and over the card
W.Listen("RIDE", function()
	if not W.RideActive() then return end
	box = nil
	Heard.DropCard()
end)
