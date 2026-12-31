-- The settings page: every tick and choice changes what Hailstone does, stays after a /reload, and is the same in the game's own Options.
local T = ...
local H, eq, ok = T.H, T.eq, T.ok
local P = require("stories.lib")(T)
local U = require("lib.window")(T)
local press, sees, mustSee, soon, never = P.press, P.sees, P.mustSee, P.soon, P.never
local function test(name, fn) P.story("settings: " .. name, fn) end
local NYX, KAE, BOB, CAM, INA, JOSS, MIRA, ZED = "Nyx Hollow", "Kaelin Reed", "Bob Helper", "Cam Helper", "Ina Clicks", "Joss Clicks", "Mira Sol", "Zed Watcher"
local CREW = { BOB, CAM }
local TICKS = { "join", "leave", "thank", "chat", "accept", "reply", "want", "remind", "remove", "pause", "strip", "popups", "sound", "minimap", "names", "fade" }

local function win(c) return c.W.UIMod("UI.Window") end
local function openPage(c)
	if not c.W.UI.IsShown() then P.open(c, "Travel") end
	if c.W.UI.state.tab ~= "Options" then press(c, win(c).cog) end
	c.world:advance(0.5)
	mustSee(c, "^Window size$")
end
local function row(c, id)
	for _, f in ipairs(c.frames) do if rawget(f, "id") == id and rawget(f, "Load") and f:IsVisible() then return f end end
	error("no " .. id .. " on the page: " .. table.concat(c:visibleTexts(), " | "), 2)
end
-- what the game's own Options say about it
local function option(c, id)
	local label = row(c, id).label:GetText()
	for _, o in ipairs(c.settingsCats[1].set) do if o.name == label then return o end end
end
local function isOn(c, id)
	local o = option(c, id)
	return o and o.get()
end
-- on the page, with the mouse
local function set(c, id, on)
	openPage(c)
	if isOn(c, id) ~= on then press(c, row(c, id)) end
	eq(isOn(c, id), on, id)
	P.shut(c)
end
local function choose(c, id, value)
	openPage(c)
	local f = row(c, id)
	for _ = 1, 8 do if f.less:IsEnabled() then press(c, f.less) end end
	for _ = 1, 8 do if f.value:GetText() ~= value and f.more:IsEnabled() then press(c, f.more) end end
	eq(f.value:GetText(), value, id)
	P.shut(c)
end

test("each tick turns with a click, in the game's Options too, and stays after a /reload", function(w)
	local c = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:advance(20)
	openPage(c)
	local want = {}
	for _, id in ipairs(TICKS) do
		local o = option(c, id)
		ok(o, id .. " is in the game's Options")
		local was = o.get()
		press(c, row(c, id))
		eq(o.get(), not was, id .. " after a click")
		o.set(was)
		eq(o.get(), was, id .. " by the game's Options")
		press(c, row(c, id))
		want[id] = not was
	end
	c = P.reload(w, c)
	w:advance(5)
	openPage(c)
	for _, id in ipairs(TICKS) do eq(isOn(c, id), want[id], id .. " after a /reload") end
end)

test("each choice goes to both ends, no further, and stays after a /reload", function(w)
	local c = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:advance(20)
	openPage(c)
	for id, ends in pairs({ shards = { "Off", "10" }, group = { "Auto", "40" }, size = { "70%", "120%" } }) do
		local f = row(c, id)
		for _ = 1, 8 do press(c, f.less) end
		eq(f.value:GetText(), ends[1], id .. " at the low end")
		ok(not f.less:IsEnabled() and f.more:IsEnabled(), id .. ": only up")
		for _ = 1, 8 do press(c, f.more) end
		eq(f.value:GetText(), ends[2], id .. " at the high end")
		ok(f.less:IsEnabled() and not f.more:IsEnabled(), id .. ": only down")
	end
	c = P.reload(w, c)
	w:advance(5)
	openPage(c)
	eq(row(c, "shards").value:GetText(), "10", "shards") eq(row(c, "group").value:GetText(), "40", "group") eq(row(c, "size").value:GetText(), "120%", "size")
	eq(c.W.Drive.MaxGroup(), 40, "the group in use")
end)

-- a Warlock open at Ratchet and a rider; before(d, r) sets things first
local function pair(w, before, price)
	local d = P.warlock(w, NYX, "Ratchet", CREW)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(5)
	if before then before(d, r) end
	w:advance(20)
	return d, r
end
local function fly(w, d, r)
	soon(d, "^Summon Kaelin$", 60)
	P.summon(w, d, CREW)
	P.asked(r)
	P.accept(r)
	P.wait(w, 20, function() return r.player.zone == "The Barrens" end, "the rider lands")
	w:advance(4)
