-- lua5.1 tests/tour.lua <flow> <out folder>: plays a flow by hand as the stories do, and writes each player's screen at every
-- step (tools/tour.py draws them and puts them on one page).
package.path = "tests/?.lua;" .. package.path
local want, dir = arg[1], arg[2]
local H = require("harness")
local draw = require("lib.draw")
local T = { H = H }
function T.eq(a, b, what) if a ~= b then error(("%s: expected %s, got %s"):format(what or "?", tostring(b), tostring(a)), 2) end end
function T.ok(v, what) if not v then error(what or "not so", 2) end return v end
function T.test(_, fn) fn() end
function T.clean(w)
	for _, e in ipairs(w.errors) do error("ERR " .. e, 0) end
	for _, e in ipairs(w.violations) do error("VIO " .. e, 0) end
end
local P = require("stories.lib")(T)
local press, soon, mustSee = P.press, P.soon, P.mustSee
local NYX, BOB, CAM, KAE, INA, JOSS, LYRA, MIRA = "Nyx Hollow", "Bob Helper", "Cam Helper", "Kaelin Reed", "Ina Clicks", "Joss Clicks", "Lyra Moss", "Mira Sol"

local steps = {}
-- one step: what happened, then { who, client }...
local function shot(text, ...)
	local s = { text = text }
	steps[#steps + 1] = s
	for i, x in ipairs({ ... }) do
		local file = ("%s_%02d_%d"):format(want, #steps, i)
		draw(H, x[2], dir .. "/" .. file .. ".txt")
		s[i] = { x[1], file }
	end
end

local FLOWS = {}

FLOWS.summon = { "A Warlock with friends sells a summon", function(w)
	local d = P.warlock(w, NYX, "Everlook", { BOB, CAM }, 5000, true)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	shot("Nyx stands at Everlook with two friends in the group. Both count as clickers by themselves.", { "Warlock", d })
	press(d, "^Start$")
	w:advance(20)
	P.open(r, "Travel")
	w:advance(1)
	shot("Nyx presses Start. Kaelin, in Orgrimmar, sees Everlook in the list.", { "Warlock", d }, { "Rider", r })
	P.book(r, "Everlook", "^50|T", true)
	soon(d, "^Summon Kaelin$", 20)
	shot("Kaelin presses the price. The invite goes out and is accepted by itself.", { "Warlock", d }, { "Rider", r })
	P.summon(w, d, { BOB, CAM })
	P.asked(r)
	shot("Nyx presses Summon Kaelin, the two friends click the portal, and the summon arrives.", { "Warlock", d }, { "Rider", r })
	P.accept(r)
	soon(r, "^Pay  50|T", 15)
	shot("Kaelin lands at Everlook and is asked to pay.", { "Warlock", d }, { "Rider", r })
	P.pay(r, d, 5000)
	soon(r, "^How was the trip%?$")
	shot("Paid through the normal trade window. Kaelin can leave a thumb.", { "Warlock", d }, { "Rider", r })
	press(r, "ThumbUp")
	press(r, "^Done$")
	w:advance(15)
	P.open(d, "Trips")
	shot("The sale is in the Warlock's Trips.", { "Warlock", d })
end }

FLOWS.hire = { "A Warlock alone hires clickers", function(w)
	local d = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:advance(20)
	P.open(d, "Earn")
	press(d, "^Hire$")
	local lock = d.W.UIMod("UI.Drive").lock
	P.price(d, lock.price, 50000)
	P.price(d, lock.pay, 10000)
	local a, b = P.join(w, INA, "PRIEST", "Ratchet"), P.join(w, JOSS, "ROGUE", "Ratchet")
	for _, c in ipairs({ a, b }) do P.open(c, "Earn") press(c, "^Sign up$") end
	shot("Nyx has nobody, so picks Hire: 5g a summon, 1g a click. Ina, also in Ratchet, signs up as a clicker.", { "Warlock", d }, { "Clicker", a })
	press(d, "^Start$")
	w:advance(5)
	P.shut(d)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.book(r, "Ratchet", "^5|T", true)
	soon(d, "^Accept$", 15)
	shot("Kaelin books. Nyx gets a card.", { "Warlock", d }, { "Rider", r })
	press(d, "^Accept$")
	soon(a, "^Click at Ratchet$", 12)
	shot("Nyx accepts. Everyone signed up in the zone is offered the job.", { "Clicker", a }, { "Rider", r })
	for _, c in ipairs({ a, b }) do soon(c, "^Accept$", 12) press(c, "^Accept$") w:advance(1) end
	soon(d, "^Summon Kaelin$", 40)
	P.open(d, "Earn")
	shot("Two clickers join, then the rider.", { "Warlock", d }, { "Clicker", a })
	P.summon(w, d, { INA, JOSS })
	P.asked(r)
	P.accept(r)
	P.wait(w, 20, function() return r.player.zone == "The Barrens" end, "lands")
	w:advance(4)
	P.pay(r, d, 50000)
	w:advance(2)
	shot("Kaelin was summoned and paid. Nyx now owes each clicker 1g.", { "Warlock", d }, { "Clicker", a })
	P.pay(d, a, 10000)
	w:advance(2)
	shot("Nyx presses Pay beside Ina's name.", { "Warlock", d }, { "Clicker", a })
end }

FLOWS.portal = { "A Mage sells a portal", function(w)
	local m = P.join(w, LYRA, "MAGE", "Orgrimmar")
	m:setBag(17032, 5)
	w:advance(20)
	P.open(m, "Earn")
	shot("Lyra picks the cities and the price.", { "Mage", m })
	press(m, "^Start$")
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.open(r, "Mages")
	w:advance(1)
	shot("Kaelin sees the offers under Mages.", { "Mage", m }, { "Rider", r })
	P.buy(r, "Undercity", true)
	soon(r, "^Pay  50|T", 15)
	shot("Booked and in the group. Kaelin pays first.", { "Mage", m }, { "Rider", r })
	P.pay(r, m, 5000)
	soon(m, "^Portal: Undercity$")
	shot("Paid. Lyra's button now casts the portal.", { "Mage", m }, { "Rider", r })
	press(m, "^Portal: Undercity$")
	w:advance(11)
	shot("The portal stands.", { "Mage", m }, { "Rider", r })
	P.through(w, r, "Undercity")
	w:advance(3)
	shot("Kaelin is in the Undercity.", { "Rider", r })
end }

local function who(c, list)
	local F = c.api.C_FriendList or {}
	c.api.C_FriendList = F
	F.SetWhoToUi = function() end
	F.SendWho = function() c.world:after(0.5, function() c:fire("WHO_LIST_UPDATE") end) end
	F.GetNumWhoResults = function() return #list, #list end
	F.GetWhoInfo = function(i) return list[i] end
end

FLOWS.find = { "No Mage has Hailstone", function(w)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	local m = w:addBot(MIRA, { spot = "Orgrimmar", class = "MAGE", acceptsInvites = true })
	w:advance(20)
	who(r, { { fullName = MIRA, level = 60, area = "Orgrimmar", filename = "MAGE" }, { fullName = "Tam Ridley", level = 52, area = "Orgrimmar", filename = "MAGE" } })
	P.open(r, "Mages")
	w:advance(1)
	shot("Nobody is selling a portal in Hailstone.", { "Rider", r })
	press(r, "^Find a Mage$")
	w:advance(1)
	shot("Find a Mage uses the game's own player search. Kaelin picks a city and a price.", { "Rider", r })
	press(r, "^Whisper$")
	w:advance(1)
	local said = w:whispersTo(MIRA)[1]
	w:botWhisper(MIRA, r, "sure, inv")
	w:advance(1)
	shot("One press, one whisper: \"" .. tostring(said and (said.text or said[1] or said) or "") .. "\". Mira answers.", { "Rider", r })
	press(r, "^Invite$")
	w:advance(3)
	shot("Mira is in the group. Pay opens the trade window.", { "Rider", r })
	local _ = m
end }

FLOWS.group = { "A group calls a Warlock", function(w)
	local ROCK = "Blackrock Mountain"
	local c = P.join(w, KAE, "WARRIOR", ROCK)
	P.bot(w, BOB, "PRIEST", ROCK)
	local x = P.join(w, CAM, "ROGUE", "Orgrimmar")
	w:group({ KAE, BOB, CAM })
	local d = P.join(w, NYX, "WARLOCK", ROCK)
	w:advance(20)
	P.open(c, "Travel")
	press(c, "^Call a Warlock$")
	shot("Kaelin and Bob are at the mountain, Cam is still in Orgrimmar.", { "Group leader", c })
	press(c, "^Call$")
	soon(d, "^Summon 1 player$", 12)
	shot("The call reaches Warlocks nearby.", { "Group leader", c }, { "Warlock", d })
	press(d, "^Accept$")
	soon(c, "^Will summon$", 5)
	press(c, "^Invite$")
	w:advance(3)
	P.open(d, "Travel")
	shot("Nyx is invited and sees who is missing.", { "Group leader", c }, { "Warlock", d })
	press(d, "^Summon$")
	w:advance(1)
	w:clickPortal(KAE) w:clickPortal(BOB)
	w:advance(2)
	P.accept(x)
	P.wait(w, 20, function() return x.player.zone == c.player.zone end, "lands")
	soon(c, "^Pay  1|T", 8)
	shot("Everyone is here. The leader pays.", { "Group leader", c }, { "Warlock", d })
end }

FLOWS.chat = { "An offer from Trade chat reaches riders everywhere", function(w)
	local ZED = "Zed Vale"
	P.join(w, INA, "PRIEST", "Orgrimmar")
	local r = P.join(w, KAE, "WARRIOR", "Everlook")
	P.bot(w, ZED, "WARLOCK", "Orgrimmar")
	w:advance(20)
	local list = r.player.channels -- (nobody outside a city hears Trade)
	for i = #list, 1, -1 do if list[i].name:find("^Trade") then table.remove(list, i) end end
	w:chatFrom(ZED, "1/2 WTS summon to Ratchet 1g pst", "CHANNEL", "Trade")
	P.open(r, "Travel")
	P.place(r, "Ratchet", 40)
	shot("Zed, without the addon, types \"1/2 WTS summon to Ratchet 1g pst\" in Trade in Orgrimmar. Ina is there with Hailstone. Kaelin, in Winterspring, sees the offer.", { "Rider", r })
	press(r, "^1|T")
	w:advance(1)
	shot("One press whispers Zed: \"" .. w:whispersTo(ZED)[1].text .. "\".", { "Rider", r })
end }

local flow = assert(FLOWS[want], "no flow " .. tostring(want))
local good, err = xpcall(function() P.story(want, flow[2]) end, function(e) return debug.traceback(tostring(e), 2) end)
if not good then print(want, err) end
local f = assert(io.open(dir .. "/" .. want .. ".lst", "wb"))
f:write(flow[1], "\n")
for _, s in ipairs(steps) do
	f:write(s.text)
	for _, x in ipairs(s) do f:write("\t", x[1], "\t", x[2]) end
	f:write("\n")
end
f:close()
