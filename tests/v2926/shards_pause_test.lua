-- 2.9.26: a driver whose summoners have no Soul Shard left for one more rider takes nobody new (paused, "shards") and goes on by
-- itself when there are shards again. Riders already here are summoned as before.
-- Loaded by tests/run.lua with its helper table T.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok

local function open(shards)
	local w = T.newWorld({ seed = 1 })
	local a = T.driver(w, T.ANITA, { spot = "Undercity", shards = shards })
	T.settle(w)
	local DR = a.W.Drive
	DR.opts().autoInvite = true
	ok(DR.SetOpen(true), "open")
	w:advance(5)
	return w, a, DR
end
local function set(w, a, n)
	a.player.shards = n
	a:fire("BAG_UPDATE_DELAYED")
	w:advance(1)
end
local function put(DR, name, state)
	local c = { key = name:lower(), name = name, state = state, at = 0 }
	DR.customers[c.key] = c
	return c
end

test("v2926 shards: none left pauses the service, one again and it goes on by itself", function()
	local w, a, DR = open(1)
	eq(DR.AutoPauseReason(), nil, "one shard, nobody here")
	set(w, a, 0)
	eq(DR.AutoPauseReason(), "shards", "none left")
	ok(DR.IsOpen(), "still open: a pause, not a close")
	eq(DR.AutoPauseLine(), "Paused: no Soul Shards", "the line")
	eq(DR.AdvertDue(), false, "no advert is due")
	set(w, a, 1)
	eq(DR.AutoPauseReason(), nil, "on again")
end)

test("v2926 shards: the driver's own switches: needs no shard, or the away pause off", function()
	local _, _, DR = open(0)
	DR.opts().autoPause = false
	eq(DR.AutoPauseReason(), "shards", "whatever the away pause says")
	DR.opts().needShards = false
	eq(DR.AutoPauseReason(), nil, "casts without looking at shards: never paused for them")
end)

test("v2926 shards: a rider in the group keeps the last one; their summon in progress is counted once", function()
	local _, a, DR = open(2)
	local c = put(DR, "Bo Rider", "joined")
	eq(DR.ShardsShort(), false, "two shards, one rider: room for one more")
	a.player.shards = 1 DR.ShardsChanged()
	eq(DR.ShardsShort(), true, "the last shard is that rider's")
	a.player.shards = 2 DR.ShardsChanged()
	c.state = "summoning"
	eq(DR.ShardsShort(), false, "summoning, the shard not gone yet")
	a.player.shards = 1 DR.ShardsChanged()
	eq(DR.ShardsShort(), false, "their shard is gone from the bags: the other one is free")
	c.state = "arrived"
	eq(DR.ShardsShort(), false, "landed")
	DR.customers[c.key] = nil
end)

test("v2926 shards: another summoner's shards count; a count nobody can tell never pauses", function()
	local _, a, DR = open(0)
	local order, has, me = DR.CastOrder, DR.SummonerHasApp, a.W.myKey
	DR.CastOrder = function() return { me, "bea lock" } end
	DR.SummonerHasApp = function() return true end
	DR.peers["bea lock"] = { shards = 3 }
	eq(DR.ShardsShort(), false, "Bea has three")
	DR.peers["bea lock"].shards = 0
	eq(DR.ShardsShort(), true, "nobody has one")
	DR.peers["bea lock"].shards = -1
	eq(DR.ShardsShort(), false, "not told")
	DR.SummonerHasApp = function(k) return k == me end
	eq(DR.ShardsShort(), false, "without Wuber: cannot be told")
	DR.CastOrder, DR.SummonerHasApp, DR.peers["bea lock"] = order, has, nil
end)

test("v2926 shards: with none left a rider who whispers is not invited; with shards again they are", function()
	local w, a, DR = open(0)
	w:addBot("Cy Rider", { spot = "Ratchet", acceptsInvites = false, faction = a.player.faction })
	local function invited()
		for _, i in ipairs(w.invites) do if i.to == "Cy Rider" then return true end end
		return false
	end
	w:chatFrom("Cy Rider", "summon to Undercity please", "WHISPER")
	w:advance(10)
	eq(invited(), false, "nobody could summon them")
	set(w, a, 5)
	w:advance(10)
	ok(invited(), "invited once there are shards")
end)
