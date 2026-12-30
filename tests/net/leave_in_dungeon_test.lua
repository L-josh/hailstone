-- Hailstone, 12-30: closing the window and walking into a dungeon had Hailstone leave its channel there, which the game refuses
-- with an error on the player's screen. It waits until the player is out.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local TESTCHAR = T.TESTCHAR

local function ours(c)
	local n = 0
	for _, ch in ipairs(c.player.channels) do if ch.name:lower():find("^wuber") then n = n + 1 end end
	return n
end

local function rider()
	local w = T.newWorld()
	w.channelCycle, w.channelSlots, w.channelLimit = true, true, 20 -- (as in the game: names are joined and left)
	w.noListen = true -- (else it stays in the channel, window shut or not)
	local c = w:addClient(TESTCHAR, { spot = "Orgrimmar", class = "WARRIOR" })
	w:advance(30)
	c:slash("/hail")
	w:advance(30)
	ok(ours(c) > 0, "in the channel while the window is open")
	return w, c
end

test("a channel is left after the dungeon, never inside it", function()
	local w, c = rider()
	c:slash("/hail")
	c.player.instance = "party"
	w:advance(1800)
	eq(c.leaveBlocked or 0, 0, "nothing the game refuses")
	ok(ours(c) > 0, "still in it")
	c.player.instance = nil
	w:advance(60)
	eq(ours(c), 0, "left outside")
	eq(c.leaveBlocked or 0, 0, "nothing refused on the way out")
	T.clean(w)
end)

test("the same while the game says chat is locked", function()
	local w, c = rider()
	c:slash("/hail")
	c.chatLock = true
	w:advance(1800)
	eq(c.leaveBlocked or 0, 0, "nothing the game refuses")
	c.chatLock = false
	w:advance(60)
	eq(ours(c), 0, "left once it is over")
	T.clean(w)
end)

test("opened again inside the dungeon: the channel stays", function()
	local w, c = rider()
	c:slash("/hail")
	c.player.instance = "party"
	w:advance(1800)
	c:slash("/hail")
	w:advance(10)
	c.player.instance = nil
	w:advance(60)
	ok(ours(c) > 0, "kept while the window is open")
	eq(c.leaveBlocked or 0, 0, "nothing refused")
	T.clean(w)
end)
