-- The minimap button where another addon brings LibDBIcon: that library makes it (SexyMap sizes, places and hides only those).
local T = ...
local eq, ok = T.eq, T.ok
local P = require("stories.lib")(T)

P.story("minimap: with LibDBIcon there, the library makes the button, once, and the settings hold", function(w)
	local made, fresh
	local function lib(env)
		made, fresh = nil, 0
		local L = {}
		function L:Register(name, object, db)
			ok(object.icon, "a picture")
			local b = env.CreateFrame("Button", "LibDBIcon10_" .. name, env.Minimap)
			b.icon = b:CreateTexture()
			made = { name = name, object = object, db = db, button = b }
		end
		function L:GetMinimapButton(name) return made and made.name == name and made.button or nil end
		function L:Refresh() fresh = fresh + 1 made.button:SetShown(not made.db.hide) end
		env.LibStub = setmetatable({}, { __call = function(_, name) return name == "LibDBIcon-1.0" and L or nil end })
	end
	local add = w.addClient
	w.addClient = function(self, name, o)
		local was = o.prepare
		o.prepare = function(env, client) was(env, client) lib(env) end
		return add(self, name, o)
	end
	local c = P.join(w, "Kaelin Reed", "WARRIOR", "Orgrimmar")
	w:advance(5)
	eq(made and made.name, "Hailstone")
	eq(c.env.HailstoneMinimapButton, nil, "never two")
	eq(made.db.minimapPos, 215, "where it was")
	ok(made.button:IsShown(), "shown")
	made.db.minimapPos = 90
	eq(c.W.db.minimapAngle, 90, "dragged: saved")
	c.W.db.minimapHidden = true
	c.W.UI.PlaceMinimap()
	ok(not made.button:IsShown(), "the setting hides it")
	made.object.OnClick(made.button, "LeftButton")
	ok(c.W.UI.IsShown(), "a click opens the window")
	made.object.OnClick(made.button, "LeftButton")
	made.object.OnClick(made.button, "RightButton")
	eq(c.W.UI.state.tab, "Options", "a right-click the settings")
	c.W.UI.FlashMinimap(true)
	c.W.UI.FlashMinimap(false)
end)
