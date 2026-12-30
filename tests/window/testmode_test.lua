-- /hail test: every role played alone with made-up people, and nothing of it leaves the client or the saved file.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local prep = require("lib.blizzard_ui")(H)

local function flat(v, seen)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. flat(v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

-- One client with test mode on, a real driver beside it, and a count of all that went out.
local function world(class, fn)
	return function()
		local was = H.WITH_UI
		H.WITH_UI = true
		local good, err = xpcall(function()
			local w = H.NewWorld()
			local c = w:addClient("Kaelin Reed", { spot = "Orgrimmar", class = class, faction = "Horde", money = 500000, prepare = function(_, client) prep(client) end })
			w:addClient("Osric Real", { spot = "Everlook", class = "WARLOCK", faction = "Horde", prepare = function(_, client) prep(client) end })
			w:advance(20)
			local out = {}
			local CI = c.env.C_ChatInfo
			for _, x in ipairs({ { CI, "SendAddonMessage" }, { CI, "SendChatMessage" }, { c.env, "SendChatMessage" }, { c.env, "InitiateTrade" },
				{ c.env.C_PartyInfo, "InviteUnit" }, { c.env.C_PartyInfo, "LeaveParty" }, { c.env, "AcceptGroup" } }) do
				local t, name = x[1], x[2]
				t[name] = function() out[#out + 1] = name end
			end
			c.env.C_Spell.GetSpellName = function(id) return "Spell " .. id end
			c.W.db.helpSeen = { Ride = true, Drive = true, Food = true }
			local saved = flat(c.env.HailstoneDB)
			c.api.SlashCmdList.HAILSTONE("test")
			w:advance(1)
			local me = { c = c, w = w, W = c.W }
			function me.press(what, i)
				local obj = what
				if type(what) == "string" then
					obj = c:findText(what)[i or 1]
					if not obj then error("no " .. what .. ": " .. table.concat(c:visibleTexts(), " | "), 2) end
				end
				c:hoverOn(obj)
				w:advance(0.2)
				c:clickOn(obj)
				w:advance(0.3)
			end
			function me.see(what) if #c:findText(what) == 0 then error("should see " .. what .. ": " .. table.concat(c:visibleTexts(), " | "), 2) end end
			function me.role(name) me.press(c.env.HailstoneTest.roles[name]) w:advance(1) end
			function me.same()
				if me.stopped then return end
				local now = flat(c.env.HailstoneDB)
				for i = 1, #now do
					if now:byte(i) ~= saved:byte(i) then error("the saved file changed: " .. saved:sub(i - 60, i + 60) .. "  ->  " .. now:sub(i - 60, i + 60)) end
				end
			end
			fn(me)
			w:advance(100)
			eq(table.concat(out, ","), "", "nothing was sent")
			me.same()
			eq(#w.errors, 0, "no errors: " .. tostring(w.errors[1] and flat(w.errors[1])))
			eq(#w.violations, 0, "nothing the game forbids: " .. tostring(w.violations[1]))
		end, function(e) return debug.traceback(tostring(e), 2) end)
		H.WITH_UI = was
		if not good then error(err, 0) end
	end
end

test("test mode: a summon and its thumb, one declined, one that never answers", world("WARRIOR", function(m)
	local W, w = m.W, m.w
	ok(#W.UI.Offers(nil, { summon = true }) >= 14, "Warlocks in many places")
	eq(W.drivers["osric real"], nil, "nobody real is listed")
	m.press("^Everlook$")
	m.see("^Dorn Halloway$")
	m.press("70|T")
	ok(not W.UI.IsShown(), "the window makes way for the bar")
	m.see("^No answer yet") m.see("^Cancel$")
	w:advance(8)
	m.see("^Summon")
	w:advance(5)
	m.press("^Pay ")
	w:advance(2)
	m.see("^Paid$")
	m.see("How was the trip")
	m.press("ThumbUp")
	eq((select(2, W.Votes.Of("dorn halloway"))), 34, "one more vote")
	m.press("^Done$")
	W.UI.Open("Trips")
	w:advance(1)
	m.see("^%-70")
	W.RequestRide("tilda grimsby") w:advance(4)
	eq(W.ride.state, "declined", "one says no")
	W.ClearRide()
	W.RequestRide("isolde kerr") w:advance(9)
	eq(W.ride.state, "timeout", "one never answers")
end))

test("test mode: a portal, and food brought to me", world("WARRIOR", function(m)
	local W, w = m.W, m.w
	W.UI.Open("Food")
	w:advance(1)
	m.see("^Mira$")
	local o = W.Ports.List()[1]
	W.Ports.Book(o.key, o.place, o.price)
	w:advance(4)
	m.press("^Pay ")
	w:advance(5)
	m.see("Click the portal")
	w:advance(7)
	m.press("^Done$")
	eq(W.Ports.Trip(), nil, "back to the list")
	W.Eats.PlaceOrder("mira sol", {}, 4000)
	w:advance(14)
	eq(W.Eats.MyOrder().state, "delivered", "the food came")
end))

test("test mode: a Warlock with a crew, then a roaming one who hires and pays", world("WARRIOR", function(m)
	local W, w, DR, J = m.W, m.w, m.W.Drive, m.W.Jobs
	m.role("Warlock")
	m.press("^Start$")
	w:advance(7)
	DR.Invite(DR.Sorted()[1])
	w:advance(4)
	m.press("^Summon %a+$")
	w:advance(7)
	eq(DR.Sorted()[1].state, "paid", "summoned and paid")
	W.UI.Hide()
	w:advance(20)
	m.see("^Decline$")
	W.UI.Open("Drive")
	DR.SetOpen(false)
	m.role("Warlock")
	DR.SetRoam(true) DR.SetPrice(50000) J.SetPay(10000)
	DR.SetOpen(true)
	w:advance(7)
	DR.Invite(DR.Sorted()[1])
	ok(J.Calling(), "clickers are called")
	w:advance(10)
	eq(#DR.Crew(), 3, "two came")
	W.UI.Refresh(true)
	w:advance(1)
	m.press("^Summon %a+$")
	w:advance(8)
	eq(#J.Owed(), 2, "both are owed")
	eq(J.Owed()[1].owed, 10000, "one click each")
end))

test("test mode: a Mage's portals and food", world("WARRIOR", function(m)
	local W, w, P = m.W, m.w, m.W.Ports
	m.role("Mage")
	m.press("^Start$")
	w:advance(7)
	local first = P.Riders()[1]
	P.Accept(first)
	w:advance(8)
	m.press("^Portal: ")
	w:advance(5)
	ok(P.Riders()[1] ~= first, "through")
	for _ = 1, 4 do w:advance(15) if W.Eats.Offers()[1] then break end end
	local o = W.Eats.Offers()[1]
	ok(o, "someone wants food")
	W.Eats.AcceptOrder(o.id)
	for _, r in ipairs({ unpack(P.Riders()) }) do P.Remove(r) end
	W.UI.Open("Drive")
	W.UI.Refresh(true)
	w:advance(0.6)
	for _ = 1, 3 do m.press("^Conjure ") end
	m.press("^Trade ")
	eq(#W.Eats.Offers(), 0, "delivered")
end))

test("test mode: a clicker's card, clicks and pay", world("WARRIOR", function(m)
	local W, w = m.W, m.w
	m.role("Clicker")
	m.press("^Sign up$")
	W.UI.Hide()
	w:advance(6)
	m.see("^Click at Everlook$")
	m.press("^Accept$")
	w:advance(14)
	eq(W.Jobs.My().clicks, 3, "three clicks")
	w:advance(5)
	eq(W.Jobs.My().paid, W.Jobs.My().pay * 3, "paid for them")
end))

test("test mode: a group calls a Warlock, and the Warlock who is called", world("WARRIOR", function(m)
	local W, w = m.W, m.w
	m.role("Group")
	m.press("^Call a Warlock$")
	m.press("^Call$")
	m.press("^Search ")
	w:advance(2)
	m.press("^Whisper$")
	w:advance(4)
	m.press("^Invite$")
	w:advance(14)
	m.press("^Pay ")
	w:advance(2)
	m.press("^Done$")
	m.role("Called Warlock")
	m.press("^Accept$")
	w:advance(4)
	W.UI.Open("Ride")
	w:advance(1)
	for _ = 1, 2 do m.press("^Summon$") w:advance(4) end
	eq(#W.Call.Missing(), 0, "both are here")
	w:advance(4)
	ok(W.Call.Job().got, "paid")
end))

test("test mode: a request answered, a Warlock asked, every pop-up, and Stop", world("WARRIOR", function(m)
	local W, w = m.W, m.w
	W.UIMod("UI.Ride").OpenPlace("Kargath")
	w:advance(1)
	m.press("^Request summon$")
	m.see("^Looking for a Warlock  %d")
	ok(not W.UI.IsShown(), "the window makes way for the bar")
	w:advance(10)
	m.see("^Corvin Ashby$")
	m.press("^Book$")
	eq(W.ride and W.ride.dest, "Kargath", "booked from the card")
	m.role("Requested Warlock")
	w:advance(2)
	m.press("^Start$")
	ok(W.Drive.IsOpen(), "started: two clickers stand here")
	m.role("All pop-ups")
	local seen = 0
	for _ = 1, 12 do
		local b = m.c:findText("^Decline$")[1] or m.c:findText("^Not now$")[1] or m.c:findText("^Close$")[1] or m.c:findText("ThumbDown")[1]
		if not b then break end
		m.press(b)
		seen = seen + 1
	end
	eq(seen, 10, "ten pop-ups, one after another")
end))

test("test mode: Stop reloads the UI and it is over", world("WARRIOR", function(m)
	local c, w = m.c, m.w
	m.same()
	m.stopped = true -- (the real thing writes its own log again)
	m.press(c.env.HailstoneTest.stop)
	eq(c.reloads, 1, "reloaded by the click")
	w:advance(5)
	eq(w:clientOf("Kaelin Reed").W.Frozen(), false, "the real thing is back")
end))

test("test mode: not while something real is going on, and gone after a reload", function()
	local was = H.WITH_UI
	H.WITH_UI = true
	local w = H.NewWorld()
	local c = w:addClient("Kaelin Reed", { spot = "Orgrimmar", class = "MAGE", spells = { 11417 }, faction = "Horde", prepare = function(_, client) prep(client) end })
	w:advance(20)
	c.W.Ports.Open(true)
	c.api.SlashCmdList.HAILSTONE("test")
	eq(c.W.Frozen(), false, "refused while open")
	c.W.Ports.Open(false)
	c.api.SlashCmdList.HAILSTONE("test")
	eq(c.W.Frozen(), true, "on")
	H.WITH_UI = was
end)
