-- Module: Net.Keep
-- Purpose: The list of Warlocks is ready before the window opens. With the window shut this client stays in Wuber's channel and only
--   listens (W.LISTEN_ON, Net.ChannelSlots role): every open Warlock says their offer again every five to nine minutes. Who used
--   the window in the last week asks once after a login (W.AskOnce): one short line, answered by two Warlocks with the whole list.
--   Nobody else sends anything. A /reload keeps the list: each Warlock's last own word is saved at logout and heard
--   again after it, as old as it was, so it leaves the list when it would have.
--   Most Warlocks speak on a channel this client is not in: whom only a whisper told of lapses after eleven minutes though still
--   there. They are remembered, and the window shows them the moment it opens, beside W.drivers and never in it: its questions go
--   out as always, and whom no answer brings back within K.PROVE s is gone. Only a booking puts one into W.drivers (W.Relist).
--   W.Looking: whether Warlocks are still coming in, for the sign in the window.
-- API: W.Looking, W.AskOnce, W.Recall, W.Recalled, W.Relist
-- Internals: K, save, restore, lapsed, forget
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
	PAST = 1800,    -- s since their last word in which a lapsed one is shown again
	PROVE = 30,     -- ... for so many s after the window opened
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
-- Lapsed with the window shut
---------------------------------------------------------------------------

local past = {}   -- [key] = { d = their row, at = their last word }
local opened      -- when the window opened, until K.PROVE s after it
function Mod.forget(key) past[key] = nil end

-- Net.Rings: this row lapses now (nobody said goodbye, no whisper bounced).
function Mod.lapsed(key, d)
	local at = num(d.keptAt == d.heard and d.saidAt or d.heard)
	if d.told or not at or W.UI and W.UI.IsShown and W.UI.IsShown() then return end -- (hearsay; or asked, and no answer)
	if d.via == "CHANNEL" and now() - at >= K.LIFE then return end -- (I am where they speak, and they no longer do; sooner: I left there)
	past[key] = { d = d, at = at }
end

local function holds(key, e, t)
	return t - e.at <= K.PAST and (BaseMod.fb.bounceAt[key] or -1e9) < e.at
end

-- The window opens.
function W.Recall()
	local t = now()
	for key, e in pairs(past) do if W.drivers[key] or not holds(key, e, t) then past[key] = nil end end
	opened = next(past) ~= nil and t or nil
end

-- Those to show beside W.drivers now.
function W.Recalled()
	local out, t = {}, now()
	if not opened then return out end
	if t - opened >= K.PROVE then
		past, opened = {}, nil
		return out
	end
	for key, e in pairs(past) do
		if not W.drivers[key] and not W.IsHidden(key) and holds(key, e, t) then out[#out + 1] = e.d end
	end
	return out
end

-- One of them is booked: a row like any other, for as long as an answer takes.
function W.Relist(key)
	local t, e = now(), past[key]
	if not opened or not e or W.drivers[key] or not holds(key, e, t) then return W.drivers[key] end
	local d = e.d
	d.saidAt, d.heard = e.at, t - K.LIFE + K.PROVE
	d.keptAt = d.heard
	W.drivers[key] = d
	return d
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
