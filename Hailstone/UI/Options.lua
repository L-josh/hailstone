-- Module: UI.Options
-- Purpose: The ticks in the game's own Options, the minimap button, the slash command and the key.
-- API: UI.PlaceMinimap, UI.FlashMinimap, UI.MinimapButton

local _, W = ...
W.Module("UI.Options", { "UI.Kit", "UI.Window", "UI.Settings" })
local K = W.Mod("UI.Kit")
local UI, L = W.UI, W.L
local category, button
local shared -- LibDBIcon, where another addon brings it

local function placeButton()
	if not button then return end
	if shared then return shared:Refresh("Hailstone") end
	button:SetShown(W.db.minimapHidden ~= true)
	local a = math.rad(W.Num(W.db.minimapAngle) or 215)
	local r = (W.Num(Minimap:GetWidth()) or 140) / 2 + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

UI.PlaceMinimap = placeButton
function UI.MinimapButton() return button end

local function register()
	local S = rawget(_G, "Settings")
	if type(S) ~= "table" or not S.RegisterVerticalLayoutCategory then return end
	category = S.RegisterVerticalLayoutCategory("Hailstone")
	for _, t in ipairs(UI.SettingRows()) do
		local set = S.RegisterProxySetting(category, "HAILSTONE_" .. t[1]:upper(), "boolean", t[2], t[1] ~= "names" and t[1] ~= "remove", t[3], t[4])
		S.CreateCheckbox(category, set)
	end
	S.RegisterAddOnCategory(category)
end

local function tip(owner)
	local n = 0
	for _, o in ipairs(UI.Offers()) do if o.state == "open" or o.state == "busy" then n = n + 1 end end
	K.Tip(owner, "Hailstone", UI.DriveView() and L["Your offer is online"] or W.Plural(n, "%d offer online", "%d offers online"))
end

local function click(_, which) if which == "RightButton" then UI.OpenOptions() else UI.Toggle() end end
local function untip() GameTooltip:Hide() end

-- Minimap addons (SexyMap) size, place and hide only the buttons LibDBIcon made: with that library there, it makes ours.
local SAVED = { minimapPos = "minimapAngle", hide = "minimapHidden" }
local function sharedButton()
	local LS = rawget(_G, "LibStub")
	local lib = LS and LS("LibDBIcon-1.0", true)
	if not (lib and lib.Register and lib.Refresh) then return end
	local place = setmetatable({}, { __index = function(_, k) return SAVED[k] and W.db[SAVED[k]] end,
		__newindex = function(_, k, v) if SAVED[k] then W.db[SAVED[k]] = v end end })
	pcall(lib.Register, lib, "Hailstone", { type = "launcher", icon = "Interface\\RaidFrame\\Raid-Icon-SummonPending", OnClick = click, OnEnter = tip, OnLeave = untip }, place)
	local b = lib:GetMinimapButton("Hailstone")
	if b and b.icon and K.HasAtlas("RaidFrame-Icon-SummonPending") then
		b.icon.UpdateCoord = function() end -- (it cuts the edge off a plain picture; this one is part of a sheet)
		b.icon:SetAtlas("RaidFrame-Icon-SummonPending")
	end
	if b then shared = lib end
	return b
end

local function buildButton()
	if not rawget(_G, "Minimap") then return end
	button = sharedButton()
	if button then return placeButton() end
	button = CreateFrame("Button", "HailstoneMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	local back = button:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	back:SetSize(20, 20)
	back:SetPoint("TOPLEFT", 7, -5)
	local face = CreateFrame("Frame", nil, button)
	face:SetSize(20, 20)
	face:SetPoint("TOPLEFT", 7, -5)
	UI.StoneFace(face)
	local top = CreateFrame("Frame", nil, button)
	top:SetAllPoints()
	local ring = top:CreateTexture(nil, "OVERLAY")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	ring:SetSize(53, 53)
	ring:SetPoint("TOPLEFT")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
	button:SetScript("OnClick", click)
	button:SetScript("OnEnter", tip)
	button:SetScript("OnLeave", untip)
	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local x, y = GetCursorPosition()
			local s = Minimap:GetEffectiveScale()
			if not W.Num(mx) then return end
			W.db.minimapAngle = math.deg(math.atan2(y / s - my, x / s - mx))
			placeButton()
		end)
	end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	placeButton()
end

-- The stone brightens while a click is due and the window is shut.
function UI.FlashMinimap(on)
	if not button then return end
	if on then button:LockHighlight() else button:UnlockHighlight() end
end

function HailstoneOnCompartmentClick() UI.Toggle() end
function HailstoneOnCompartmentEnter(_, owner) if owner then tip(owner) end end
function HailstoneOnCompartmentLeave() GameTooltip:Hide() end
function HailstoneToggle() UI.Toggle() end

BINDING_HEADER_HAILSTONE = "Hailstone"
BINDING_NAME_HAILSTONE_TOGGLE = L["Toggle window"]
_G["BINDING_NAME_CLICK HailstoneDriveButton:LeftButton"] = L["Summon next rider"]
SLASH_HAILSTONE1, SLASH_HAILSTONE2 = "/hail", "/hailstone"
SlashCmdList.HAILSTONE = function(text)
	text = W.Str(text) or ""
	if text == "show" then -- everyone hidden comes back
		for key in pairs(W.db.hidden or {}) do W.HideDriver(key, false) end
		return UI.Refresh(true)
	end
	if text == "retry" then return W.RetryBlocked() end
	if text == "options" then return UI.OpenOptions() end
	if text == "test" and UI.Test then return UI.Test() end
	UI.Toggle(text == "drive" and "Drive" or text == "food" and "Food" or nil)
end

W.OnLogin(function()
	W.Safe("options", register)
	W.Safe("minimap", buildButton)
end)
W.Listen("RIDE", function() UI.Strip() end)
W.Every(2, function() if W.loggedIn and not UI.IsShown() then W.Safe("strip", UI.Strip) end end)
