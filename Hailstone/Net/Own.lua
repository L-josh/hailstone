-- Module: Net.Own
-- Purpose: Hailstone's own hidden channel (HailRideH, HailRideA), beside Wuber's. Everybody with Hailstone is in it. Wuber's
--   channels stay the work of Net.Channels, Net.ChannelSlots and the rest, untouched; this file never sends there.
--   What goes where: a Warlock's listing and its end (D, X) and everything else Wuber understands goes on both; what only
--   Hailstone understands (W.HAIL_KINDS: portals, calls, clickers' jobs, votes, offers heard in chat) goes on ours alone.
--   Everybody stays in it, window open or shut: a Warlock with the window shut hears a rider's request.
--   Dropping Wuber: W.WUBER_ON = false (Core/Base.lua). Wuber's channels are left then; nothing changes here.
--   Its messages have a prefix of their own (W.OWN_PREFIX), so Wuber may change its own as it likes.
--   A name the game refuses, or somebody locked, is passed over for K.REFUSED s and the next of K.NAMES is joined.
-- API: (none)
-- Internals: isName, is, Name, Index, check, queue, throttled, refused, twice, asked, only, answered, othersListed, stats, K
-- Uses: Net.Base
-- Later: Net.Channels (the words, the limit), Net.Transport (sendOwn), Net.Beacons (dOwn, qArgs, heardWhisperPing)
-- Events: listens none (Net.Inbox tells it); W.OnLogin
-- Test: tests/net/own_channel_test.lua, tests/stories/own_channel_test.lua
-- From: new in Hailstone; the idea of a channel of one's own beside Wuber's is Wyft's (GPL-3.0)
--
local _, W = ...
local Mod = W.Module("Net.Own", { "Net.Base" })
local BaseMod = W.Mod("Net.Base")
local now, str, num = BaseMod.now, W.Str, W.Num

local K = {
	WORD = "Hail",       -- the names: WORD, a word of the walk, the faction's letter
	NAMES = 3,           -- so many words of the walk, in its order
	EVERY = 5,           -- s between two looks at the channel
	WUBER_FIRST = 20,    -- s the join waits for Wuber's channel, so that one keeps its number
	JOIN_GAP = 10, JOIN_SLOW = 60, -- s between two joins; after two that did not take
	SPARE = 1,           -- chat slots left free for Wuber's names
	REFUSED = 1800,      -- s a name that refused her is passed over
	BURST = 5, RATE = 1, -- messages at once, and a second after that
	SIDE_MAX = 12, SIDE_WINDOW = 60, -- messages other than D and X that go in so many s
	ASK_GAP = 60,        -- s between two questions
	ANSWERS = 6,         -- about so many Warlocks answer a question
	AGAIN = 10,          -- s after a listing the game threw away until it goes again
	ELSE = 660,          -- s a Warlock heard on Wuber's channel, or who answered there, counts there (Net.ChannelScale K.TTL)
	TWICE = 30,          -- s in which the same words on the other channel count as one message
}
Mod.K = K

local refusedAt = {}     -- [lower name] = when it last refused her
local tryAt, fails, readyAt = -1e9, 0, nil
local inName             -- the name she was in at the last look
local askAt = -1e9
local sideAt = {}
local answeredAt = {}    -- [key] = when that Warlock last answered a question on Wuber's channel
local heardText = {}     -- key .. text -> { at, own }
local stats = { sent = 0, heard = 0, echoes = 0, joins = 0, refused = 0, throttled = 0, twice = 0 }
Mod.stats = stats

local function mod(name) return W.modules[name] and W.Mod(name) or {} end
local function lower(s)
	s = str(s)
	return s and (s:lower():gsub("^%d+%.%s*", "")) or nil
end

-- The i-th name, nil while the faction is not known.
local function nameAt(i)
	local C = mod("Net.Channels")
	if (W.Faction() or "") == "" or not C.Name then return nil end
	return K.WORD .. C.Name(i):sub(#C.CHK.PREFIX + 1)
end

function Mod.isName(s)
	s = lower(s)
	local C = s and mod("Net.Channels")
	local word = C and C.CHK and s:match("^" .. K.WORD:lower() .. "(%a-)[hax]$")
	for i = 1, word and K.NAMES or 0 do
		if C.CHK.WORDS[i]:lower() == word then return true end
	end
	return false
end

-- The name she belongs in now, nil: all refused her.
function Mod.Name()
	for i = 1, K.NAMES do
		local n = nameAt(i)
		local at = n and refusedAt[n:lower()]
		if n and not (at and now() - at < K.REFUSED) then return n end
	end
	return nil
end

local function numberOf(name)
	if not name or type(GetChannelName) ~= "function" then return nil end
	local ok, id = pcall(GetChannelName, name)
	id = ok and num(id) or nil
	return id and id > 0 and id or nil
end

-- Its number while she is in it, else nil.
function Mod.Index()
	local name = Mod.Name()
	local id = numberOf(name)
	return id and BaseMod.answered(name) and id or nil
end

-- Whether a channel message came over it (its name; its number when the game keeps the name secret).
function Mod.is(name, id)
	name = str(name)
	if name and name ~= "" then return Mod.isName(name) end
	id = num(id)
	return id ~= nil and id > 0 and id == Mod.Index()
end

local function driving()
	local B = mod("Net.Beacons")
	return B.beaconFor ~= nil and B.beaconFor(nil) ~= nil
end

-- "Who is driving?", once when she comes in: every later listing is heard as it is said.
local function ask()
	local T, B = mod("Net.Transport"), mod("Net.Beacons")
	if driving() or now() - askAt < K.ASK_GAP or not (T.sendOwn and B.qArgs) then return end
	if T.sendOwn("Q", unpack(B.qArgs(""))) then askAt = now() end
end

-- A Warlock's listing, now (she came in, or the game threw the last one away).
local function say()
	local B = mod("Net.Beacons")
	if B.dOwn then B.dOwn() end
end

local function join()
	local C, t = mod("Net.Channels"), now()
	if not W.loggedIn or t - tryAt < (fails >= 2 and K.JOIN_SLOW or K.JOIN_GAP) then return end
	local name = Mod.Name()
	if not name or numberOf(name) or BaseMod.waitingJoin(name) or not BaseMod.joinReady() then return end
	readyAt = readyAt or t
	if W.WUBER_ON and not W.OnNetwork() and t - readyAt < K.WUBER_FIRST then return end
	local res = type(GetChannelList) == "function" and { pcall(GetChannelList) } or {}
	local n = res[1] and math.floor(table.maxn(res) / 3) or 0
	if C.limit and n >= C.limit() + 2 - K.SPARE then return end -- (Net.Channels keeps two of the game's slots back)
	local fn = type(JoinTemporaryChannel) == "function" and JoinTemporaryChannel
		or type(JoinChannelByName) == "function" and JoinChannelByName
	if not fn then return end
	tryAt, fails = t, fails + 1
	BaseMod.joinAsked(name)
	pcall(fn, name)
end

-- Looks at the channel: joins it, and notices when she came in.
function Mod.check()
	local name = Mod.Name()
	if name and Mod.Index() then
		if inName == name then return end
		inName, fails = name, 0
		stats.joins = stats.joins + 1
		BaseMod.hideChannel(name)
		for i = 1, K.NAMES do -- (one name is enough)
			local other = nameAt(i)
			if other ~= name and numberOf(other) then BaseMod.leaveOurs(other) end
		end
		ask()
		say()
		return
	end
	inName = nil
	if name and numberOf(name) and BaseMod.turnedAway(name) then return Mod.refused(name) end -- (in the list, refused: deaf)
	join()
end

-- The game did not let her in, or somebody set a password: the next name.
function Mod.refused(name)
	local n = lower(name)
	if not n or not Mod.isName(n) then return end
	if not refusedAt[n] or now() - refusedAt[n] >= K.REFUSED then stats.refused = stats.refused + 1 end
	refusedAt[n], tryAt, fails = now(), -1e9, 0
	W.After(1, function()
		BaseMod.leaveOurs(name)
		Mod.check()
	end)
end

---------------------------------------------------------------------------
-- Sending (Net.Transport asks)
---------------------------------------------------------------------------

-- Its own queue: the game counts each prefix by itself (ten at once, then one a second), so nothing here waits for a ride's
-- whispers or holds one up. A waiting message is replaced by a newer one of its kind.
local queue, tokens, filledAt, waiting = {}, K.BURST, 0, false
local flush
local function later(secs)
	if waiting then return end
	waiting = true
	W.After(secs, function() waiting = false flush() end)
end
function flush()
	local t = now()
	tokens, filledAt = math.min(K.BURST, tokens + math.max(0, t - filledAt) * K.RATE), t
	while queue[1] do
		if tokens < 1 then return later((1 - tokens) / K.RATE + 0.05) end
		if not mod("Net.Transport").transmitOwn(queue[1]) then return later(2) end -- (chat is locked)
		table.remove(queue, 1)
		tokens = tokens - 1
	end
end

-- Takes a message. false: enough said this minute (a listing and its end always go).
function Mod.queue(item)
	for i, q in ipairs(queue) do
		if q.coalesce == item.coalesce then queue[i] = item return true end
	end
	if item.kind ~= "D" and item.kind ~= "X" then
		local t, keep = now(), {}
		for _, at in ipairs(sideAt) do if t - at < K.SIDE_WINDOW then keep[#keep + 1] = at end end
		sideAt = keep
		if #keep >= K.SIDE_MAX then return false end
		keep[#keep + 1] = t
	end
	queue[#queue + 1] = item
	flush()
	return true
end

local again = false
function Mod.throttled(kind)
	stats.throttled = stats.throttled + 1
	if kind ~= "D" or again then return end
	again = true
	W.After(K.AGAIN, function() again = false say() end)
end

---------------------------------------------------------------------------
-- Hearing (Net.Inbox asks)
---------------------------------------------------------------------------

-- The same words from the same player on both channels are one message: true for the second. (D and X have their numbers, a
-- question is answered apart on each.)
function Mod.twice(key, text, own)
	text = str(text)
	if not text then return false end
	local t, id = now(), key .. "\n" .. text
	local e = heardText[id]
	if e and t - e.at < K.TWICE and e.own ~= own then
		stats.twice = stats.twice + 1
		return true
	end
	heardText[id] = { at = t, own = own }
	return false
end

-- Whether a listed Warlock is known over Hailstone's own channel (and the whispers that follow from it) alone. For Wuber's channels such a row does not count: a rider
-- who lists nobody else still asks there, and still leaves a name of theirs that is silent, as without this file.
function Mod.only(d)
	if type(d) ~= "table" or not d.ownAt then return false end
	return now() - math.max(d.elseAt or -1e9, answeredAt[d.key or ""] or -1e9) > K.ELSE
end
-- This Warlock answered a question of hers on Wuber's channel (Net.ChannelSlots coldMatch).
function Mod.answered(key) answeredAt[key] = now() end

-- Whether anybody is listed who is known otherwise.
function Mod.othersListed()
	for _, d in pairs(type(W.drivers) == "table" and W.drivers or {}) do
		if not Mod.only(d) then return true end
	end
	return false
end

-- Somebody asks who is driving: an open Warlock whispers the listing, a few of them when there are many.
function Mod.asked(addr, key)
	if not driving() then return end
	local t, n = now(), 1
	for _, d in pairs(W.drivers) do if d.ownAt and t - d.ownAt < 660 then n = n + 1 end end
	if n > K.ANSWERS and math.random() > K.ANSWERS / n then return end
	W.After(0.5 + math.random() * 2, function() mod("Net.Beacons").heardWhisperPing(addr, key) end)
end

W.OnLogin(function()
	W.Every(K.EVERY, function()
		W.Safe("own channel", Mod.check)
		local t = now()
		for id, e in pairs(heardText) do if t - e.at >= K.TWICE then heardText[id] = nil end end
	end)
	W.After(0, Mod.check) -- (after a /reload she is still in it)
end)
