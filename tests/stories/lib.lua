-- What the stories of tests/stories share: people at their own screens, who only look, press, type, trade, walk and log out.
-- Not a test itself. It also gives the small game two things it lacks: the trade window on screen while a trade is open,
-- and a Mage's portals (10 s cast, one Rune of Portals each, a minute's cooldown, stands a minute) and conjuring.
local P
return function(T)
	if P then return P end
	local H, eq, ok = T.H, T.eq, T.ok
	local prep = require("lib.blizzard_ui")(H)
	local U = require("lib.window")(T)
	P = { U = U, press = U.press, sees = U.sees, mustSee = U.mustSee, accept = U.accept, box = U.box }
	H.KNOWN_EVENTS.WHO_LIST_UPDATE = true
	local G = 10000 -- one gold

	---------------------------------------------------------------------------
	-- The world
	---------------------------------------------------------------------------

	local SPELL = { [11417] = "Portal: Orgrimmar", [11418] = "Portal: Undercity", [11420] = "Portal: Thunder Bluff",
		[5504] = "Conjure Water", [587] = "Conjure Food" }
	local TO = { [11417] = "Orgrimmar", [11418] = "Undercity", [11420] = "Thunder Bluff" }
	local MAKES = { [5504] = 8079, [587] = 22895 } -- (the best rank; ten a cast)
	P.MAGE = { 11417, 11418, 11420, 5504, 5505, 5506, 6127, 10138, 10139, 10140, 587, 597, 990, 6129, 10144, 10145, 28612 }
	local RUNE = 17032

	local function dress(w, c)
		local env = c.env
		c.said_, c.crewRule = {}, true -- (Open really needs the clickers)
		env.UIErrorsFrame.AddMessage = function(_, text) c.said_[#c.said_ + 1] = text end
		local fire = c.fire
		c.fire = function(self, ev, ...)
			if ev == "TRADE_SHOW" then env.TradeFrame:Show() elseif ev == "TRADE_CLOSED" then env.TradeFrame:Hide() end
			return fire(self, ev, ...)
		end
		local S = env.C_Spell
		local name, cool = S.GetSpellName, S.GetSpellCooldown
		S.GetSpellName = function(id) return SPELL[id] or name(id) end
		S.GetSpellCooldown = function(id)
			local till = TO[id] and c.player.portalCd and c.player.portalCd[id]
			if till and till > w.time then return { startTime = till - 60, duration = 60, isEnabled = true, isActive = true, modRate = 1 } end
			return cool(id)
		end
	end

	local function mageCast(w, c, id)
		local p, guid = c.player, "Cast-M" .. w.time
		p.bag = p.bag or {}
		local portal = TO[id]
		if p.combat or not (p.spells and p.spells[id]) or portal and ((p.bag[RUNE] or 0) < 1 or p.portalCd and (p.portalCd[id] or 0) > w.time) then
			return c:fire("UNIT_SPELLCAST_FAILED", "player", guid, id)
		end
		c:fire("UNIT_SPELLCAST_SENT", "player", "", guid, id)
		c:fire("UNIT_SPELLCAST_START", "player", guid, id)
		w:after(portal and 10 or 3, function()
			if portal then
				p.portalCd = p.portalCd or {}
				p.portalCd[id] = w.time + 60
				c:setBag(RUNE, p.bag[RUNE] - 1)
				w.portals[#w.portals + 1] = { by = p, zone = p.zone, to = portal, till = w.time + 60 }
			else
				c:setBag(MAKES[id], (p.bag[MAKES[id]] or 0) + 10)
			end
			c:fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
		end, c, "mage cast")
	end

	-- a story: fn(w) in a new world, cleaned and checked at the end
	function P.story(name, fn)
		T.test("story: " .. name, U.world(function()
			math.randomseed(tonumber(os.getenv("STORY_SEED")) or 7)
			local w = H.NewWorld()
			w.portals = {}
			local add, cast = w.addClient, w.cast
			w.addClient = function(self, n, o)
				o.prepare = o.prepare or function(_, client) prep(client) end -- (a /reload comes through here too)
				local c = add(self, n, o)
				dress(self, c)
				return c
			end
			w.cast = function(self, c, spell)
				for id, n in pairs(SPELL) do if n == spell then return mageCast(self, c, id) end end
				return cast(self, c, spell)
			end
			fn(w)
			T.clean(w)
		end))
	end

	-- somebody with Hailstone, 50 gold and the game loaded
	function P.join(w, name, class, spot, o)
		o = o or {}
		o.class, o.spot = class, spot
		if class == "MAGE" then o.spells = o.spells or P.MAGE end
		return U.add(w, name, o)
	end
	-- somebody without it
	function P.bot(w, name, class, spot) return w:addBot(name, { spot = spot, class = class or "PRIEST" }) end

	---------------------------------------------------------------------------
	-- Hands and eyes
	---------------------------------------------------------------------------

	local sees, mustSee = U.sees, U.mustSee
	-- what a click here would reach, when that is another button than the one meant
	function P.cover(c, obj)
		local top = c:topAt(obj)
		local function above(a, b) while b do if a == b then return true end b = b:GetParent() end end
		return top and not above(top, obj) and not above(obj, top) and not H.state[top].secure and top or nil -- (the button that carries a macro lies there on purpose)
	end
	-- a click on a word or a button; one that would land on something else is an error
	local function press(c, what, i)
		local obj = what
		if type(what) == "string" then
			local all = c:findText(what)
			if not all[1] then error(c.player.name .. " sees no " .. what .. ": " .. table.concat(c:visibleTexts(), " | "), 2) end
			obj = all[i or 1]
			if not i then for _, o in ipairs(all) do if not P.cover(c, o) then obj = o break end end end
		end
		local over = P.cover(c, obj)
		if over then error(("%s cannot press %s: %s lies on it"):format(c.player.name, tostring(what), over.GetText and over:GetText() or over:GetName() or "something"), 2) end
		return U.press(c, obj)
	end
	P.press = press

	-- Start, or Sign up: the window makes way for a short note (stories/on_test); here it is opened again to look on
	function P.start(c, what)
		press(c, what or "^Start$")
		if not c.W.UI.IsShown() then P.open(c, "Earn") end
	end

	-- /hail, then the word at the top of the window
	function P.open(c, tab)
		if not c.W.UI.IsShown() then
			c:slash("/hail")
			c.world:advance(0.5)
		end
		press(c, "^" .. tab .. "$")
		c.world:advance(0.5)
	end
	-- the X
	function P.shut(c)
		if c.W.UI.IsShown() then press(c, c.W.UIMod("UI.Window").close) end
		c.world:advance(0.5)
		ok(not c.W.UI.IsShown(), "the window is shut")
	end
	function P.bar(c)
		local b = c.env.HailstoneStrip
		return b ~= nil and H.visible(b)
	end
	-- on, but nothing to do: no window and no bar, and no button left behind
	function P.quiet(c)
		c.world:advance(1.2)
		ok(not c.W.UI.IsShown() and not P.bar(c), "nothing on the screen")
		ok(#c:findText("^Summon %a+$") == 0, "no button either")
	end
	-- after something was asked for: the window has shrunk to the bar; big: a press on the bar opens it again, for the whole view
	function P.shrunk(c, big)
		if c.W.db.rideStrip == false then return end
		ok(not c.W.UI.IsShown() and P.bar(c), "the window shrinks to the bar")
		if not big then return end
		press(c, c.env.HailstoneStrip)
		ok(c.W.UI.IsShown() and not P.bar(c), "a press on the bar opens the window")
		c.world:advance(0.2)
	end

	-- letters into a box that was clicked
	function P.type(c, box, text)
		press(c, box)
		c:type(box, text)
		c.world:advance(0.5)
	end
	-- Travel: the row of a place in the list, pressed; at most secs until it is there (a Warlock says where they are once a minute)
	function P.place(c, place, secs)
		local M = c.W.UIMod("UI.Ride")
		for _ = 0, (secs or 0) * 2 do
			for _, row in ipairs(M.list.rows) do
				if row:IsVisible() and row.place:GetText() == place then
					press(c, row)
					c.world:advance(0.7) -- (a price that just appeared takes no click for 0.4 s)
					return
				end
			end
			c.world:advance(0.5)
		end
		error("no " .. place .. " in the list: " .. table.concat(c:visibleTexts(), " | "), 2)
	end
	-- the same, typed into the search first
	function P.find(c, place)
		P.open(c, "Travel")
		local M = c.W.UIMod("UI.Ride")
		press(c, M.search)
		c:type(M.search, place, false)
		c.world:advance(3.5) -- (the list waits 3 s for the first Warlocks)
		P.place(c, place)
	end
	-- a summon asked for where nobody summons to
	function P.ask(c, place, copper)
		P.find(c, place)
		P.soon(c, "^No Warlocks$", 50) -- (until then: Looking for Warlocks)
		P.price(c, c.W.UIMod("UI.Ride").want.price, copper)
		press(c, "^Request summon$")
		P.shrunk(c, true)
		mustSee(c, "^Looking for a Warlock$")
	end
	-- gold and silver into the two boxes
	function P.price(c, box, copper)
		P.type(c, box.gold, tostring(math.floor(copper / G)))
		P.type(c, box.silver, tostring(copper % G / 100))
	end
	-- the one gold and silver box on the screen
	function P.moneyBox(c)
		local at
		for _, f in ipairs(c.frames) do
			if type(f) == "table" and rawget(f, "gold") and rawget(f, "silver") and f:IsVisible() then
				ok(not at, "one box")
				at = f
			end
		end
		return at or error(c.player.name .. " sees no box for gold", 2)
	end
	-- a line of the menu that just opened
	function P.pick(c, text)
		local m = c.menus[#c.menus]
		for _, it in ipairs(m and m.items or {}) do
			if it[1]:find(text) then
				c:asClick(it[2])
				c.world:advance(0.5)
				return
			end
		end
		error(c.player.name .. " has no " .. text .. " in the menu", 2)
	end
	-- a right-click on a name in the list, and a line of its menu
	function P.menu(c, name, line)
		c:clickOn(c:findText("^" .. name .. "$")[1], "RightButton")
		c.world:advance(0.2)
		P.pick(c, line)
	end
	-- the game's own question box: reads it and answers
	function P.answer(c, which, text, yes)
		ok(c.popups[which], c.player.name .. " is asked " .. which)
		local d = c.env.StaticPopupDialogs[which]
		eq(d.text, text, "the question")
		c.popups[which] = nil
		if yes then c:asClick(d.OnAccept) elseif d.OnCancel then c:asClick(d.OnCancel) end
		c.world:advance(0.5)
	end

	-- a tick on Hailstone's page of the game's Options
	function P.option(c, name, on)
		for _, o in ipairs(c.settingsCats[1].set) do
			if o.name == name then
				o.set(on)
				return eq(o.get(), on, name)
			end
		end
		error("no option " .. name, 2)
	end

	-- (finding out) everything each player sees now
	function P.show(w, what)
		for _, c in ipairs(w.clients) do print(("[%s %.0f] %s: %s   << %s"):format(what or "", w.time, c.player.name, table.concat(c:visibleTexts(), " | "):gsub("|T.-|t", "."), table.concat(c.said_, " ; "))) end
	end

	-- time passes until it shows (or is so), at most secs
	function P.wait(w, secs, fn, what)
		for _ = 0, secs * 2 do
			if fn() then return end
			w:advance(0.5)
		end
		error("after " .. secs .. " s still not: " .. what, 2)
	end
	function P.soon(c, text, secs)
		for _ = 0, (secs or 10) * 2 do
			if sees(c, text) then return end
			c.world:advance(0.5)
		end
		error(("%s does not see %s after %d s: %s"):format(c.player.name, text, secs or 10, table.concat(c:visibleTexts(), " | ")), 2)
	end
	function P.never(c, text)
		if sees(c, text) then error(c.player.name .. " should not see " .. text .. ": " .. table.concat(c:visibleTexts(), " | "), 2) end
	end
	-- the red or yellow line in the middle of the screen
	function P.told(c, text)
		for _, t in ipairs(c.said_) do if t:find(text) then return end end
		error(("%s was not told %s, only: %s"):format(c.player.name, text, table.concat(c.said_, " | ")), 2)
	end
	function P.gold(c, copper, what) eq((c.player or c).money, copper, what or ((c.player or c).name .. "'s gold")) end

	---------------------------------------------------------------------------
	-- What people do in the world
	---------------------------------------------------------------------------

	-- the Pay button on the screen, the sum typed into the game's trade, Trade on both sides; the gold really moves
	function P.pay(a, b, copper)
		local w, had, has = a.world, a.player.money, b.player.money
		if a.player.trade then mustSee(a, "^Put in .+$") else w:advance(0.4) press(a, "^Pay  ") end -- (the Warlock's side opens it a moment after a landing)
		ok(a.player.trade and a.player.trade == b.player.trade, a.player.name .. " trades with " .. b.player.name)
		w:tradeMoney(a.player, copper)
		w:advance(0.5)
		w:tradeAccept(a.player)
		w:tradeAccept(b.player)
		w:advance(2)
		eq(a.player.money, had - copper, a.player.name .. " paid")
		eq(b.player.money, has + copper, b.player.name .. " was paid")
	end
	function P.members(p)
		local g = (p.player or p).group
		local out = {}
		for _, n in ipairs(g and g.members or {}) do out[#out + 1] = n end
		table.sort(out)
		return table.concat(out, ", ")
	end
	-- the client is gone in a moment (a crash, a lost line): the addon can say nothing any more; the group sees it
	function P.crash(w, c)
		local g = c.player.group
		w:closeClient(c, true)
		if g then
			w:unitEvent(c.player, "UNIT_CONNECTION", false)
			w:rosterChanged(g)
		end
	end
	function P.reload(w, c)
		local new = w:reload(c)
		w:advance(0.5)
		return new
	end
	-- the portal to this city that stands here is clicked
	function P.through(w, c, city)
		for _, p in ipairs(w.portals) do
			if p.to == city and p.till > w.time and p.zone == c.player.zone and c.player.group and p.by.group == c.player.group then
				w:move(c.player.name, p.to)
				return w:advance(2)
			end
		end
		error(c.player.name .. " finds no portal to " .. city, 2)
	end

	---------------------------------------------------------------------------
	-- Ways in that many stories share, all by hand
	---------------------------------------------------------------------------

	-- a Warlock with two friends without the addon in the group: puts them in as clickers and starts
	function P.warlock(w, name, spot, crew, copper, noStart)
		local d = P.join(w, name, "WARLOCK", spot)
		for _, n in ipairs(crew) do P.bot(w, n, "PRIEST", spot) end
		w:group({ name, unpack(crew) })
		w:advance(20)
		P.open(d, "Earn")
		mustSee(d, "^2 of 2 here$") -- (who stands beside the Warlock is a clicker, nobody is added by hand)
		for _, n in ipairs(crew) do mustSee(d, "^" .. n:match("^%S+") .. "$") end
		if copper then P.price(d, d.W.UIMod("UI.Drive").lock.price, copper) end
		if not noStart then
			P.start(d)
			w:advance(1)
			mustSee(d, "^Stop$")
			mustSee(d, "^Nobody waiting$")
			w:advance(15)
		end
		return d
	end
	-- a Warlock with nobody: hires at copper a click when a rider books
	function P.hirer(w, name, spot, fare, pay)
		local d = P.join(w, name, "WARLOCK", spot)
		w:advance(20)
		P.open(d, "Earn")
		press(d, "^Hire$")
		local lock = d.W.UIMod("UI.Drive").lock
		P.price(d, lock.price, fare)
		P.price(d, lock.pay, pay)
		P.start(d)
		w:advance(1)
		mustSee(d, "^Stop$")
		w:advance(15)
		return d
	end
	-- the rider: Travel, the place, and the price of the first person there
	function P.book(r, place, price, small)
		P.open(r, "Travel")
		r.world:advance(1)
		if not r.W.UIMod("UI.Ride").people.rows[1] or not r.W.UIMod("UI.Ride").people.rows[1]:IsVisible() then P.place(r, place, 70) end
		local was = r.W.ride
		press(r, price)
		if r.W.ride ~= was then P.shrunk(r, not small) end
	end
	-- Mages: the price beside a city, or a Mage's name
	function P.buy(r, name, small)
		P.soon(r, "^" .. name, 70)
		r.world:advance(1)
		for _, t in ipairs(r:findText("^" .. name)) do
			local row = t:GetParent()
			if row.price and row.price.IsVisible and row.price:IsVisible() then
				local was = r.W.Ports.Trip()
				press(r, row.price)
				if r.W.Ports.Trip() ~= was then P.shrunk(r, not small) end
				return
			end
		end
		error(r.player.name .. " finds no price beside " .. name, 2)
	end
	-- the big Summon button, and the two who click the portal
	function P.asked(r, secs) P.wait(r.world, secs or 30, function() return P.box(r) end, r.player.name .. " gets the summon box") end
	function P.summon(w, d, crew)
		press(d, d.env.HailstoneDriveButton)
		w:advance(1)
		for _, c in ipairs(crew) do ok(w:clickPortal(c), "a portal to click") end
		w:advance(2)
	end
	return P
end
