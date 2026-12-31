-- The window fades when the mouse leaves it, and what waits for a yes still gets through.
local T = ...
local H, eq, ok = T.H, T.eq, T.ok
local P = require("stories.lib")(T)
local press, sees, mustSee, never = P.press, P.sees, P.mustSee, P.never
local function test(name, fn) P.story("fade: " .. name, fn) end
local NYX, KAE = "Nyx Hollow", "Kaelin Reed"
local CREW = { "Bob Helper", "Cam Helper" }

local function alpha(c) return math.floor(c.W.UI.state.win:GetAlpha() * 100 + 0.5) end
local function off(c, secs)
	c:moveMouse(3, 3)
	c.world:advance(secs or 1.5)
end
local function on(c)
	c:hoverOn(c.W.UIMod("UI.Window").cog)
	c.world:advance(1)
end

test("the mouse leaves, the window fades; the mouse comes back, it is solid", function(w)
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(10)
	c:moveMouse(3, 3)
	c:slash("/hail")
	w:advance(20)
	eq(alpha(c), 100, "just opened: solid until the mouse has been on it")
	on(c) eq(alpha(c), 100, "under the mouse")
	off(c, 0.2) eq(alpha(c), 100, "a slip over the edge")
	off(c) eq(alpha(c), 20, "faded")
	ok(c.W.UI.IsShown(), "still open")
	on(c) eq(alpha(c), 100, "back")
	off(c)
	c:slash("/hail") w:advance(1) c:slash("/hail") w:advance(1)
	eq(alpha(c), 100, "opened again: solid")
	c:fire("PLAYER_STARTED_MOVING") w:advance(1.5)
	eq(alpha(c), 20, "walking off")
end)

test("a word being typed keeps it solid", function(w)
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(10)
	P.open(c, "Travel")
	local e
	for _, f in ipairs(c.frames) do if f:IsVisible() and f:IsObjectType("EditBox") then e = e or f end end
	press(c, e)
	e:SetFocus()
	off(c) eq(alpha(c), 100, "typing")
	e:ClearFocus()
	w:advance(1.5) eq(alpha(c), 20, "done typing")
end)

test("switched off, it never fades, also after a /reload", function(w)
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(10)
	P.open(c, "Travel")
	press(c, c.W.UIMod("UI.Window").cog)
	for _, f in ipairs(c.frames) do if rawget(f, "id") == "fade" then press(c, f) break end end
	off(c) eq(alpha(c), 100, "off")
	c = P.reload(w, c)
	w:advance(5)
	P.open(c, "Travel")
	off(c) eq(alpha(c), 100, "off after a /reload")
end)

local function asking(w, before)
	local d = P.warlock(w, NYX, "Ratchet", CREW)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(5)
	d.W.Drive.SetOpt("autoAccept", false) d.W.Drive.SetOpt("autoInvite", false)
	w:advance(20)
	P.open(d, "Earn")
	before(d)
	P.book(r, "Ratchet", "^50|T")
	w:advance(12)
	return d, r
end

test("a rider asks while the Warlock's window is faded: a card, and Accept on it works", function(w)
	local d, r = asking(w, off)
	eq(alpha(d), 20, "faded")
	ok(d.W.UI.ToastShowing(), "a card")
	local card = d.env.HailstoneAsk
	d:hoverOn(card.buttons[1]) w:advance(1)
	eq(alpha(d), 20, "the mouse on the card does not bring the window up")
	press(d, card.buttons[1])
	P.wait(w, 15, function() return r.player.group ~= nil end, "in the group")
end)

test("a rider asks while the Warlock looks: no card, also not once the window fades, but one when it is shut", function(w)
	local d = asking(w, on)
	eq(alpha(d), 100, "solid")
	ok(not d.W.UI.ToastShowing(), "it is in the window")
	off(d, 5)
	eq(alpha(d), 20, "faded")
	ok(not d.W.UI.ToastShowing(), "seen already")
	d.W.UI.Hide() w:advance(3)
	ok(d.W.UI.ToastShowing(), "a card once it is shut")
end)

test("a request is answered while the rider's window is faded: a card, gone when the rider looks", function(w)
	local d = P.warlock(w, NYX, "Everlook", CREW, nil, true)
	P.shut(d)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(30)
	P.open(r, "Travel")
	r.W.UIMod("UI.Ride").search:SetText("everlook")
	w:advance(1)
	press(r, r.W.UIMod("UI.Ride").list.rows[1])
	P.soon(r, "^Request summon$", 60)
	press(r, "^Request summon$")
	ok(r.W.Bounty.Mine(), "asked")
	press(r, r.env.HailstoneStrip)
	eq(r.W.UIMod("UI.Ride").At(), "Everlook", "the window is on that place")
	on(r) off(r)
	eq(alpha(r), 20, "faded")
	local card
	for _ = 1, 40 do
		w:advance(1)
		if sees(d, "^Start$") then press(d, "^Start$") end
		if r.W.UI.ToastShowing() then card = r.env.HailstoneAsk break end
	end
	ok(card and card:IsShown(), "a card")
	r:hoverOn(card) w:advance(1)
	ok(card:IsShown(), "it stays under the mouse")
	on(r)
	ok(not card:IsShown(), "the window says it now")
end)
