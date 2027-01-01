-- Module: UI.Window
-- Purpose: The window: frame, tabs, which screen is up, and when it is drawn again.
-- API: UI.Screen(name, screen), UI.Show, UI.Hide, UI.Toggle, UI.IsShown, UI.InView, UI.SelectTab, UI.ShowDrive, UI.Refresh
-- A screen: { build(side), refresh(), show(), hide(), fresh() (the window closed: nothing is kept for the next time), wide = true (no map) }

local _, W = ...
local Mod = W.Module("UI.Window", { "UI.Kit", "UI.Map" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local screens, tabs = {}, {}
local ORDER = { "Ride", "Food", "Drive", "Trips" }
UI.TAB = { Ride = "Travel", Food = "Mages", Drive = "Earn", Trips = "Trips" }
local win, mapBox, sideBox, wideBox, dirty

function UI.Screen(name, s) screens[name] = s end
function UI.IsShown() return win ~= nil and win:IsShown() == true end

-- The mouse leaves the window: it fades, to see the game behind it. The mouse comes back, or something is typed in it: it is solid.
-- One just opened stays solid until the mouse has been on it, or the player walks off.
local AWAY, LINGER = 0.2, 0.3 -- how much of it is left; seconds before it goes
local fade = { now = 1, goal = 1, away = 0 }
local function typing()
	local f = type(GetCurrentKeyBoardFocus) == "function" and K.call(GetCurrentKeyBoardFocus) or nil
	while f and f ~= win do f = f:GetParent() end
	return f ~= nil
end
local function solid()
	fade.now, fade.goal, fade.away, fade.been = 1, 1, 0, nil
	win:SetAlpha(1)
end
local function fading(dt)
	if win:IsMouseOver() == true or UI.Map.Dragging() then
		if not UI.OverCard() then fade.goal, fade.away, fade.been = 1, 0, true end -- (a card over the window: the window stays as it is)
	elseif not fade.been or W.db.fadeWindow == false or typing() then
		fade.goal, fade.away = 1, 0
	elseif fade.goal == 1 then
		fade.away = fade.away + dt
		if fade.away >= LINGER then fade.goal = AWAY end
	end
	if fade.now == fade.goal then return end
	if fade.goal == 1 then fade.now = math.min(1, fade.now + dt * 6) else fade.now = math.max(AWAY, fade.now - dt * 3) end
	win:SetAlpha(fade.now)
end
-- open and not faded: what is in it is seen, and needs no card
function UI.InView() return UI.IsShown() and fade.goal == 1 end

local function savePlace()
	win:StopMovingOrSizing()
	W.Fire("WINDOW_DRAG", false)
	local x, y = win:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if W.Num(x) and W.Num(ux) then W.db.windowAt = { x * win:GetScale() - ux, y * win:GetScale() - uy } end
end

-- Sizes shared by every screen: the window, its head, the map and the side panel.
UI.SIZE = { w = 1060, h = 590, head = 46, map = 718, side = 308, body = 526 }
local S = UI.SIZE

local function fit()
	local sw, sh = W.Num(UIParent:GetWidth()) or 1366, W.Num(UIParent:GetHeight()) or 768
	win:SetScale(math.min((W.Num(W.db.windowSize) or 100) / 100, (sw - 20) / S.w, (sh - 20) / S.h))
	local at = W.db.windowAt
	win:ClearAllPoints()
	if type(at) == "table" and W.Num(at[1]) and W.Num(at[2]) then
		win:SetPoint("CENTER", UIParent, "CENTER", at[1] / win:GetScale(), at[2] / win:GetScale())
	else
		win:SetPoint("CENTER", 0, 10)
	end
end

function UI.FitWindow() if win then fit() end end

local function region(x, w)
	local f = CreateFrame("Frame", nil, win)
	f:SetPoint("TOPLEFT", x, -S.head - 6)
	f:SetSize(w, S.body)
	return f
end

local function draw()
	dirty = nil
	local s = screens[UI.state.tab]
	if not s then return end
	Mod.lay(s)
	W.Safe("draw " .. UI.state.tab, s.refresh)
end

-- The map and the panel beside it, or one wide panel (a screen's wide may change while it is up).
function Mod.lay(s)
	local wide = s.wide
	if type(wide) == "function" then wide = wide() end
	wide = wide and true or false
	mapBox:SetShown(not wide)
	sideBox:SetShown(not wide)
	wideBox:SetShown(wide)
	if s.frame then s.frame:SetShown(not (s.wideFrame and wide)) end
	if s.wideFrame then s.wideFrame:SetShown(wide) end
end

local function build()
	if win then return end
	win = CreateFrame("Frame", "HailstoneFrame", UIParent)
	win:Hide()
	win:SetSize(S.w, S.h)
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	local back = win:CreateTexture(nil, "BACKGROUND", nil, -8)
	back:SetPoint("TOPLEFT", 6, -6)
	back:SetPoint("BOTTOMRIGHT", -6, 6)
	if K.HasAtlas("heavybronze-frame-background") then back:SetAtlas("heavybronze-frame-background") else back:SetColorTexture(0.09, 0.06, 0.04, 1) end
	local head = win:CreateTexture(nil, "BACKGROUND", nil, -7)
	head:SetPoint("TOPLEFT", 6, -6)
	head:SetPoint("TOPRIGHT", -6, -6)
	head:SetHeight(S.head - 3)
	head:SetColorTexture(0, 0, 0, 0.35)
	local edge = CreateFrame("Frame", nil, win)
	edge:SetAllPoints()
	edge:SetFrameLevel(win:GetFrameLevel() + 100)
	K.Slice(edge:CreateTexture(nil, "OVERLAY"), "heavybronze-frame-basic", 26, -5, 5, 5, -5)
	local under = edge:CreateTexture(nil, "ARTWORK")
	under:SetPoint("TOPLEFT", 8, -S.head - 3)
	under:SetPoint("TOPRIGHT", -8, -S.head - 3)
	under:SetHeight(3)
	under:SetColorTexture(0.42, 0.29, 0.16, 1)
	local shade = edge:CreateTexture(nil, "ARTWORK", nil, 1)
	shade:SetPoint("TOPLEFT", under, "BOTTOMLEFT", 0, 1)
	shade:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT", 0, 1)
	shade:SetHeight(1)
	shade:SetColorTexture(0, 0, 0, 0.8)
	local mark = win:CreateTexture(nil, "OVERLAY")
	mark:SetSize(32, 32)
	mark:SetPoint("TOPLEFT", 16, -13)
	mark:SetTexture(UI.LOGO)
	K.Text(win, "GameFontNormalLarge", 54, -21, 120):SetText("Hailstone")
	table.insert(UISpecialFrames, "HailstoneFrame")

	local grip = CreateFrame("Frame", nil, win)
	grip:SetPoint("TOPLEFT")
	grip:SetPoint("TOPRIGHT")
	grip:SetHeight(S.head)
	grip:SetFrameLevel(win:GetFrameLevel() + 1)
	grip:EnableMouse(true)
	grip:RegisterForDrag("LeftButton")
	grip:SetScript("OnDragStart", function()
		W.Fire("WINDOW_DRAG", true)
		win:StartMoving()
	end)
	grip:SetScript("OnDragStop", savePlace)

	local close = K.IconButton(win, 24, "RedButton-Exit", "Interface\\Buttons\\UI-Panel-MinimizeButton-Up", function() UI.Hide() end)
	close:SetPoint("TOPRIGHT", -16, -17)
	local help = K.IconButton(win, 20, "common-icon-questionmark", "Interface\\FriendsFrame\\InformationIcon", function() UI.Help(true) end, L["Help"])
	help:SetPoint("RIGHT", close, "LEFT", -10, 0)
	local cog = K.IconButton(win, 19, "questlog-icon-setting", "Interface\\Buttons\\UI-OptionsButton", function() UI.SelectTab(UI.state.tab == "Options" and Mod.before or "Options") end, L["Settings"])
	cog:SetPoint("RIGHT", help, "LEFT", -10, 0)
	for _, b in ipairs({ close, help, cog }) do b:SetFrameLevel(win:GetFrameLevel() + 5) end -- (over the grip: on its own level the grip takes the click)
	Mod.close, Mod.help, Mod.cog = close, help, cog

	mapBox, sideBox, wideBox = region(10, S.map), region(S.map + 18, S.side), region(10, S.w - 20)
	UI.Map.Build(mapBox)
	local rim = CreateFrame("Frame", nil, mapBox)
	rim:SetAllPoints()
	rim:SetFrameLevel(mapBox:GetFrameLevel() + 60)
	K.Slice(rim:CreateTexture(nil, "OVERLAY"), "common-insideframe", 34, -3, 3, 3, -3)
	for i, name in ipairs(ORDER) do
		local t = CreateFrame("Button", nil, win)
		t:SetFrameLevel(win:GetFrameLevel() + 5)
		t:SetSize(96, S.head - 6)
		t.name = name
		t.label = K.Text(t, "GameFontNormalLarge", nil, nil, 96, "CENTER")
		t.label:SetPoint("CENTER", 0, -1)
		t.label:SetText(L[UI.TAB[name]])
		t.glow = t:CreateTexture(nil, "BACKGROUND")
		t.glow:SetPoint("BOTTOMLEFT", -14, 0)
		t.glow:SetPoint("BOTTOMRIGHT", 14, 0)
		t.glow:SetHeight(S.head - 12)
		K.Atlas(t.glow, "groupfinder-highlightbar-yellow", "Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
		t.glow:SetBlendMode("ADD")
		t.line = t:CreateTexture(nil, "ARTWORK")
		t.line:SetPoint("BOTTOMLEFT", 6, -2)
		t.line:SetPoint("BOTTOMRIGHT", -6, -2)
		t.line:SetHeight(2)
		t.line:SetColorTexture(1, 0.82, 0, 1)
		function t:Paint(on)
			self.on = on
			self.glow:SetShown(on)
			self.line:SetShown(on)
			local c = on and C.white or C.gold
			self.label:SetTextColor(c[1], c[2], c[3])
		end
		t:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
		t:SetScript("OnLeave", function(self) self:Paint(self.on) end)
		t:SetScript("OnClick", function()
			W.Sound(841)
			UI.SelectTab(name)
		end)
		t:SetPoint("TOPLEFT", 214 + (i - 1) * 108, -8)
		tabs[i] = t
	end

	win:SetScript("OnShow", function()
		solid()
		if W.Recall then W.Recall() end -- (before the list is drawn)
		W.Sound("open")
		UI.SelectTab(UI.state.tab)
		W.Fire("FOLD", false)
		UI.PlaceCards()
	end)
	win:SetScript("OnHide", function()
		W.Sound("close")
		local s = screens[UI.state.tab]
		if s and s.hide then W.Safe("hide", s.hide) end
		for _, one in pairs(screens) do if one.fresh and one.frame then W.Safe("fresh", one.fresh) end end
		UI.Map.Whole()
		W.Fire("FOLD", true)
		UI.PlaceCards()
		UI.Strip()
	end)
	local wait = 0
	win:SetScript("OnUpdate", function(_, dt)
		fading(dt)
		wait = wait + dt
		if dirty or wait >= 1 then
			wait = 0
			draw()
		end
	end)
	UI.state.win = win
end

function UI.SelectTab(name)
	if not screens[name] then return end
	build()
	local new = screens[name]
	for _, old in pairs(screens) do
		if old ~= new and old.frame and (old.frame:IsShown() or old.wideFrame and old.wideFrame:IsShown()) then
			old.frame:Hide()
			if old.wideFrame then old.wideFrame:Hide() end
			if old.hide then W.Safe("hide", old.hide) end
		end
	end
	if name == "Options" and UI.state.tab ~= name then Mod.before = UI.state.tab end
	local turned = UI.state.tab ~= name
	UI.state.tab = name
	if name == "Options" then Mod.cog.tex:SetVertexColor(1, 0.82, 0) else Mod.cog.tex:SetVertexColor(1, 1, 1) end
	if not new.frame then
		new.frame = CreateFrame("Frame", nil, new.wide == true and wideBox or sideBox)
		new.frame:SetAllPoints()
		if type(new.wide) == "function" then
			new.wideFrame = CreateFrame("Frame", nil, wideBox)
			new.wideFrame:SetAllPoints()
		end
		W.Safe("build " .. name, new.build, new.frame, new.wideFrame)
	end
	new.frame:Show()
	Mod.lay(new)
	UI.Map.Hover()
	UI.Map.onPin, UI.Map.onPinClick, UI.Map.focus = nil, nil, nil
	if turned then UI.Map.Whole() end
	for _, t in ipairs(tabs) do t:Paint(t.name == name) end
	if win:IsShown() then
		if new.show then W.Safe("show " .. name, new.show) end
		draw()
		UI.Help(false)
		W.Fire("PAGE", name)
	end
end

function UI.Refresh(now)
	if not UI.IsShown() then return UI.Strip() end
	if now then draw() else dirty = true end
end

-- It opens on what of mine is running, else on Travel.
local function running()
	if UI.DriveView() or W.Jobs.On() then return "Drive" end
	local j = UI.Journey()
	return j and (j.kind == "portal" and "Food" or "Ride") or UI.FoodJourney() and "Food" or "Ride"
end

function UI.Open(tab)
	build()
	fit()
	if win:IsShown() then UI.SelectTab(tab or UI.state.tab) else
		tab = tab or running()
		if tab == "Options" then Mod.before = running() end
		UI.state.tab = tab
		win:Show()
	end
	UI.Strip()
end
function UI.Hide() if win then win:Hide() end end
function UI.Toggle(tab)
	if UI.IsShown() and (not tab or tab == UI.state.tab) then UI.Hide() else UI.Open(tab) end
end

-- The engine opens one driver's card with this; here the list shows that driver's place.
function UI.Show(what, key)
	UI.Open("Ride")
	if what == "confirm" and key then UI.FindOffer(key) end
end
function UI.ShowDrive() UI.Open("Drive") end

for _, ev in ipairs({ "DRIVERS", "RIDE", "SETTINGS", "NETWORK", "RITUAL", "PORTS", "EATS", "DRIVE", "DRIVE_STATE", "DRIVE_CREW",
	"DRIVE_REMOVED", "DRIVE_STATIONS", "HEARD", "BLOCKED", "CALL" }) do
	W.Listen(ev, function() UI.Refresh() end)
end
for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "TRADE_SHOW", "TRADE_CLOSED", "CONFIRM_SUMMON", "BAG_UPDATE_DELAYED" }) do
	W.On(ev, function() UI.Refresh() end)
end
W.On("PLAYER_STARTED_MOVING", function() fade.been = true end)
W.On("UI_SCALE_CHANGED", function() if win then fit() end end)
