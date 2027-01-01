-- lua5.1 tests/scenes.lua <scene> <dump file>: plays a scene with the real window and writes what it shows (tools/draw.py draws it).
package.path = "tests/?.lua;" .. package.path
local scene, path = arg[1], arg[2]
local H = require("harness")
H.WITH_UI = true
local prep = require("lib.blizzard_ui")(H)
local draw = require("lib.draw")
local w = H.NewWorld()
if os.getenv("HAIL_LOCALE") then w:setLocale(os.getenv("HAIL_LOCALE")) end
local all = {}
local function add(name, o)
	o.prepare = function(_, client) prep(client) end
	o.faction = "Horde"
	o.money = o.money or 500000
	local c = w:addClient(name, o)
	c.W.Safe = function(where, fn, ...)
		local a = { ... }
		local ok, e = xpcall(function() return fn(unpack(a)) end, function(e) return tostring(e) end)
		if not ok then print("SAFE", name, where, e) end
		return ok, e
	end
	all[#all + 1] = c
	return c
end
local me = add("Kaelin Reed", { spot = scene:find("^mage") and "Orgrimmar" or scene:find("^lock") and "Ratchet" or "Orgrimmar",
	spells = scene:find("^mage") and { 11417, 11418, 11420 } or nil, class = scene:find("^mage") and "MAGE" or scene:find("^lock") and "WARLOCK" or "WARRIOR" })
local locks = {}
local function lock(name, spot, price)
	local d = add(name, { spot = spot, class = "WARLOCK" })
	d.W.Drive.SetPrice(price)
	locks[#locks + 1] = d
	return d
end
local PORTALS = { "Portal: Orgrimmar", "Portal: Undercity", "Portal: Thunder Bluff" }
local rider = not (scene:find("^mage") or scene:find("^lock"))
if rider then
	lock("Nyx Hollow", "Everlook", 10000)
	lock("Osric Vane", "Booty Bay", 4000)
	lock("Tilda Grimsby", "Gadgetzan", 7500)
	lock("Morra Blackreed", "Blackrock Mountain", 6000)
	if scene == "ride" or scene == "ride_hover" or scene == "ride_faded" or scene == "book" then
		lock("Ashe Winterfell", "Everlook", 12000)
		lock("Dorn Halloway", "Everlook", 10000)
		lock("Sable Quill", "Gadgetzan", 9000)
		lock("Ruk Bonemaw", "Tarren Mill", 15000)
		lock("Vesna Marsh", "Undercity", 20000)
	end
end
local mages = {}
if scene == "food" or scene == "mages" or scene == "ride" or scene == "ride_hover" or scene == "ride_faded" then
	for i, n in ipairs({ "Mira Sol", "Pim Cogwhistle", "Selwyn Frost" }) do
		local m = add(n, { spot = i == 2 and "Undercity" or "Orgrimmar", class = "MAGE", spells = { 11417, 11418, 11420 } })
		m:setBag(8079, 80) m:setBag(8076, 80) m:setBag(17032, 5)
		m.W.Ports.SetPrice(4000 + i * 1500)
		m.W.Eats.SetFee(3000 + i * 1000)
		mages[i] = m
	end
end
w:advance(20)
for _, m in ipairs(mages) do m.W.Ports.Open(true) m.W.Eats.SignUp() m.W.Eats.SetDelivering(true) end
for _, d in ipairs(locks) do d.W.Driver.SetOnline(true) end
if #locks > 0 then w:advance(20) end
local UI = me.W.UI
local TRIPS = { ["nyx hollow"] = { 212, 98, 140 }, ["dorn halloway"] = { 47, 91, 33 }, ["osric vane"] = { 8, 100, 6 } }
me.W.Votes.Of = function(key) local t = TRIPS[key] if t then return t[2], t[3] end end
me.W.UI.TripsWith = function(key) return key == "nyx hollow" and 3 or 0 end
me.W.db.favs["nyx hollow"] = true
me.W.db.helpSeen = { Ride = scene ~= "help", Drive = not scene:find("_help"), Food = true }
if scene == "food" then UI.Open("Food") w:advance(20) me:clickOn(me:findText("^Food and water$")[1])
elseif scene == "mages" then UI.Open("Food") w:advance(20)
elseif scene == "trips" then
	me.W.db.rides = { { at = 1767000000, dest = "Everlook", driver = "Nyx Hollow", price = 10000 }, { at = 1767090000, dest = "Undercity", driver = "Mira Sol", service = "portal", price = 5000 } }
	me.W.db.portalLog = { { 1767094000, "Orgrimmar", "Bob Stone", 5000 }, { 1767095000, nil, "Bob Stone", 1000 } }
	UI.Open("Trips")
elseif scene:find("^mage") or scene:find("^lock") or scene:find("^click") then
	local J, DR = me.W.Jobs, me.W.Drive
	if scene == "lock_hire" then
		DR.Roam = function() return true end
		DR.SetPrice(50000)
		J.Owed = function() return { { key = "bob helper", name = "Bob Helper", clicks = 2, owed = 20000 } } end
	end
	if scene == "click_on" then J.On = function() return true end end
	if scene == "click_job" then J.My = function() return { key = "nyx hollow", name = "Nyx Hollow", place = "Everlook", pay = 10000, clicks = 3, owed = 30000, paid = 0, joined = true } end end
	UI.Open("Drive")
elseif scene == "book" then
	UI.Open("Ride")
	w:advance(2)
	me:clickOn(me:findText("^Everlook$")[1])
	local o = UI.Offers("Everlook")[1]
	print("offer", o and o.state, o and o.key)
else UI.Open("Ride") end
if scene == "strip" then UI.Hide() end
if scene:find("^load") then -- (Warlocks are still coming in: nobody yet, two of them, a place that is open)
	me.W.Looking = function() return true end
	if scene ~= "load_some" then for k in pairs(me.W.drivers) do me.W.drivers[k] = nil end me.W.DriversSorted = function() return {} end
	else for i, k in ipairs({ "tilda grimsby", "morra blackreed" }) do me.W.drivers[k] = nil end end
	UI.Refresh(true)
	if scene == "load_place" then me.W.UIMod("UI.Ride").OpenPlace("Everlook") end
end
if scene == "options" then UI.OpenOptions() me.W.db.hidden = { ["bad egg"] = true, ["sly fox"] = true } end
if scene == "find_mage" or scene == "find_empty" then
	UI.Open("Food")
	w:advance(1)
	me:clickOn(me:findText("^Find a Mage$")[1])
	if scene == "find_mage" then
		local list = { { "Mira Sol", 60, "Orgrimmar" }, { "Pim Cogwhistle", 52, "Orgrimmar" }, { "Selwyn Frost", 44, "Orgrimmar" }, { "Tam Ridley", 60, "Orgrimmar" } }
		me.api.C_FriendList = {}
		local F = me.api.C_FriendList
		F.SendWho, F.SetWhoToUi = function() w:after(0.3, function() me:fire("WHO_LIST_UPDATE") end) end, function() end
		F.GetNumWhoResults = function() return #list end
		F.GetWhoInfo = function(i) return { fullName = list[i][1], level = list[i][2], area = list[i][3], filename = "MAGE" } end
		H.KNOWN_EVENTS.WHO_LIST_UPDATE = true
		me.W.FindMage.Search()
		w:advance(1)
		local rows = me.W.FindMage.List()
		me.W.FindMage.Whispered(rows[1]) rows[1].said = true
		me.W.FindMage.Whispered(rows[2])
		w:advance(6)
	end
end
if scene == "lock_crew" then
	for _, n in ipairs({ "Bob Helper", "Cam Helper" }) do w:addBot(n, { spot = "Ratchet", class = n:find("Bob") and "PRIEST" or "DRUID" }) end
	w:group({ "Kaelin Reed", "Bob Helper", "Cam Helper" })
	w:advance(2)
	UI.Refresh(true)
end
if scene == "lock_open" then me.W.Drive.SetOpt("sell", true) print("open", me.W.Driver.SetOnline(true)) end
w:advance(3)
if scene == "ride_hover" then w:advance(15) me:hoverOn(me:findText("^Everlook$")[1]) w:advance(0.5) end
if scene == "ride_faded" then w:advance(15) me:hoverOn(me:findText("^Everlook$")[1]) w:advance(1) me:moveMouse(5, 5) w:advance(2) end
if scene:find("^ride_zoom") or scene == "ride_place" then
	w:advance(15)
	if scene ~= "ride_place" then
		local at, a = UI.Map.PlaceXY("Booty Bay"), UI.Map.area
		local s = a:GetHeight() / 668
		local x, y = a:GetLeft() + a:GetWidth() / 2 + (at[1] - 0.5) * 1002 * s, a:GetTop() - at[2] * 668 * s
		me:moveMouse(x, y)
		for _ = 1, scene == "ride_zoom2" and 7 or 4 do me:wheel(x, y, 1) end
	else me:clickOn(me:findText("^Blackrock Mountain$")[1]) end
	w:advance(1)
end
if scene == "ask" then UI.Hide() me.W.Fire("DRIVE_OFFER", "Nyx Hollow", "") w:advance(1) end
if scene == "strip" then UI.Hide() w:advance(2) end
if scene == "card_job" then
	UI.Hide()
	local at = me.W.Now() + 28
	me.W.Jobs.Offer = function() return { key = "nyx hollow", name = "Nyx Hollow", place = "Everlook", mapID = 1452, pay = 10000, untilAt = at } end
	me.W.Fire("JOBS", "offer")
	w:advance(1)
end
if scene == "card_rider" then
	UI.Hide()
	me.W.UI.Card({ id = "x", class = "PALADIN", title = "Serah Vow", titleClass = "PALADIN", sub = "Wants a summon", right = me.W.UIMod("UI.Kit").Money(50000), buttons = { { "Accept" }, { "Decline" } } })
end
if scene == "card_vote" then
	UI.Hide()
	local V, t = me.W.Votes, { key = "nyx hollow", name = "Nyx Hollow", place = "Everlook", kind = "summon" }
	V.Can = function() return true end
	V.Trip = function() return t end
	me.W.Fire("VOTES")
end
if scene == "card_text" then UI.Hide() me.W.UI.Toast("Wuber is also on. Turn it off and reload?", "ask", nil, true, { { "Turn off" }, { "Not now" } }) end
if scene:find("^live") then
	for _, n in ipairs({ "Bob Helper", "Cam Helper" }) do w:addBot(n, { spot = "Everlook", class = n:find("Bob") and "PRIEST" or "DRUID" }) end
	local d = locks[1]
	w:group({ "Nyx Hollow", "Bob Helper", "Cam Helper" })
	w:advance(2)
	for _, n in ipairs({ "Bob Helper", "Cam Helper" }) do d.W.Drive.AddPlainHelper(n) end
	w:addBot("Serah Vow", { spot = "Gadgetzan", class = "PALADIN", acceptsInvites = true })
	d.W.Drive.Request("Serah Vow", "manual")
	w:advance(5)
	me.W.RequestRide("nyx hollow")
	w:advance(8)
	d.W.db.helpSeen = { Ride = true, Drive = true, Food = true }
	d.W.UI.Open("Drive")
	if scene == "live_wait" or scene == "live_drive" then w:advance(2) end
	if scene == "live_summon" or scene == "live_strip" then
		for _ = 1, 2 do
			d:clickOn(d.env.HailstoneDriveButton)
			w:advance(1)
			w:clickPortal("Bob Helper") w:clickPortal("Cam Helper")
			w:advance(3)
		end
	end
	if scene == "live_strip" then -- (the game's own summon box opens over the bar's place)
		local f = me.env.CreateFrame("Frame", "StaticPopup1", me.env.UIParent)
		me.W.Mod("UI.Kit").Panel(f)
		f:SetSize(320, 96) f:SetFrameStrata("DIALOG") f:SetPoint("TOP", 0, -135)
		me.W.UI.Hide() w:advance(1)
	end
	if scene == "live_drivestrip" then d.W.UI.Hide() w:advance(1) end
	if scene:find("drive") then me = d end
end
if scene:find("^call") then
	for _, n in ipairs({ "Bob Helper", "Cam Helper", "Dree Ashford" }) do w:addBot(n, { spot = n:find("Bob") and "Blackrock Mountain" or "Orgrimmar", class = n:find("Bob") and "PRIEST" or n:find("Cam") and "ROGUE" or "PALADIN" }) end
	w:move("Kaelin Reed", "Blackrock Mountain")
	w:group({ "Kaelin Reed", "Bob Helper", "Cam Helper", "Dree Ashford" })
	w:advance(3)
	if scene ~= "call_group" then UI.OpenCall(true) end
	if scene == "call_work" then
		me.W.Call.Job = function() return { place = "Blackrock Mountain", price = 10000, name = "Bob Helper" }, true end
		UI.Refresh(true)
	end
	if scene == "call_list" then
		local C, list = me.W.Call, { { "Nyx Hollow", 60, "Burning Steppes" }, { "Osric Vane", 52, "Blackrock Spire" }, { "Tilda Grimsby", 58, "Burning Steppes" } }
		C.Start()
		local s = C.State()
		s.whoAt, s.step, s.searched = me.W.Now() - 60, 1, "Blackrock Mountain"
		for i, x in ipairs(list) do s.found[me.W.Key(x[1])] = { key = me.W.Key(x[1]), name = x[1], n = i, level = x[2], area = x[3], yes = i == 3 or nil } end
		me.W.db.callAsked = { [me.W.Key("Nyx Hollow")] = me.api.time() }
		UI.Refresh(true)
		w:advance(1)
	end
end
if scene:find("^test_") then -- /hail test
	me.api.SlashCmdList.HAILSTONE("test")
	local role = ({ test_rider = "Rider", test_lock = "Warlock", test_mage = "Mage", test_click = "Clicker", test_on = "Clicker", test_group = "Group", test_called = "Called Warlock", test_want = "Requested Warlock", test_all = "All pop-ups", test_over = "All pop-ups", test_none = "Rider", test_looking = "Rider", test_found = "Rider", test_lockmap = "Requested Warlock" })[scene]
	me:clickOn(me.env.HailstoneTest.roles[role])
	w:advance(1)
	if role == "Mage" then me:clickOn(me:findText("^Start$")[1]) w:advance(8) end
	if role == "Warlock" then
		for _, n in ipairs({ "Bob Helper", "Cam Helper" }) do me.W.Drive.AddPlainHelper(n) end
		me.W.Drive.SetOpen(true)
		w:advance(7)
		me.W.Drive.Invite(me.W.Drive.Sorted()[1])
		w:advance(15)
	end
	if role == "Clicker" and scene == "test_on" then me:clickOn(me:findText(me.W.L["Sign up"], false, true)[1]) end
	if role == "Clicker" and scene ~= "test_on" then me.W.Jobs.SetOn(true) UI.Hide() w:advance(6) end
	if role == "Group" then UI.OpenCall(true) end
	if role == "Requested Warlock" then w:advance(2) end
	if scene == "test_lockmap" then UI.Open("Drive") end
	if scene == "test_over" then UI.Open("Ride") end
	if scene == "test_none" or scene == "test_looking" or scene == "test_found" then
		me.W.UIMod("UI.Ride").OpenPlace("Kargath")
		if scene ~= "test_none" then me.W.Bounty.Pin("Kargath", 15000) UI.Refresh(true) w:advance(3) end
		if scene == "test_found" then UI.Hide() w:advance(7) end
	end
	w:advance(1)
end
if scene == "ride" then w:advance(15) end
for _, e in ipairs(w.errors) do print("ERR", e) end
for _, e in ipairs(w.violations) do print("VIO", e) end
draw(H, me, path)
