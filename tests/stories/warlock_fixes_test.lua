-- What the AI players found on the Warlock's side: each case failed once.
local T = ...
local eq, ok = T.eq, T.ok
local P = require("stories.lib")(T)
local story, press, sees, mustSee, soon, never = P.story, P.press, P.sees, P.mustSee, P.soon, P.never
local NYX, BOB, CAM, KAE = "Nyx Hollow", "Bob Helper", "Cam Helper", "Kaelin Reed"

local function lockUi(c) return c.W.UIMod("UI.Drive").lock end

-- typed the way a player does: no Enter, straight to the button
local function type_(box, text)
	box:SetFocus()
	box:SetText(text)
	local fn = box:GetScript("OnTextChanged")
	if fn then fn(box, true) end
end

story("a Warlock types a price and presses Start without Enter: riders see that price", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	press(d, "^Stop$")
	w:advance(1)
	type_(lockUi(d).price.gold, "1")
	type_(lockUi(d).price.silver, "0")
	P.start(d)
	w:advance(2)
	eq(d.W.Drive.char().price, 10000, "1g, not 1g 50s")
end)

story("a Warlock's clicker walks off but stays in the group: no rider can book, both are told", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	w.sight = function(a, b) return a.zone == b.zone and math.abs(a.x - b.x) < 0.05 end
	w:advance(3)
	never(d, "^Need %d clicker")
	w:move(CAM, "Orgrimmar")
	w:advance(4)
	mustSee(d, "Need 1 clicker")
	ok(d.W.Drive.CrewStops(), "no rider is taken")
	P.shut(d)
	w:advance(2)
	mustSee(d, "^1 of 2 clickers$")
	w:move(CAM, "Ratchet")
	w:advance(4)
	never(d, "Need 1 clicker")
end)

story("a Warlock always summons to where they stand, also with a place left over from before", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	press(d, "^Stop$")
	d.W.Drive.char().dest = "Everlook"
	P.start(d)
	w:advance(2)
	eq(d.W.Drive.Dest(), "Ratchet", "the place")
	mustSee(d, "^Ratchet")
end)

story("a rider who books is heard by the Warlock with the window shut", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.shut(d)
	local heard = 0
	local was = d.W.Sound
	d.W.Sound = function(which, ...) if which == "ping" then heard = heard + 1 end return was(which, ...) end
	P.book(r, "Ratchet", "^50|T")
	w:advance(5)
	ok(heard >= 1, "a ping")
end)

story("searching a zone's name lists its places", function(w)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	local found = {}
	for _, p in ipairs(r.W.SearchPlaces("winterspring", 9)) do found[p.name] = true end
	ok(found.Everlook, "Everlook in Winterspring")
	found = {}
	for _, p in ipairs(r.W.SearchPlaces("stv", 9)) do found[p.name] = true end
	ok(found["Booty Bay"], "Booty Bay in Stranglethorn")
end)

-- what the list on the Summon tab holds for these words
local function listed(r, text)
	local M = r.W.UIMod("UI.Ride")
	M.search:SetText(text)
	r.world:advance(0.5)
	local out = {}
	for _, i in ipairs(M.list.items) do out[i.place] = i end
	return out, #M.list.items
end

story("a zone typed with a space, in short, or with a slip brings its town and the Warlock there", function(w)
	local d = P.hirer(w, NYX, "Everlook", 5000, 1000)
	local r = P.join(w, KAE, "WARRIOR", "Ratchet")
	w:advance(20)
	r.W.UI.Open("Ride")
	w:advance(5)
	for _, t in ipairs({ "winterspring", "Winter Spring", "winter s", "winter-spring", "wintersprings", "wintrespring", "ws", "ever look", "evrelook" }) do
		local got = listed(r, t)
		ok(got.Everlook and got.Everlook.n == 1, "Everlook and its Warlock for " .. t)
	end
	for t, name in pairs({ ["durotar"] = "Orgrimmar", ["tirisfal"] = "Undercity", ["mul gore"] = "Thunder Bluff", ["grom gol"] = "Grom'gol", ["zul farrak"] = "Zul'Farrak", ["zulfarak"] = "Zul'Farrak", ["bootybay"] = "Booty Bay", ["dust wallow"] = "Brackenwall Village" }) do
		ok(listed(r, t)[name], name .. " for " .. t)
	end
	eq(select(2, listed(r, "xyzzyx")), 0, "nonsense finds nothing")
	eq(select(2, listed(r, "everlook")), 1, "a town's own name brings only the town")
	d.W.UI.Hide()
end)

story("every zone's name brings every place in it that is for my side", function(w)
	local r = P.join(w, KAE, "WARRIOR", "Ratchet")
	r.W.UI.Open("Ride")
	w:advance(60)
	for _, z in ipairs(r.W.PLACES) do
		if z.kind == "zone" then
			local got = listed(r, z.name)
			local gap = listed(r, (z.name:gsub("^(%a%a%a%a)(%a)", "%1 %2")))
			for _, t in ipairs(r.W.PLACES) do
				if t.zone == z.name and r.W.PlaceUsable(t) and r.W.Bounty.Place(t.name) == t.name then
					ok(got[t.name], t.name .. " for " .. z.name)
					ok(gap[t.name], t.name .. " for " .. z.name .. " with a space in it")
				end
			end
		end
	end
end)

story("a Warlock alone at first login: Start says what is missing", function(w)
	local d = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:advance(20)
	P.open(d, "Earn")
	w:advance(1)
	mustSee(d, "^0 of 2 here$")
	mustSee(d, "^Need 2 clickers$")
	never(d, "^Start$")
end)

-- Round two

story("a refusal in a fight says nothing about the next try after it", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	local W = d.W
	local function refused() d:fire("ADDON_ACTION_BLOCKED", "Hailstone", "UninviteUnit()") end
	d.player.combat = true
	local fight = W.InCombat()
	W.Try("kick", refused)
	d.player.combat = nil
	ok(fight, "in a fight")
	ok(W.IsBlocked("kick"), "it rests a moment")
	w:advance(6)
	ok(not W.IsBlocked("kick"), "and works again after it")
	W.Try("kick", refused)
	w:advance(600)
	ok(W.IsBlocked("kick"), "one refused in peace stays refused")
	d.env.SlashCmdList.HAILSTONE("retry")
	ok(not W.IsBlocked("kick"), "/hail retry")
end)

story("a new Warlock who picks Hire gets a price that leaves something", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	press(d, "^Stop$")
	w:advance(1)
	d.W.Drive.SetPrice(5000)
	press(d, "^Hire$")
	w:advance(1)
	never(d, "^Price too low$")
	eq(d.W.Drive.char().price, 30000, "3g")
	press(d, "^My group$")
	w:advance(1)
	eq(d.W.Drive.char().price, 5000, "back to the price before")
	d.W.Drive.SetPrice(10000)
	press(d, "^Hire$")
	eq(d.W.Drive.char().price, 10000, "a price of their own stays")
end)

story("somebody far down the road is not a clicker", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	local far = 30
	d.env.UnitDistanceSquared = function() return far * far, true end
	w:advance(4)
	never(d, "clickers? *$")
	ok(not d.W.Drive.CrewStops(), "30 yards is here")
	far = 80
	w:advance(4)
	ok(d.W.Drive.CrewStops(), "80 yards is not")
end)

story("Un'Goro finds its town", function(w)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	for _, q in ipairs({ "ungoro", "un'goro" }) do
		local hit = false
		for _, p in ipairs(r.W.SearchPlaces(q, 9)) do hit = hit or p.name == "Marshal's Refuge" end
		ok(hit, q)
	end
end)
