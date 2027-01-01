-- A trip that is done and paid puts itself away: nobody has to press Done. One that is not, stays.
local T = ...
local H, eq, ok = T.H, T.eq, T.ok
local P = require("stories.lib")(T)
local press, mustSee, soon, never = P.press, P.mustSee, P.soon, P.never
local function story(name, fn) P.story("closing: " .. name, fn) end
local NYX, KAE = "Nyx Hollow", "Kaelin Reed"
local CREW = { "Bob Helper", "Cam Helper" }

local function printed(c, text)
	for _, line in ipairs(c.chatLines) do if line:find(text, 1, true) then return true end end
	return false
end
local function landed(w)
	local d = P.warlock(w, NYX, "Everlook", CREW)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.book(r, "Everlook", "^50|T")
	soon(d, "^Summon Kaelin$", 20)
	P.summon(w, d, CREW)
	P.asked(r)
	P.accept(r)
	P.wait(w, 20, function() return r.player.zone == d.player.zone end, "the rider lands")
	w:advance(4)
	return d, r
end

story("paid in full: it says so, then it is gone, and the thumb still counts", function(w)
	local d, r = landed(w)
	P.pay(r, d, 5000)
	w:advance(1)
	mustSee(r, "^Paid$")
	w:advance(2)
	mustSee(r, "^Paid$")
	w:advance(5)
	never(r, "^Paid$") never(r, "^Done$")
	eq(r.W.ride, nil, "no trip any more")
	soon(r, "^How was the trip%?$")
	press(r, "ThumbUp")
	w:advance(2)
	ok(printed(d, "Kaelin Reed gave a thumb up"), "the Warlock hears of the thumb")
	P.open(r, "Trips")
	mustSee(r, "^Nyx Hollow$")
	eq(#w.errors, 0, "errors")
end)

story("with the window closed too", function(w)
	local d, r = landed(w)
	P.shut(r)
	P.pay(r, d, 5000)
	w:advance(8)
	eq(r.W.ride, nil, "no trip any more")
	never(r, "^Done$")
end)

story("part paid: it stays until the rest is there", function(w)
	local d, r = landed(w)
	P.pay(r, d, 2000)
	w:advance(20)
	ok(r.W.ride, "still there")
	mustSee(r, "30|T")
	P.pay(r, d, 3000)
	w:advance(8)
	eq(r.W.ride, nil, "gone once all is paid")
end)

story("a cancelled trade pays nothing and closes nothing", function(w)
	local d, r = landed(w)
	w:tradeCancel(r.player)
	w:advance(20)
	ok(r.W.ride, "still there")
	mustSee(r, "^Pay")
end)
