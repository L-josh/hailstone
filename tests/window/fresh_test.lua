-- Every opening starts fresh: Travel, no search, no place; what of mine is running comes first.
local T = ...
local H, eq, ok = T.H, T.eq, T.ok
local P = require("stories.lib")(T)
local press, mustSee, never = P.press, P.mustSee, P.never
local function test(name, fn) P.story("fresh: " .. name, fn) end
local NYX, KAE, MIRA = "Nyx Hollow", "Kaelin Reed", "Mira Sol"
local function hail(c) c:slash("/hail") c.world:advance(0.5) end

test("a search, a place and a tab from last time are gone", function(w)
	P.warlock(w, NYX, "Everlook", { "Bob Helper", "Cam Helper" })
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(30)
	hail(c)
	local M = c.W.UIMod("UI.Ride")
	M.search:SetText("everlook")
	w:advance(1)
	eq(#M.list.items, 1, "searched")
	hail(c) hail(c)
	eq(M.search:GetText(), "", "no search")
	ok(#M.list.items > 5, "every place")
	P.place(c, "Everlook")
	eq(M.At(), "Everlook")
	hail(c) hail(c)
	eq(M.At(), nil, "no place")
	press(c, "^Trips$")
	hail(c) hail(c)
	eq(c.W.UI.state.tab, "Ride", "Travel")
	press(c, c.W.UIMod("UI.Window").cog)
	hail(c) hail(c)
	eq(c.W.UI.state.tab, "Ride", "Travel after the settings too")
	M.list.bar:SetValue(9)
	eq(M.list.top, 9)
	hail(c) hail(c)
	eq(M.list.top, 0, "from the top")
end)

test("Mages: back on Portals", function(w)
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(10)
	P.open(c, "Mages")
	press(c, "^Food and water$")
	hail(c)
	P.open(c, "Mages")
	mustSee(c, "^Find a Mage$")
end)

test("a Warlock who is selling opens on Earn, a signed-up clicker too", function(w)
	local d = P.warlock(w, NYX, "Everlook", { "Bob Helper", "Cam Helper" })
	hail(d)
	if not d.W.UI.IsShown() then hail(d) end
	eq(d.W.UI.state.tab, "Drive", "selling")
	local c = P.join(w, MIRA, "PRIEST", "Everlook")
	w:advance(10)
	P.open(c, "Earn")
	press(c, "^Sign up$")
	w:advance(1)
	if c.W.UI.IsShown() then hail(c) end
	hail(c)
	eq(c.W.UI.state.tab, "Drive", "signed up")
end)
