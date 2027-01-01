-- The map: the wheel zooms at the mouse, the left button moves it, and a place shows its zone.
local T = ...
local H, eq, ok = T.H, T.eq, T.ok
local P = require("stories.lib")(T)
local function test(name, fn) P.story("zoom: " .. name, fn) end
local NYX, KAE, MIRA = "Nyx Hollow", "Kaelin Reed", "Mira Sol"
local BOB = { "Bob Helper", "Cam Helper" }

local function near(a, b, what) ok(math.abs(a - b) < 1, what .. ": " .. tostring(a) .. " and " .. tostring(b)) end
local function pins(c)
	local out, n = {}, 0
	for _, f in ipairs({ c.W.UI.Map.area:GetChildren() }) do
		for _, p in ipairs({ f:GetChildren() }) do
			if rawget(p, "pin") and p:IsShown() then out[p.pin.name], n = p, n + 1 end
		end
	end
	return out, n
end
local function at(c, name)
	local p = pins(c)[name]
	ok(p, name .. " is on the map")
	return p:GetCenter()
end
local function inside(c, x, y)
	local a = c.W.UI.Map.area
	return x > a:GetLeft() and x < a:GetRight() and y > a:GetBottom() and y < a:GetTop()
end
local function turn(c, x, y, n)
	c:moveMouse(x, y)
	for _ = 1, math.abs(n) do c:wheel(x, y, n > 0 and 1 or -1) end
end
local function start(w, from)
	P.warlock(w, NYX, "Everlook", BOB)
	local c = P.join(w, KAE, "WARRIOR", from or "Orgrimmar")
	w:advance(20)
	P.open(c, "Travel")
	w:advance(1)
	return c
end
local function gap(c, a, b)
	local x, y = at(c, a)
	local p, q = at(c, b)
	return math.sqrt((x - p) ^ 2 + (y - q) ^ 2)
end

test("the place under the mouse stays there, its neighbours move away", function(w)
	local c = start(w)
	local x, y = at(c, "Everlook")
	local before = gap(c, "Grom'gol", "Zul'Gurub")
	turn(c, x, y, 3)
	local a, b = at(c, "Everlook")
	near(a, x, "across") near(b, y, "up")
	near(gap(c, "Grom'gol", "Zul'Gurub"), before * 1.25 ^ 3, "apart")
	turn(c, x, y, -9)
	near(gap(c, "Grom'gol", "Zul'Gurub"), before, "all of it again")
	a, b = at(c, "Everlook")
	near(a, x, "across again") near(b, y, "up again")
	turn(c, x, y, 30)
	near(gap(c, "Grom'gol", "Zul'Gurub"), before * 5, "no nearer than that")
end)

test("two places on top of each other come apart and take their own clicks", function(w)
	local c = start(w)
	local x, y = at(c, "Grom'gol")
	ok(gap(c, "Grom'gol", "The Drowned City") < 5, "one on the other")
	turn(c, x, y, 8)
	for _, name in ipairs({ "The Drowned City", "Grom'gol" }) do
		local p = pins(c)[name]
		c:clickOn(p)
		eq(c.W.UIMod("UI.Ride").At(), name)
		c.W.UIMod("UI.Ride").OpenPlace(nil)
		w:advance(0.5)
	end
end)

test("the left button moves it, never past its edges, and picks no place", function(w)
	local c = start(w)
	local x, y = at(c, "Everlook")
	c:dragMouse(x, y, 120, -60)
	local a, b = at(c, "Everlook")
	ok(a - x < 40, "only the strip its frame hides comes in") near(b, y, "the whole height stays")
	eq(c.W.UIMod("UI.Ride").At(), nil, "no place is picked")
	x, y = a, b
	turn(c, x, y, 5)
	c:dragMouse(x, y, 100, -60)
	a, b = at(c, "Everlook")
	near(a, x + 100, "moved across") near(b, y - 60, "moved down")
	eq(c.W.UIMod("UI.Ride").At(), nil, "still no place, though the press began on it")
	c:clickOn(pins(c)["Everlook"])
	eq(c.W.UIMod("UI.Ride").At(), "Everlook", "a plain click does")
	c.W.UIMod("UI.Ride").OpenPlace(nil)
	local area, art = c.W.UI.Map.area, nil
	for _, d in ipairs({ { 1, 1 }, { -1, -1 } }) do
		for _ = 1, 12 do c:dragMouse(area:GetLeft() + 350, area:GetBottom() + 260, 250 * d[1], 200 * d[2]) end
		for _, f in ipairs({ area:GetChildren() }) do if not art and not rawget(f, "pin") then art = f end end
		ok(art:GetLeft() * art:GetScale() <= area:GetLeft() + 1, "no gap on the left")
		ok(art:GetRight() * art:GetScale() >= area:GetRight() - 1, "no gap on the right")
		ok(art:GetTop() * art:GetScale() >= area:GetTop() - 1, "no gap above")
		ok(art:GetBottom() * art:GetScale() <= area:GetBottom() + 1, "no gap below")
	end
	eq(#w.errors, 0, "errors")
end)

test("let go outside the window: it stops following", function(w)
	local c = start(w)
	local x, y = at(c, "Everlook")
	turn(c, x, y, 5)
	c:dragMouse(x, y, 60, -60, true)
	c.held = nil
	w:advance(0.2)
	local a = at(c, "Everlook")
	c:moveMouse(x - 200, y)
	w:advance(0.5)
	near(at(c, "Everlook"), a, "it stays")
end)

test("a place picked in the list comes into view", function(w)
	local c = start(w)
	local x, y = at(c, "Booty Bay")
	turn(c, x, y, 7)
	ok(not inside(c, at(c, "Everlook")), "Everlook is off the picture")
	P.place(c, "Everlook")
	w:advance(0.5)
	ok(inside(c, at(c, "Everlook")), "and in it once picked")
end)

test("another tab, and the next opening, show all of it", function(w)
	local c = start(w)
	local x, y = at(c, "Everlook")
	local before = gap(c, "Grom'gol", "Zul'Gurub")
	turn(c, x, y, 5)
	P.press(c, "^Trips$") P.press(c, "^Travel$")
	w:advance(0.5)
	near(gap(c, "Grom'gol", "Zul'Gurub"), before, "after another tab")
	turn(c, x, y, 5)
	c:slash("/hail") w:advance(0.5) c:slash("/hail") w:advance(0.5)
	near(gap(c, "Grom'gol", "Zul'Gurub"), before, "after closing it")
	eq(#w.errors, 0, "errors")
end)

test("the zone stands under the place's name, and a zone has none", function(w)
	local c = start(w)
	local ride = c.W.UIMod("UI.Ride")
	for name, zone in pairs({ Everlook = "Winterspring", Gnomeregan = "Dun Morogh", Nighthaven = "Moonglade", ["The Hall of Thanes"] = "Ironforge" }) do
		ride.OpenPlace(name)
		w:advance(0.3)
		P.mustSee(c, "^" .. name .. "$") P.mustSee(c, "^" .. zone .. "$")
	end
	ride.OpenPlace("Tanaris")
	w:advance(0.3)
	P.never(c, "^Ironforge$")
	eq(#w.errors, 0, "errors")
end)

test("Ironforge, Dun Morogh", function(w)
	local c = P.join(w, MIRA, "MAGE", "Stormwind", { faction = "Alliance" })
	w:advance(10)
	P.open(c, "Travel")
	c.W.UIMod("UI.Ride").OpenPlace("Ironforge")
	w:advance(0.3)
	P.mustSee(c, "^Ironforge$") P.mustSee(c, "^Dun Morogh$")
end)
