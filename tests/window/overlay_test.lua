-- A button that whispers or casts, switched off and on again while the mouse rests on it, still does what it says.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local U = require("lib.window")(T)

test("overlay: a secure button that comes back under a resting mouse works", U.world(function()
	local w = H.NewWorld()
	local c = U.add(w, "Kaelin Reed", { spot = "Orgrimmar", class = "WARRIOR" })
	w:advance(20)
	local b = c.W.UIMod("UI.Kit").Button(c.env.UIParent, "Go", 120, 32)
	b:SetPoint("CENTER")
	local sent = 0
	c.W.UI.Secure.Arm(b, function() return "/cast Portal: Orgrimmar" end, function(_, s) if s then sent = sent + 1 end end)
	c:hoverOn(b)
	w:advance(0.3)
	for i = 1, 3 do
		b:Disable()
		w:advance(0.5)
		b:Enable()
		w:advance(0.3)
		c:clickOn(b)
		w:advance(0.3)
		eq(sent, i, "the macro ran")
	end
end))

-- The game draws HIGHLIGHT over a row's words. Art laid there must be added as a glow, or the words vanish under the mouse.
test("overlay: hover art never hides what a row says", U.world(function()
	local w = H.NewWorld()
	local seen, bad = 0, {}
	for _, who in ipairs({ { "Nyx Hollow", "WARLOCK" }, { "Mira Dawn", "MAGE" }, { "Kaelin Reed", "WARRIOR" } }) do
		local c = U.add(w, who[1], { spot = "Orgrimmar", class = who[2] })
		w:advance(5)
		for _, tab in ipairs({ "Ride", "Food", "Drive", "Trips", "Options" }) do
			c.W.UI.Open(tab)
			w:advance(1)
		end
		for _, o in ipairs(c.widgets) do
			local s = H.state[o]
			if s.otype == "Texture" and s.layer == "HIGHLIGHT" and (s.atlas or s.texture or s.color) then
				seen = seen + 1
				if s.blend ~= "ADD" then bad[tostring(s.atlas or s.texture)] = true end
			end
		end
	end
	ok(seen > 10, "hover art was looked at: " .. seen)
	eq(next(bad), nil, "hover art that covers the words")
end))
