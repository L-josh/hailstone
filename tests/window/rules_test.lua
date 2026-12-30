-- What the real client does and a kind simulation would hide (audit of the client's own source, 12-30).
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local U = require("lib.window")(T)
local add, press, mustSee, sees, world, pay = U.add, U.press, U.mustSee, U.sees, U.world, U.pay
local NYX, BOB, CAM, DAN, KAE = "Nyx Hollow", "Bob Helper", "Cam Helper", "Dan Strays", "Kaelin Reed"

-- A Warlock at Everlook with a crew of three; Dan has wandered off. The rider is booked, in the group and being summoned.
local function summon(before)
	local w = H.NewWorld()
	local d = add(w, NYX, { spot = "Everlook", class = "WARLOCK" })
	for _, n in ipairs({ BOB, CAM, DAN }) do w:addBot(n, { spot = "Everlook", class = "PRIEST" }) end
	w:group({ NYX, BOB, CAM, DAN })
	w:player(DAN).x = w:player(DAN).x + 0.05
	local r = add(w, KAE, { spot = "Orgrimmar", class = "WARRIOR" })
	w:advance(20)
	for _, n in ipairs({ BOB, CAM, DAN }) do d.W.Drive.AddPlainHelper(n) end
	d.W.Driver.SetOnline(true)
	w:advance(20)
	if before then before(d, r) end
	r.W.UI.Open("Ride")
	w:advance(1)
	press(r, r.W.UIMod("UI.Ride").list.rows[1])
	press(r, "^50|T")
	w:advance(13)
	press(d, d.env.HailstoneDriveButton)
	w:advance(1)
	w:clickPortal(BOB) w:clickPortal(CAM)
	w:advance(2)
	return w, d, r
end

test("rules: only who stands at the portal is credited with the click", world(function()
	local w, d, r = summon()
	U.accept(r)
	w:advance(14)
	local helps = d.W.Drive.customers["kaelin reed"].helps or {}
	ok(helps["bob helper"] and helps["cam helper"], "the two who clicked")
	eq(helps["dan strays"], nil, "not the one far away")
	pay(w, r, d, r.W.ride.price)
	T.clean(w)
end))

test("rules: a trade refused to the timer leaves the Pay button; refused to the click, the way round is named", world(function()
	local w, d, r = summon(function(d, r)
		local build = r.W.Build()
		d.W.db.blockedBuild[build] = { ["trade-auto"] = true }
		r.W.db.blockedBuild[build] = { ["trade-auto"] = true }
	end)
	U.accept(r)
	w:advance(14)
	mustSee(r, "^Pay  50")
	r.W.db.blockedBuild[r.W.Build()]["trade-open"] = true
	local said
	r.W.UI.Toast = function(t) said = t end
	press(r, "^Pay  50")
	eq(said, "Right-click the player, then Trade", "says how")
	r.W.db.blockedBuild[r.W.Build()] = { ["trade-auto"] = true }
	press(r, "^Pay  50")
	ok(r.player.trade, "the trade opens")
	T.clean(w)
end))

test("rules: a rider who can't teleport is told so, and nobody hears they accepted", world(function()
	local w, _, r = summon()
	r.player.noTeleport = true
	w:advance(1.5)
	mustSee(r, "^You can't teleport now$")
	eq(r.W.AcceptSummon(), false, "refused")
	ok(not r.W.ride.summonAccepted, "not told as accepted")
	r.player.noTeleport = nil
	w:advance(1.5)
	U.accept(r)
	w:advance(14)
	mustSee(r, "^Pay  50")
	T.clean(w)
end))
