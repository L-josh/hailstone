-- Module: Net.Keep
-- Purpose: The list of Warlocks is ready before the window opens. With the window shut this client stays in Wuber's channel and only
--   listens (W.LISTEN_ON, Net.ChannelSlots role): every open Warlock says their offer again every five to nine minutes. Who used
--   the window in the last week asks once after a login (W.AskOnce): one short line, answered by two Warlocks with the whole list.
--   Nobody else sends anything. A /reload keeps the list: each Warlock's last own word is saved at logout and heard
--   again after it, as old as it was, so it leaves the list when it would have.
--   Who logs off or closes unheard stays listed for up to eleven minutes. So a place that is opened has everybody in it asked, by
--   the silent question an open Warlock answers with their offer (W.CheckPlace): the game says who is offline, and who does not
--   answer twice is not shown (W.Silent) until they speak again.
--   W.Looking: whether Warlocks are still coming in, for the sign in the window.
-- API: W.Looking, W.AskOnce, W.CheckPlace, W.Checking, W.Silent
-- Internals: K, save, restore, asks
-- Uses: Net.Base, Net.Beacons (heardBeacon, noteOnline), Net.ChannelScale (lives: keptAt)
-- Events: listens On PLAYER_LOGOUT; W.OnLogin
-- Test: tests/net/keep_test.lua
-- From: new in Hailstone
--
local _, W = ...
local Mod = W.Module("Net.Keep", { "Net.Base", "Net.Beacons" })
local BaseMod, BeaconsMod = W.Mod("Net.Base"), W.Mod("Net.Beacons")
local now, num = BaseMod.now, W.Num

local K = {
	LIFE = 660,     -- s a word lives (Net.ChannelScale K.TTL)
	MOST = 150,     -- so many are saved, the latest
	LOOK = 30,      -- s in which most of the Warlocks come in, once she is in the channel
	LOOK_MAX = 45,  -- ... while she is not in it
	WARM = 330,     -- s of listening after which nearly everybody was heard
	FRESH = 120,    -- s: a saved list no older than this is as good
	EMPTY = 10,     -- s it is looked at all the same when nobody is listed
	USED = 7 * 86400, -- s: who opened the window this lately asks after a login
	ASK = 30,       -- s after coming into the channel in which that question may go
	ANSWERED = 10,  -- s after it in which the answers are in
	SURE = 60,      -- s: whose own word is no older needs no question when their place is opened
	SURE_NOW = 5,   -- ... when the button is pressed
	REPLY = 6,      -- s an answer may take once the question has left
	TRIES = 2,      -- questions before silence counts
	WAITING = 3,    -- of them in the outbox at once: it is not theirs alone
	MINUTE = 24,    -- questions in any 60 s
	GIVE_UP = 60,   -- s after which one that never got out is let go, unjudged
}
Mod.K = K

---------------------------------------------------------------------------
-- Whether Warlocks are still coming in
---------------------------------------------------------------------------

local done, joined, at, off, fresh = false, nil, nil, nil, false
local used = false

-- Net.ChannelSlots, with the window shut: may the one question of this login go now?
function W.AskOnce()
	local since, asked = BaseMod.fb.joinedAt, W.Mod("Net.ChannelSlots").askedAt
	if asked and now() - asked > K.ANSWERED or not since or now() - since > K.ASK or W.RideActive() then return false end
	local db = W.db or {}
	local last = math.max(num(db.hailAt) or 0, num(type(db.totals) == "table" and db.totals.lastAt) or 0)
	return time() - last < K.USED
end

-- The window asks while it is open. One look a session: later the list is up to date.
function W.Looking()
	if W.db and not used then W.db.hailAt, used = time(), true end
	if done then return false end
	if W.RideActive() then done = true return false end -- (on a ride: found)
	if fresh and next(W.drivers) ~= nil then done = true return false end
	local t, since = now(), BaseMod.fb.joinedAt
	if not since then
		off = off or t
		done = t - off >= K.LOOK_MAX
		return not done
	end
	if joined ~= since then joined, at = since, t end
	local asked = W.Mod("Net.ChannelSlots").askedAt
	local warm = at - since >= K.WARM or asked and asked < at and t - asked >= K.ANSWERED and next(W.drivers) ~= nil
	local most = not warm and K.LOOK or next(W.drivers) == nil and K.EMPTY or 0
	done = t - at >= most
	return not done
end

---------------------------------------------------------------------------
-- A place is opened: who is still there?
---------------------------------------------------------------------------

