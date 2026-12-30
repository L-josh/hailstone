-- Every icon on the map stands where its place is, also when that is right beside or under the player's own arrow.
local T = ...
local eq, ok = T.eq, T.ok
local H = require("harness")
local P = require("stories.lib")(T)

local function near(a, b, what) ok(math.abs(a - b) < 0.5, what .. ": " .. a .. " and " .. b) end
local function middle(f) local x, y = f:GetCenter() return x, y end

P.story("map: an icon is never moved aside for my arrow", function(w)
	local r = P.join(w, "Kaelin Reed", "WARRIOR", "Everlook")
	w:advance(20)
	P.open(r, "Travel")
	local M = r.W.UI.Map
	local at = M.PlaceXY("Everlook")
	local function pin(o)
		o.x, o.y, o.name, o.label = at[1], at[2], "Everlook", "Everlook"
		return o
	end
	local function drawn(me, o)
		local seen
		M.onPin = function(p, over) if over then seen = p end end
		M.Draw({ me = me, pins = { o } })
		for _, f in ipairs({ M.area:GetChildren() }) do
			for _, c in ipairs({ f:GetChildren() }) do if c.pin == o and c:IsShown() then return c end end
		end
		return seen
	end
	local far = drawn({ 0.8, 0.8 }, pin({ n = 4 }))
	ok(far, "the icon")
	local x, y = middle(far)
	for _, d in ipairs({ { 0, 0 }, { 0.005, 0.01 }, { -0.01, 0.005 } }) do
		for _, o in ipairs({ { n = 4 }, { n = 4, lit = true }, { dot = true }, { class = "MAGE" } }) do
			local f = drawn({ at[1] + d[1], at[2] + d[2] }, pin(o))
			local a, b = middle(f)
			near(a, x, "across") near(b, y, "up")
		end
	end
	eq(#w.errors, 0, "errors")
end)
