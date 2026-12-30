-- The hands and eyes of a player at the real window, for the tests of tests/window and tests/stories.
local U
return function(T)
	if U then return U end
	local H = T.H
	local prep = require("lib.blizzard_ui")(H)
	U = {}
	require("lib.wordlog")(T)

	function U.world(fn)
		return function()
			local was = H.WITH_UI
			H.WITH_UI = true
			local good, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end)
			H.WITH_UI = was
			if not good then error(err, 0) end
		end
	end

	-- A player with the addon and its window; every help has been read unless o.fresh.
	function U.add(w, name, o)
		o.prepare = function(_, client) prep(client) end
		o.money = o.money or 500000
		local c = w:addClient(name, o)
		if not o.fresh then c.W.db.helpSeen = { Ride = true, Drive = true, Food = true } end
		return c
	end

	-- The mouse goes to a text (or a frame) and presses it, the way the game routes a click. Fails when something else lies on top.
	function U.press(c, what, i)
		if H.onLook then H.onLook(c) end
		local obj = what
		if type(what) == "string" then
			obj = c:findText(what)[i or 1]
			if not obj then error(c.player.name .. " sees no " .. what .. ": " .. table.concat(c:visibleTexts(), " | "), 2) end
		end
		c:hoverOn(obj)
		c.world:advance(0.2)
		c:clickOn(obj)
		c.world:advance(0.3)
	end
	function U.sees(c, text, plain) return #c:findText(text, false, plain) > 0 end
	function U.mustSee(c, text)
		if H.onLook then H.onLook(c) end
		if not U.sees(c, text) then error(c.player.name .. " should see " .. text .. ": " .. table.concat(c:visibleTexts(), " | "), 2) end
	end

	-- The game's own summon box, and a click on its Accept.
	function U.box(c) return c.popups.CONFIRM_SUMMON ~= nil end
	function U.accept(c)
		if not U.box(c) then error(c.player.name .. " has no summon box", 2) end
		c:asClick(c.env.C_SummonInfo.ConfirmSummon)
		c.popups.CONFIRM_SUMMON = nil -- (its own button closes it)
		c.world:advance(0.3)
	end

	-- The rider pays the driver (or a driver a clicker) in a trade both accept.
	function U.pay(w, a, b, copper)
		w:openTrade(a.player, b.player)
		w:advance(0.5)
		w:tradeMoney(a.player, copper)
		w:advance(0.5)
		w:tradeAccept(a.player)
		w:tradeAccept(b.player)
		w:advance(2)
	end

	-- Every button now on screen in Hailstone's own frames: a click in its middle reaches it, and nothing shares its level there.
	function U.sweep(c, where)
		local S, bad = H.state, {}
		local function ours(f)
			while f do
				local n = S[f] and S[f].name
				if type(n) == "string" and n:find("^Hailstone") then return true end
				f = S[f] and S[f].parent
			end
		end
		for _, f in ipairs(c.frames) do
			local s = S[f]
			if s.otype == "Button" and s.mouse and s.enabled ~= false and s.scripts and s.scripts.OnClick and f:IsVisible() and c:onScreen(f) and ours(f) and not f.pin then
				local x, y = f:GetCenter()
				local k = f:GetEffectiveScale() / c.env.UIParent:GetEffectiveScale()
				local top, tie = c:topAt(f), c:tieAt(x * k, y * k)
				if top ~= f or tie then
					local label = f.label and f.label.GetText and f.label:GetText() or f:GetText() or "?"
					bad[#bad + 1] = ("%s (%s)"):format(tostring(label), tie and "shares its level" or "covered")
				end
			end
		end
		if #bad > 0 then error(where .. ": " .. table.concat(bad, ", "), 2) end
	end
	return U
end