local asks, order = {}, {}  -- [key] = { addr, since, n = questions so far, at = the last one, chat = only the game's "offline" counts }
local silent = {}           -- [key] = when their silence was settled
local sent, ticking = {}, false
function Mod.asks(key) return asks[key] ~= nil end

-- Their own last word (nobody else's about them).
local function word(key)
	local d = W.HeardDriver(key)
	return d and not d.told and num(d.heard) or nil
end

-- Not to be shown: asked, no answer, and not a word since. heard: of a line in chat, when it came.
function W.Silent(key, heard)
	local fb = BaseMod.fb
	if heard then return (fb.bounceAt[key] or -1e9) > heard end
	local at = silent[key]
	if at and (word(key) or -1e9) > at then silent[key], at = nil, nil end
	return at ~= nil
end
function W.Checking() return next(asks) ~= nil end

local function check()
	ticking = false
	local t, fb, out, changed = now(), BaseMod.fb, 0, false
	while sent[1] and t - sent[1] >= 60 do table.remove(sent, 1) end
	for i = #order, 1, -1 do
		local key = order[i]
		local a = asks[key]
		local left = a.at and (fb.whispered[key] or -1) >= a.at and fb.whispered[key]
		local over = (fb.bounceAt[key] or -1) >= a.since or not a.chat and (word(key) or -1) >= (a.at or a.since)
			or a.chat and left and t - left >= K.REPLY or t - a.since >= K.GIVE_UP
		if not over and not a.chat and left and t - left >= K.REPLY then
			if a.n < K.TRIES then a.at = nil
			else
				silent[key], over = t, true
				if W.FindLog then W.FindLog.Dropped(key) end
			end
		end
		if over then
			asks[key], changed = nil, true
			table.remove(order, i)
		elseif a.at and not left then out = out + 1 end
	end
	if W.net.cantSend or W.RideActive() then asks, order = {}, {} end -- (nothing goes out, or the booked one comes first)
	for _, key in ipairs(order) do
		local a = asks[key]
		if out >= K.WAITING or #sent >= K.MINUTE then break end
		if not a.at then
			a.at, a.n = t, a.n + 1
			if W.SendTo(a.addr, "Q", unpack(BeaconsMod.qArgs())) then
				out, sent[#sent + 1] = out + 1, t
				fb.qAt[key], fb.qAddr[key] = t, a.addr -- (no round asks them again on top)
			else a.at, a.n = nil, a.n - 1 end
		end
	end
	if changed then W.Fire("DRIVERS") end
	if next(asks) then
		ticking = true
		W.After(0.5, check)
	end
end

-- list: { { key, addr, chat }, ... } in the order they are shown. again: the button.
function W.CheckPlace(list, again)
	if W.net.cantSend or W.RideActive() then return end
	local t, fb = now(), BaseMod.fb
	asks, order = {}, {} -- (the place before is of no interest any more)
	for _, e in ipairs(list) do
		local heard = word(e.key)
		local off = fb.bounceAt[e.key]
		if off and not e.chat and BaseMod.away(e.key, t) and (heard or -1) < off then silent[e.key] = off -- (known to be offline)
		elseif heard and t - heard < (again and K.SURE_NOW or K.SURE) or asks[e.key] then -- (sure)
		elseif not e.chat or again or not fb.whispered[e.key] or t - fb.whispered[e.key] > K.SURE then
			asks[e.key] = { addr = e.addr, since = t, n = 0, chat = e.chat }
			order[#order + 1] = e.key
		end
	end
	if next(asks) and not ticking then check() end
end

---------------------------------------------------------------------------
-- Through a /reload
---------------------------------------------------------------------------

function Mod.save()
	if type(W.db) ~= "table" then return end
	local t, wall, rows = now(), time(), {}
	for _, d in pairs(W.drivers) do
		local w = not d.told and d.word
		if w and t - d.heard < K.LIFE then
			rows[#rows + 1] = { name = d.name, addr = d.addr, f = w.f, proto = w.proto, own = w.own, at = wall - (t - d.heard),
				whisper = d.whisperAt and wall - (t - d.whisperAt) or nil }
		end
	end
	table.sort(rows, function(a, b) if a.at ~= b.at then return a.at > b.at end return a.name < b.name end)
	for i = #rows, K.MOST + 1, -1 do rows[i] = nil end
	W.db.kept = { at = wall, me = W.myKey, server = W.ServerId(), list = rows }
end

function Mod.restore()
	local db = W.db
	local s = type(db) == "table" and db.kept
	if type(s) ~= "table" then return end
	db.kept = nil
	local wall, t = time(), now()
	local age = wall - (num(s.at) or 0)
	if s.me ~= W.myKey or s.server ~= W.ServerId() or age < 0 or age > K.LIFE or type(s.list) ~= "table" then return end
	local note = BeaconsMod.noteOnline -- (nobody has come online: no line about a favourite)
	BeaconsMod.noteOnline = nil
	for _, e in ipairs(s.list) do W.Safe("kept", Mod.again, e, wall, t) end
	BeaconsMod.noteOnline = note
	fresh = age <= K.FRESH and next(W.drivers) ~= nil
end

-- One saved word, heard again and as old as it is.
function Mod.again(e, wall, t)
	local old, key = type(e) == "table" and wall - (num(e.at) or 0), type(e) == "table" and W.Key(e.addr)
	if not key or type(e.f) ~= "table" or old < 0 or old > K.LIFE or W.drivers[key] or key == W.myKey then return end
	BeaconsMod.heardBeacon(e.addr, e.name, key, e.f, e.proto, num(e.whisper) and "WHISPER" or "CHANNEL", false, e.own == true)
	local d, fb = W.HeardDriver(key), BaseMod.fb
	if not d then return end
	d.heard, d.keptAt = t - old, t - old
	d.chanAt, d.chanOn, d.elseAt = nil, nil, nil -- (nothing was heard on a channel now)
	d.ownAt = d.ownAt and d.heard
	d.whisperAt = num(e.whisper) and t - (wall - e.whisper) or nil
	d.via = d.whisperAt and d.whisperAt == d.heard and "WHISPER" or "CHANNEL"
	fb.answeredAt[key] = d.whisperAt
	if fb.lastBeacon[key] then fb.lastBeacon[key].at = d.heard end
end

W.On("PLAYER_LOGOUT", function() W.Safe("keep", Mod.save) end)
W.OnLogin(function() W.Safe("kept", Mod.restore) end)
