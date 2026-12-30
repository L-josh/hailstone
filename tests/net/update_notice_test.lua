-- "Hailstone 1.1.0 is out" (Net/Update.lua): only what Hailstone players say about Hailstone counts, nobody's word counts
-- alone, and Wuber's version numbers are never taken for Hailstone's.
local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local newWorld, rider, settle, clean = T.newWorld, T.rider, T.settle, T.clean

local function setup(opts)
	local w = newWorld()
	local r = rider(w, "Ana Smith", opts)
	r.W.HAIL_VERSION = "1.0.0"
	settle(w)
	r.lines = 0
	local print_ = r.W.Print
	r.W.Print = function(text, ...)
		if tostring(text):find("is out. Get it on CurseForge", 1, true) then r.lines, r.line = r.lines + 1, text end
		return print_(text, ...)
	end
	return w, r
end
local function say(r, who, ver) return r.W.HeardVersion(who, ver) end

test("update: two Hailstone players who say a newer Hailstone are believed, one is not", function()
	local w, r = setup()
	eq(say(r, "bob stone", "2.9.33-hail1.1.0"), true, "counted")
	eq(r.W.NewerVersion(), nil, "one player's word")
	say(r, "bob stone", "2.9.33-hail1.1.0")
	eq(r.W.NewerVersion(), nil, "the same player again")
	say(r, "cal far", "2.9.33-hail1.1.0")
	eq(r.W.NewerVersion(), "1.1.0", "two")
	w:advance(30)
	eq(r.lines, 1, "one line") eq(r.line, "Hailstone 1.1.0 is out. Get it on CurseForge.")
	w:advance(4000)
	eq(r.lines, 1, "once")
	clean(w)
end)

test("update: Wuber's own version says nothing, whoever sends it", function()
	local w, r = setup()
	for _, who in ipairs({ "anita lift", "wuber rocks", "bob stone", "cal far", "dan miller" }) do
		eq(say(r, who, "2.9.40"), false, who) eq(say(r, who, "3.0.0"), false) eq(say(r, who, "2.9.40-dev"), false)
	end
	eq(r.W.NewerVersion(), nil)
	-- what we send is no newer Wuber for a Wuber either
	eq(r.W.ParseVersion(r.W.WireVersion()), nil)
	ok(r.W.VerAtLeast(r.W.WireVersion(), r.W.VERSION), "but the network version it speaks is read")
	clean(w)
end)

test("update: junk, our own, older and impossible versions are not counted", function()
	local w, r = setup()
	for _, v in ipairs({ "", "2.9.33-hail", "2.9.33-hail1.1", "2.9.33-hail1.1.0.0", "2.9.33-hail1.0.0", "2.9.33-hail0.9.9", "2.9.33-hail9.0.0", "2.9.33-hail1.1.x" }) do
		eq(say(r, "bob stone", v), false, v)
	end
	eq(say(r, r.W.myKey, "2.9.33-hail1.1.0"), false, "ourselves") eq(say(r, nil, "2.9.33-hail1.1.0"), false, "nobody")
	eq(r.W.Mod("Net.Update").count(), 0)
	clean(w)
end)

test("update: with many reports a third of the players must say it", function()
	local w, r = setup()
	for i = 1, 12 do say(r, "player " .. string.char(96 + i), "2.9.33-hail1.1.0") end
	eq(r.W.NewerVersion(), "1.1.0")
	say(r, "liar one", "2.9.33-hail2.9.9") say(r, "liar two", "2.9.33-hail2.9.9")
	eq(r.W.NewerVersion(), "1.1.0", "two of fourteen change nothing")
	clean(w)
end)

test("update: the line comes at most once a day, and not at all with the setting off", function()
	local w, r = setup({ saved = { HailstoneDB = nil } })
	r.W.db.updateNotes = false
	say(r, "bob stone", "2.9.33-hail1.1.0") say(r, "cal far", "2.9.33-hail1.1.0")
	w:advance(60)
	eq(r.lines, 0, "off")
	r.W.db.updateNotes = true
	r.W.Fire("SETTINGS", "updateNotes")
	w:advance(30)
	eq(r.lines, 1, "on again")
	eq(r.W.db.newer.told.ver, "1.1.0", "kept for the account's other characters")
	clean(w)
end)
