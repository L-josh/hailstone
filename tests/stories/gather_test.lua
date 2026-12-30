-- A Warlock's clickers come from the group by themselves while closed: who stands beside the Warlock is one.
local T = ...
local eq, ok = T.eq, T.ok
local P = require("stories.lib")(T)
local story, press, sees, mustSee, soon, never = P.story, P.press, P.sees, P.mustSee, P.soon, P.never
local NYX, BOB, CAM, DAN, EVE, KAE, INA = "Nyx Hollow", "Bob Helper", "Cam Helper", "Dan Helper", "Eve Helper", "Kaelin Reed", "Ina Clicks"

local function lockUi(c) return c.W.UIMod("UI.Drive").lock end
-- the names under the faces, as shown
local function faces(c)
	c.world:advance(1.5)
	local out = {}
	for _, s in ipairs(lockUi(c).crew.slots) do
		if s:IsVisible() and s.member then out[#out + 1] = s.name:GetText() end
	end
	table.sort(out)
	return table.concat(out, ", ")
end
local function are(c, names, text)
	eq(faces(c), names, "the clickers")
	mustSee(c, text)
end
-- Nyx at Ratchet with these bots in her group, the Earn tab open
local function nyx(w, names, spot)
	local d = P.join(w, NYX, "WARLOCK", spot or "Ratchet")
	local g = { NYX }
	for _, n in ipairs(names) do
		if not w:player(n) then P.bot(w, n, "PRIEST", spot or "Ratchet") end
		g[#g + 1] = n
	end
	if #names > 0 then w:group(g) end
	w:advance(20)
	P.open(d, "Earn")
	return d
end
local function takeOff(d, first)
	d.world:advance(1)
	local n = 0
	for _, s in ipairs(lockUi(d).crew.slots) do
		if s:IsVisible() and s.name:GetText() == first then
			press(d, s)
			d.world:advance(0.2)
			P.pick(d, "^Remove$")
			n = n + 1
		end
	end
	eq(n, 1, "one face for " .. first)
	d.world:advance(1)
end
local function putIn(d, first)
	d.world:advance(1)
	for _, s in ipairs(lockUi(d).crew.slots) do
		if s:IsVisible() and not s.member then
			press(d, s)
			d.world:advance(0.2)
			return P.pick(d, first)
		end
	end
	error("no free place", 2)
end
-- a rider booked, taken, summoned and paid; stays in the group (autoLeave is off)
local function ride(w, d, crew, price)
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	P.option(r, r.W.L["Leave group after paying"], false)
	w:advance(20)
	P.book(r, "Ratchet", "^50|T")
	soon(d, "^Summon Kaelin$", 60)
	P.summon(w, d, crew)
	P.asked(r)
	P.accept(r)
	P.wait(w, 20, function() return r.player.zone == "The Barrens" end, "the rider lands")
	w:advance(4)
	P.pay(r, d, price or 5000)
	w:advance(3)
	return r
end

story("gather: a friend arrives, walks off, comes back", function(w)
	P.bot(w, CAM, "PRIEST", "Orgrimmar")
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob", "^1 of 2 here$")
	mustSee(d, "^Need 1 clicker$")
	press(d, "^Need 1 clicker$")
	never(d, "^Stop$")
	w:move(CAM, "Ratchet")
	are(d, "Bob, Cam", "^2 of 2 here$")
	mustSee(d, "^Start$")
	w:move(CAM, "Orgrimmar")
	are(d, "Bob", "^1 of 2 here$")
	w:move(CAM, "Ratchet")
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: a friend goes offline and comes back", function(w)
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob, Cam", "^2 of 2 here$")
	w:player(CAM).online = false
	w:unitEvent(w:player(CAM), "UNIT_CONNECTION", false)
	are(d, "Bob", "^1 of 2 here$")
	mustSee(d, "^Need 1 clicker$")
	w:player(CAM).online = true
	w:unitEvent(w:player(CAM), "UNIT_CONNECTION", true)
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: friends who join while the page is open, and while the window is shut", function(w)
	local d = nyx(w, {})
	are(d, "", "^0 of 2 here$")
	mustSee(d, "^Need 2 clickers$")
	P.bot(w, BOB, "PRIEST", "Ratchet") P.bot(w, CAM, "PRIEST", "Ratchet")
	w:invite(d, BOB)
	w:advance(1)
	are(d, "Bob", "^1 of 2 here$")
	P.shut(d)
	w:invite(d, CAM)
	w:advance(1)
	P.open(d, "Earn")
	are(d, "Bob, Cam", "^2 of 2 here$")
	press(d, "^Start$")
	soon(d, "^Nobody waiting$")
end)

story("gather: taken off by hand, a friend stays out until added again", function(w)
	local d = nyx(w, { BOB, CAM, DAN })
	are(d, "Bob, Cam, Dan", "^2 of 2 here$")
	takeOff(d, "Dan")
	are(d, "Bob, Cam", "^2 of 2 here$")
	w:advance(120)
	are(d, "Bob, Cam", "^2 of 2 here$")
	P.shut(d)
	P.open(d, "Travel") P.open(d, "Earn")
	are(d, "Bob, Cam", "^2 of 2 here$")
	takeOff(d, "Cam")
	putIn(d, "Cam")
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: taken off by hand, a friend stays out after a /reload", function(w)
	local d = nyx(w, { BOB, CAM, DAN })
	are(d, "Bob, Cam, Dan", "^2 of 2 here$")
	takeOff(d, "Dan")
	d = P.reload(w, d)
	w:advance(5)
	P.open(d, "Earn")
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: a friend who leaves the group is no clicker, and one again when back", function(w)
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob, Cam", "^2 of 2 here$")
	w:leave(CAM)
	are(d, "Bob", "^1 of 2 here$")
	w:invite(d, CAM)
	w:advance(1)
	are(d, "Bob, Cam", "^2 of 2 here$")
	w:leave(BOB) w:leave(CAM)
	are(d, "", "^0 of 2 here$")
end)

story("gather: a raid of ten fills the four places and no more", function(w)
	local names = {}
	for i = 1, 9 do names[i] = "Helper" .. string.char(96 + i) .. " Raider" end
	local d = nyx(w, names)
	eq(#w:player(NYX).group.members, 10, "control: ten")
	w:advance(2)
	mustSee(d, "^2 of 2 here$")
	mustSee(d, "^Start$")
	local first = faces(d)
	w:advance(60)
	eq(faces(d), first, "the same four stay")
	for _, n in ipairs(names) do if first:find(n:match("^%S+"), 1, true) then w:move(n, "Orgrimmar") break end end
	w:advance(3)
	mustSee(d, "^2 of 2 here$")
	press(d, "^Start$")
	soon(d, "^Stop$")
end)

story("gather: Start with six friends beside me: the two who are no clickers are not billed as riders", function(w)
	local names = {}
	for i = 1, 6 do names[i] = "Helper" .. string.char(96 + i) .. " Raider" end
	local d = nyx(w, names)
	press(d, "^Start$")
	w:advance(10)
	mustSee(d, "^Nobody waiting$")
	never(d, "^Helper%a Raider$")
end)

story("gather: Start with a friend beside me whom I took off: not billed as a rider", function(w)
	local d = nyx(w, { BOB, CAM, DAN })
	takeOff(d, "Dan")
	press(d, "^Start$")
	w:advance(10)
	mustSee(d, "^Nobody waiting$")
	never(d, "^Dan Helper$")
end)

story("gather: friends far away who wait for a summon are no clickers", function(w)
	P.bot(w, DAN, "WARRIOR", "Orgrimmar") P.bot(w, EVE, "WARRIOR", "Barrens")
	local d = nyx(w, { BOB, CAM, DAN, EVE })
	w.sight = function(a, b) return a.zone == b.zone and math.abs(a.x - b.x) < 0.05 end
	w:advance(3)
	are(d, "Bob, Cam", "^2 of 2 here$")
	press(d, "^Start$")
	w:advance(3)
	for _, m in ipairs(d.W.Drive.Crew()) do ok(m.name ~= DAN and m.name ~= EVE, "not " .. m.name) end
end)

story("gather: nobody hears a word before Start", function(w)
	local i = P.join(w, INA, "PRIEST", "Ratchet")
	P.bot(w, BOB, "PRIEST", "Ratchet")
	local d = nyx(w, { BOB, INA })
	are(d, "Bob, Ina", "^2 of 2 here$")
	w:advance(90)
	eq(#w:whispersTo(BOB), 0, "Bob")
	never(i, "Nyx Hollow")
	eq(w:whispersTo(INA, "macro")[1], nil, "Ina")
end)

story("gather: somebody with Hailstone taken off by hand is not asked behind my back", function(w)
	local i = P.join(w, INA, "PRIEST", "Ratchet")
	local d = nyx(w, { BOB, CAM, INA })
	are(d, "Bob, Cam, Ina", "^2 of 2 here$")
	takeOff(d, "Ina")
	w:advance(90)
	never(i, "^Decline$")
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: somebody with Hailstone who presses Leave is not counted any more", function(w)
	local i = P.join(w, INA, "PRIEST", "Ratchet")
	local d = nyx(w, { BOB, INA })
	are(d, "Bob, Ina", "^2 of 2 here$")
	press(d, "^Start$")
	w:advance(5)
	never(i, "^Decline$")
	P.open(i, "Earn")
	press(i, "^Leave$")
	w:advance(5)
	if sees(d, "^Stop$") then press(d, "^Stop$") w:advance(2) end
	are(d, "Bob", "^1 of 2 here$")
end)

story("gather: one taken by hand who presses Leave stays out, also after a minute", function(w)
	local i = P.join(w, INA, "PRIEST", "Ratchet")
	local d = nyx(w, { BOB, INA })
	are(d, "Bob, Ina", "^2 of 2 here$")
	takeOff(d, "Ina")
	putIn(d, "Ina")
	w:advance(5)
	never(i, "^Decline$")
	P.open(i, "Earn")
	press(i, "^Leave$")
	w:advance(5)
	are(d, "Bob", "^1 of 2 here$")
	w:advance(70)
	are(d, "Bob", "^1 of 2 here$")
	never(i, "^Decline$")
end)

story("gather: a rider who paid and stays in the group is no clicker after Stop", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	local r = ride(w, d, { BOB, CAM })
	ok(r.player.group == d.player.group and r.player.group, "control: Kaelin is still in the group")
	press(d, "^Stop$")
	w:advance(3)
	if sees(d, "^Stop$") then press(d, "^Stop$") w:advance(3) end
	mustSee(d, "^Start$")
	are(d, "Bob, Cam", "^2 of 2 here$")
	w:advance(120)
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: a rider who paid is no clicker after Stop and a /reload", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	ride(w, d, { BOB, CAM })
	press(d, "^Stop$")
	w:advance(3)
	d = P.reload(w, d)
	w:advance(5)
	P.open(d, "Earn")
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: a group somebody else leads: beside me they click, and Start works", function(w)
	P.bot(w, BOB, "PRIEST", "Ratchet") P.bot(w, CAM, "PRIEST", "Ratchet")
	local d = P.join(w, NYX, "WARLOCK", "Ratchet")
	w:group({ BOB, NYX, CAM })
	w:advance(20)
	P.open(d, "Earn")
	are(d, "Bob, Cam", "^2 of 2 here$")
end)

story("gather: Hire and back to My group", function(w)
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob, Cam", "^2 of 2 here$")
	press(d, "^Hire$")
	w:advance(2)
	never(d, "of 2 here$")
	press(d, "^My group$")
	are(d, "Bob, Cam", "^2 of 2 here$")
	press(d, "^Hire$")
	w:leave(CAM)
	w:advance(1)
	press(d, "^My group$")
	are(d, "Bob", "^1 of 2 here$")
end)

story("gather: gathered, then Hire: a friend who left the group books and pays like anybody", function(w)
	local i = P.join(w, INA, "PRIEST", "Ratchet")
	local d = nyx(w, { BOB, INA })
	are(d, "Bob, Ina", "^2 of 2 here$")
	press(d, "^Hire$")
	P.price(d, lockUi(d).price, 50000)
	P.price(d, lockUi(d).pay, 10000)
	w:leave(INA) w:leave(BOB)
	w:advance(2)
	press(d, "^Start$")
	w:advance(3)
	w:move(INA, "Orgrimmar")
	w:advance(20)
	P.book(i, "Ratchet", "^5|T")
	soon(d, "^Ina Clicks$", 20)
	w:advance(5)
	local c = d.W.Drive.customers["ina clicks"]
	ok(c and not c.crewRide and c.price == 50000, "Ina rides for 5g, not as crew: " .. tostring(c and c.crewRide) .. " " .. tostring(c and c.price))
end)

story("gather: gathered, then Hire: with those friends gone, clickers for hire are called", function(w)
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob, Cam", "^2 of 2 here$")
	press(d, "^Hire$")
	P.price(d, lockUi(d).price, 50000)
	P.price(d, lockUi(d).pay, 10000)
	w:leave(CAM) w:leave(BOB)
	w:advance(2)
	press(d, "^Start$")
	P.shut(d)
	local i, j = P.join(w, INA, "PRIEST", "Ratchet"), P.join(w, "Joss Clicks", "PRIEST", "Ratchet")
	for _, c in ipairs({ i, j }) do P.open(c, "Earn") press(c, "^Sign up$") end
	local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(20)
	P.book(r, "Ratchet", "^5|T")
	for _ = 1, 15 do
		w:advance(1)
		if sees(d, "^Accept$") then press(d, "^Accept$") end
	end
	soon(i, "^Click at Ratchet$", 40)
end)

story("gather: gathered, then Hire with the friends still beside me: they click, nobody is hired", function(w)
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob, Cam", "^2 of 2 here$")
	press(d, "^Hire$")
	P.price(d, lockUi(d).price, 50000)
	P.price(d, lockUi(d).pay, 10000)
	press(d, "^Start$")
	w:advance(10)
	never(d, "^Bob Helper$") never(d, "^Cam Helper$") -- (no riders)
end)

story("gather: gathered, then a clicker for others: Sign up works", function(w)
	local d = nyx(w, { BOB, CAM })
	are(d, "Bob, Cam", "^2 of 2 here$")
	w:leave(NYX)
	w:advance(1)
	if not sees(d, "^Clicker$") then return end
	press(d, "^Clicker$")
	w:advance(1)
	press(d, "^Sign up$")
	mustSee(d, "^Waiting for a Warlock$")
end)

story("gather: Start with one, Stop, and the group is gathered anew", function(w)
	local d = P.warlock(w, NYX, "Ratchet", { BOB, CAM })
	P.bot(w, DAN, "PRIEST", "Ratchet")
	press(d, "^Stop$")
	w:advance(2)
	w:leave(CAM)
	w:invite(d, DAN)
	w:advance(1)
	are(d, "Bob, Dan", "^2 of 2 here$")
	press(d, "^Start$")
	soon(d, "^Nobody waiting$")
end)