end
-- the tick beside a waiting rider on the Earn tab
local function yes(d)
	for _, f in ipairs(d.frames) do
		local b = rawget(f, "yes")
		if type(b) == "table" and b.IsVisible and b:IsVisible() then return b end
	end
end
local function toDrive(d) P.open(d, "Earn") d.world:advance(1) end

test("Auto-join after booking off: the game asks, the rider joins by hand", function(w)
	local d, r = pair(w, function(_, r) set(r, "join", false) end)
	P.book(r, "Ratchet", "^50|T")
	w:advance(15)
	eq(r.player.group, nil, "not in the group by itself")
	ok(r.player.pendingInvite, "the invite waits")
	set(r, "join", true)
end)

test("Auto-join after booking on: in the group without a click", function(w)
	local d, r = pair(w)
	P.book(r, "Ratchet", "^50|T")
	P.wait(w, 20, function() return r.player.group ~= nil end, "in the group")
end)

for _, on in ipairs({ true, false }) do
	test("Leave group after paying and the thank-you, " .. (on and "on" or "off"), function(w)
		local d, r = pair(w, function(d, r)
			set(r, "leave", on) set(r, "thank", on)
			set(d, "remove", false)
			toDrive(d)
		end)
		P.book(r, "Ratchet", "^50|T")
		fly(w, d, r)
		P.pay(r, d, 5000)
		w:advance(20)
		eq(r.player.group == nil, on, "out of the group")
		local n = 0
		for _, x in ipairs(w:whispersTo(NYX)) do if x.from == KAE and x.text:lower():find("thank") then n = n + 1 end end
		eq(n, on and 1 or 0, "thank-yous")
	end)
	test("Remove riders once paid, " .. (on and "on: the paid rider is out of the group" or "off"), function(w)
		local d, r = pair(w, function(d, r)
			set(r, "leave", false)
			set(d, "remove", on)
			toDrive(d)
		end)
		P.book(r, "Ratchet", "^50|T")
		fly(w, d, r)
		P.pay(r, d, 5000)
		for _ = 1, 6 do
			w:advance(5)
			local b = d.env.HailstoneDriveButton
			if b:IsVisible() and (sees(d, "^Thank Kaelin") or sees(d, "^Remove")) then press(d, b) end
		end
		eq(r.player.group == nil, on, "out of the group")
	end)
	test("Auto-accept riders, " .. (on and "on" or "off"), function(w)
		local d, r = pair(w, function(d) set(d, "accept", on) toDrive(d) end)
		P.book(r, "Ratchet", "^50|T")
		w:advance(15)
		eq(yes(d) ~= nil, not on, "the Warlock is asked")
		eq(r.player.group ~= nil, on, "in the group")
		if not on then
			press(d, yes(d))
			P.wait(w, 15, function() return r.player.group ~= nil end, "in the group after the yes")
		end
	end)
	test("Auto-reply to chat requests, " .. (on and "on" or "off"), function(w)
		local d = P.warlock(w, NYX, "Ratchet", CREW)
		set(d, "reply", on)
		w:addBot(ZED, { spot = "Orgrimmar", class = "ROGUE" })
		w:advance(5)
		w:chatFrom(ZED, "WTB summon to Ratchet", "CHANNEL", "Trade")
		w:advance(20)
		local said = w:whispersTo(ZED)
		eq(#said, on and 1 or 0, "whispers to who asked")
		if on then ok(said[1].text:find("^%[Hailstone%] I can summon you to Ratchet"), said[1].text) end
	end)
	test("Show offers from chat, " .. (on and "on" or "off"), function(w)
		local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:addBot(ZED, { spot = "Orgrimmar", class = "WARLOCK" })
		w:advance(20)
		set(c, "chat", on)
		w:chatFrom(ZED, "WTS summon to Ratchet 1g", "CHANNEL", "Trade")
		w:advance(3)
		P.open(c, "Travel")
		w:advance(2)
		eq(sees(c, "^Ratchet$"), on, "Ratchet in the list")
	end)
	test("Show nearby requests, " .. (on and "on" or "off"), function(w)
		local d = P.join(w, NYX, "WARLOCK", "Ratchet")
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		set(d, "want", on)
		P.ask(r, "Ratchet", 10000)
		w:advance(30)
		eq(sees(d, "^1 wants a summon$"), on, "the card")
	end)
	test("Remind riders to pay, " .. (on and "on" or "off"), function(w)
		local d, r = pair(w, function(d) set(d, "remind", on) toDrive(d) end)
		P.book(r, "Ratchet", "^50|T")
		fly(w, d, r)
		if r.player.trade then w:tradeCancel(r.player) end
		local saw
		for _ = 1, 70 do w:advance(1) saw = saw or sees(d, "^Remind Kaelin$") end
		eq(saw or false, on, "the Remind button")
	end)
	test("Pause when AFK, " .. (on and "on" or "off"), function(w)
		local d = P.warlock(w, NYX, "Ratchet", CREW)
		set(d, "pause", on)
		toDrive(d)
		d.player.afk = true
		d:fire("PLAYER_FLAGS_CHANGED", "player")
		w:advance(5)
		eq(d.W.Drive.IsPaused() or d.W.Drive.AutoPauseReason() ~= nil, on, "paused")
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(80)
		P.open(r, "Travel")
		w:advance(2)
		eq(sees(r, "^1 Warlock$"), not on, "riders see the place on offer")
		eq(sees(r, "^Paused$"), on, "or that it is paused")
	end)
	test("Small bar when closed, " .. (on and "on" or "off"), function(w)
		local d = P.warlock(w, NYX, "Ratchet", CREW)
		set(d, "strip", on)
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		P.shut(d)
		P.book(r, "Ratchet", "^50|T")
		w:advance(8)
		eq(P.bar(d), on, "the bar once somebody books")
	end)
	test("Minimap button, " .. (on and "on" or "off"), function(w)
		local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		set(c, "minimap", on)
		eq(c.env.HailstoneMinimapButton:IsShown() and true or false, on, "the button")
		c = P.reload(w, c)
		w:advance(5)
		eq(c.env.HailstoneMinimapButton:IsShown() and true or false, on, "the button after a /reload")
	end)
	test("Sounds, " .. (on and "on" or "off"), function(w)
		local d = P.warlock(w, NYX, "Ratchet", CREW)
		set(d, "accept", false)
		set(d, "sound", on)
		w:advance(3)
		local n = 0
		for _, f in ipairs({ "PlaySound", "PlaySoundFile" }) do
			local real = d.env[f]
			d.env[f] = function(...) n = n + 1 return real(...) end
		end
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		P.book(r, "Ratchet", "^50|T")
		w:advance(10)
		mustSee(d, "^Accept$")
		P.open(d, "Trips")
		eq(n > 0, on, "sounds heard: " .. n)
	end)
end

test("Low Soul Shard warning: at the number chosen, and never at Off", function(w)
	local d = P.warlock(w, NYX, "Ratchet", CREW)
	local function to(n)
		d.said_ = {}
		d.player.shards = n
		d:setBag(6265, n)
		d:fire("BAG_UPDATE_DELAYED")
		w:advance(2)
	end
	local function warned()
		for _, t in ipairs(d.said_ or {}) do if tostring(type(t) == "table" and t.text or t):find("Soul Shard") then return true end end
		return sees(d, "Soul Shards? left")
	end
	choose(d, "shards", "5")
	to(6) ok(not warned(), "nothing at 6")
	to(5) ok(warned(), "a word at 5")
	to(9)
	choose(d, "shards", "Off")
	to(2) ok(not warned(), "nothing at 2 when Off")
end)

test("Max group size 5: a sixth is not invited until somebody is gone", function(w)
	local d = P.warlock(w, NYX, "Ratchet", CREW)
	choose(d, "group", "5")
	toDrive(d)
	local rs = {}
	for i, n in ipairs({ "Ada Rider", "Ben Rider", "Cat Rider" }) do
		rs[i] = P.join(w, n, "WARRIOR", "Orgrimmar")
		w:advance(20)
		P.book(rs[i], "Ratchet", "^50|T")
		w:advance(12)
	end
	eq(#d.player.group.members, 5, "five in the group")
	eq(rs[3].player.group, nil, "the last one waits")
	press(rs[1], "^Cancel$")
	w:advance(1)
	if rs[1].player.group then w:leave("Ada Rider") end
	P.wait(w, 60, function() return rs[3].player.group ~= nil end, "the last one has the place")
end)

test("Pop-ups off: no card comes for a rider", function(w)
	local d, r = pair(w, function(d) set(d, "accept", false) set(d, "popups", false) end)
	P.book(r, "Ratchet", "^50|T")
	for _ = 1, 12 do
		w:advance(1)
		ok(not d.W.UI.ToastShowing(), "a card: " .. table.concat(d:visibleTexts(), " | "))
	end
end)

test("Pop-ups off: the rider is still accepted in the window, nothing is lost", function(w)
	local d, r = pair(w, function(d) set(d, "accept", false) set(d, "popups", false) end)
	P.book(r, "Ratchet", "^50|T")
	w:advance(12)
	toDrive(d)
	mustSee(d, "^Kaelin Reed$")
	press(d, yes(d))
	P.wait(w, 15, function() return r.player.group ~= nil end, "in the group")
end)

test("Pop-ups on: the same rider comes as a card", function(w)
	local d, r = pair(w, function(d) set(d, "accept", false) end)
	P.book(r, "Ratchet", "^50|T")
	P.wait(w, 12, function() return d.W.UI.ToastShowing() end, "a card")
	mustSee(d, "^Kaelin Reed$")
end)

-- a Warlock who hires and two signed-up clickers, the first without pop-ups
local function hiring(w)
	local d = P.hirer(w, NYX, "Ratchet", 50000, 10000)
	P.shut(d)
	local cs = {}
	for i, n in ipairs({ INA, JOSS }) do
		cs[i] = P.join(w, n, "PRIEST", "Ratchet")
		if i == 1 then set(cs[i], "popups", false) end
		P.open(cs[i], "Earn")
		press(cs[i], "^Sign up$")
		P.shut(cs[i])
	end
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.book(r, "Ratchet", "^5|T")
	for _ = 1, 20 do
		w:advance(1)
		if sees(d, "^Accept$") then press(d, "^Accept$") end
		if sees(cs[2], "^Click at Ratchet$") then break end
	end
	mustSee(cs[2], "^Click at Ratchet$")
	return d, cs[1]
end

test("Pop-ups off: a clicker's work does not come as a card", function(w)
	local _, i = hiring(w)
	ok(not i.W.UI.ToastShowing(), "a card: " .. table.concat(i:visibleTexts(), " | "))
end)

test("Pop-ups off: a clicker can still take the work in the window", function(w)
	local _, i = hiring(w)
	P.open(i, "Earn")
	w:advance(1)
	mustSee(i, "^Accept$")
	press(i, "^Accept$")
	soon(i, "^Per click$", 10)
end)

test("Pop-ups off: a paid trip asks for no thumb by itself", function(w)
	local d, r = pair(w, function(d, r) set(r, "popups", false) toDrive(d) end)
	P.book(r, "Ratchet", "^50|T")
	fly(w, d, r)
	P.pay(r, d, 5000)
	P.shut(r)
	for _ = 1, 15 do
		w:advance(1)
		ok(not r.W.UI.ToastShowing(), "a card: " .. table.concat(r:visibleTexts(), " | "))
	end
end)

test("Window size: the window stays on the screen, small and wide screens, also moved to a corner", function(w)
	for i, scr in ipairs({ { 1024, 768 }, { 1920, 1080 }, { 1365, 768 } }) do
		local c = P.join(w, ({ KAE, INA, JOSS })[i], "WARRIOR", "Orgrimmar", { screenW = scr[1], screenH = scr[2] })
		w:advance(20)
		openPage(c)
		local f, UIP = c.W.UI.state.win, c.env.UIParent
		local function inside(what)
			local k = f:GetEffectiveScale() / UIP:GetEffectiveScale()
			local l, b = f:GetLeft() * k, f:GetBottom() * k
			local r, t = l + f:GetWidth() * k, b + f:GetHeight() * k
			ok(l >= -1 and b >= -1 and r <= UIP:GetWidth() + 1 and t <= UIP:GetHeight() + 1, ("%s at %dx%d: %d,%d to %d,%d"):format(what, scr[1], scr[2], l, b, r, t))
			ok(c:onScreen(row(c, "size").less) and c:onScreen(win(c).close), what .. ": the buttons can be reached")
		end
		local last
		local s = row(c, "size")
		for _ = 1, 6 do press(c, s.less) inside("size " .. s.value:GetText()) end
		local small = f:GetWidth() * f:GetEffectiveScale()
		for _ = 1, 6 do press(c, s.more) inside("size " .. s.value:GetText()) end
		ok(f:GetWidth() * f:GetEffectiveScale() > small, "larger at 120%")
		P.shut(c)
	end
end)

test("the cog from each tab and back; closed on the page, the next opening is on Travel", function(w)
	local c = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:advance(20)
	for tab, name in pairs({ Travel = "Ride", Mages = "Food", Earn = "Drive", Trips = "Trips" }) do
		P.open(c, tab)
		press(c, win(c).cog)
		mustSee(c, "^Window size$")
		press(c, win(c).cog)
		eq(c.W.UI.state.tab, name, "back on " .. tab)
		never(c, "^Window size$")
		press(c, win(c).cog)
		P.open(c, tab)
		eq(c.W.UI.state.tab, name, "by the tab itself")
		press(c, win(c).cog)
		P.shut(c)
		c:slash("/hail")
		w:advance(1)
		never(c, "^Window size$")
		eq(c.W.UI.state.tab, "Ride", "opened again, fresh")
		c:slash("/hail options")
		w:advance(1)
		mustSee(c, "^Window size$")
		press(c, win(c).cog)
		eq(c.W.UI.state.tab, "Ride", "/hail options and back")
	end
end)

test("the page in a fight: ticks turn, the window opens and closes, nothing is refused", function(w)
	local d = P.warlock(w, NYX, "Ratchet", CREW)
	w:enterCombat(d)
	w:advance(1)
	P.open(d, "Earn")
	openPage(d)
	for _, id in ipairs(TICKS) do press(d, row(d, id)) press(d, row(d, id)) end
	for _, id in ipairs({ "shards", "group", "size" }) do press(d, row(d, id).more) press(d, row(d, id).less) end
	press(d, win(d).cog)
	P.shut(d)
	P.open(d, "Earn")
	openPage(d)
	w:leaveCombat(d)
	w:advance(3)
	press(d, win(d).cog)
	w:advance(1)
	mustSee(d, "^Stop$")
end)

test("every button of the page takes its own click, with hidden and blocked players", function(w)
	local d = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:advance(20)
	d.W.HideDriver("bad egg", true)
	d.W.Drive.Blacklist("Sly Fox")
	openPage(d)
	mustSee(d, "^1 hidden player$") mustSee(d, "^1 blocked player$")
	U.sweep(d, "settings")
end)

test("a hidden Warlock is gone from the list, counted on the page, and Unhide brings them back", function(w)
	local d = P.warlock(w, NYX, "Ratchet", CREW)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	openPage(r)
	never(r, "hidden player")
	P.shut(r)
	P.open(r, "Travel")
	w:advance(1)
	if not sees(r, "^Nyx Hollow$") then P.place(r, "Ratchet", 70) end
	P.menu(r, NYX, "^Hide$")
	r:hoverOn(win(r).cog) -- (the mouse goes on)
	w:advance(2)
	never(r, "^Nyx Hollow$")
	r = P.reload(w, r)
	w:advance(20)
	openPage(r)
	mustSee(r, "^1 hidden player$")
	press(r, "^Unhide$")
	never(r, "hidden player")
	P.shut(r)
	P.open(r, "Travel")
	w:advance(60)
	if not sees(r, "^Nyx Hollow$") then P.place(r, "Ratchet", 70) end
	mustSee(r, "^Nyx Hollow$")
end)

test("Hide player names: no name on any screen, the Mages found and the clickers too", function(w)
	local names = { NYX, BOB, CAM, KAE, MIRA, INA }
	local function none(c, where)
		c.world:advance(1.5)
		for _, n in ipairs(names) do
			if n ~= c.player.name then
				for _, part in ipairs({ n, n:match("^%S+") }) do ok(#c:findText("%f[%a]" .. part .. "%f[%A]") == 0, where .. " shows " .. part .. ": " .. table.concat(c:visibleTexts(), " | ")) end
			end
		end
	end
	w:addBot(MIRA, { spot = "Ratchet", class = "MAGE", level = 60 })
	local d = P.warlock(w, NYX, "Ratchet", CREW, nil, true)
	set(d, "names", true)
	for _, tab in ipairs({ "Earn", "Travel", "Trips" }) do P.open(d, tab) none(d, tab) end
	d.api.C_FriendList = { SetWhoToUi = function() end, SendWho = function() w:after(0.5, function() d:fire("WHO_LIST_UPDATE") end, d, "who") end,
		GetNumWhoResults = function() return 1, 1 end, GetWhoInfo = function() return { fullName = MIRA, level = 60, area = "The Barrens", filename = "MAGE" } end }
	P.open(d, "Mages")
	press(d, "^Find a Mage$")
	w:advance(1)
	mustSee(d, "^60  The Barrens$")
	none(d, "Find a Mage")
	press(d, "^Whisper$")
	w:botWhisper(MIRA, d, "ok")
	soon(d, "^Invite$", 3)
	none(d, "Find a Mage, replied")
	P.open(d, "Earn")
	press(d, "^Start$")
	set(d, "accept", false)
	w:advance(15)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.book(r, "Ratchet", "^50|T")
	w:advance(8)
	mustSee(d, "^Accept$")
	none(d, "the rider's card")
	press(d, "^Accept$")
	w:advance(10)
	none(d, "the small bar")
	P.open(d, "Earn")
	none(d, "Earn, open")
end)
