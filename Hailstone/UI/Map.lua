-- Module: UI.Map
-- Purpose: The map in the window: both continents on one picture, places as flight pins, a ride as a flight line.
-- API: UI.Map.Build, Draw(scene), Hover(from, via, to), Focus, PlaceXY, ZoneXY, MeXY
-- scene: { pins = { { x, y, name, count, class, lit } }, me = {x, y}, lines = { { from, to, live } }, stone = 0..1 along the lines,
--   bend = { x, y, icon } }; every point is { x, y } in parts of the map.

local _, W = ...
local Mod = W.Module("UI.Map", { "UI.Kit" })
local K = W.Mod("UI.Kit")
local UI, C = W.UI, W.UI.C
local call = K.call
local M = {}
UI.Map = M

local WORLD = 947 -- Azeroth
local W0, H0 = 1002, 668
local clip, art, over, me, stone, bend
local pins, lines, glow = {}, {}, {}
local scale, ox, oy = 1, 0, 0
local worldID

---------------------------------------------------------------------------
-- Where a point of the world lies on the picture
---------------------------------------------------------------------------

local function vecXY(v)
	v = W.Plain(v)
	if type(v) ~= "table" then return nil end
	if v.GetXY then local ok, x, y = pcall(v.GetXY, v) if ok then return W.Num(x), W.Num(y) end end
	return W.Num(v.x), W.Num(v.y)
end

local continents -- [world continent] = { map id, left, right, top, bottom on the world map }
local function learnContinents()
	continents = {}
	local kids = type(C_Map) == "table" and call(C_Map.GetMapChildrenInfo, worldID)
	for _, info in ipairs(type(kids) == "table" and kids or {}) do
		local cont = W.WorldPos(info.mapID, 0.5, 0.5)
		local l, r, t, b = call(C_Map.GetMapRectOnMap, info.mapID, worldID)
		if cont and W.Num(l) and W.Num(b) and r > l then continents[cont] = continents[cont] or { info.mapID, l, r, t, b } end
	end
end

-- (cont, wx, wy) -> { x, y } or nil
local function project(cont, wx, wy)
	if not (cont and wx and worldID and type(CreateVector2D) == "function") then return nil end
	if not continents then learnContinents() end
	local vec = CreateVector2D(wx, wy)
	local c = continents[cont]
	if c then
		local _, pos = call(C_Map.GetMapPosFromWorldPos, cont, vec, c[1])
		local x, y = vecXY(pos)
		if x then return { c[2] + x * (c[3] - c[2]), c[4] + y * (c[5] - c[4]) } end
	end
	local _, pos = call(C_Map.GetMapPosFromWorldPos, cont, vec, worldID)
	local x, y = vecXY(pos)
	return x and { x, y } or nil
end

local placeXY = {}
function M.PlaceXY(name)
	if type(name) ~= "string" then return nil end
	if not placeXY[name] then placeXY[name] = project(W.PlaceWorld(W.ExactPlace(name))) end
	return placeXY[name]
end

function M.ZoneXY(mapID)
	return mapID and project(W.WorldPos(mapID, 0.5, 0.5)) or nil
end

function M.MeXY()
	local mapID, x, y = W.MyPosition()
	if not x then return nil end
	return project(W.WorldPos(mapID, x, y))
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function px(p) return ox + p[1] * W0 * scale, -(oy + p[2] * H0 * scale) end

function M.Build(parent)
	clip = CreateFrame("Frame", nil, parent)
	clip:SetPoint("TOPLEFT", 2, -2)
	clip:SetPoint("BOTTOMRIGHT", -2, 2)
	clip:SetClipsChildren(true)
	M.area = clip
	local w, h = UI.SIZE.map - 4, UI.SIZE.body - 4
	art = CreateFrame("Frame", nil, clip)
	worldID = WORLD
	local layers = type(C_Map) == "table" and call(C_Map.GetMapArtLayers, WORLD)
	if type(layers) ~= "table" or not layers[1] then
		worldID = type(C_Map) == "table" and call(C_Map.GetFallbackWorldMapID) or WORLD
		layers = type(C_Map) == "table" and call(C_Map.GetMapArtLayers, worldID)
	end
	local layer = type(layers) == "table" and layers[1]
	local files = layer and call(C_Map.GetMapArtLayerTextures, worldID, 1)
	if layer then W0, H0 = layer.layerWidth, layer.layerHeight end
	scale = h / H0
	ox, oy = (w - W0 * scale) / 2, 0
	art:SetScale(scale)
	art:SetSize(W0, H0)
	art:SetPoint("TOPLEFT", ox / scale, 0)
	local sea = clip:CreateTexture(nil, "BACKGROUND", nil, -8)
	sea:SetAllPoints()
	sea:SetColorTexture(0.05, 0.09, 0.12, 1)
	if type(files) == "table" then
		local cols = math.ceil(W0 / layer.tileWidth)
		for i, file in ipairs(files) do
			local t = art:CreateTexture(nil, "BACKGROUND")
			t:SetTexture(file, nil, nil, "TRILINEAR")
			t:SetVertexColor(0.9, 0.88, 0.86) -- the pins stand over it
			t:SetSize(layer.tileWidth, layer.tileHeight)
			t:SetPoint("TOPLEFT", ((i - 1) % cols) * layer.tileWidth, -math.floor((i - 1) / cols) * layer.tileHeight)
		end
	end
	over = CreateFrame("Frame", nil, clip)
	over:SetAllPoints()
	over:SetFrameLevel(art:GetFrameLevel() + 5)

	me = CreateFrame("Frame", nil, over)
	me:SetSize(32, 32)
	me:SetFrameLevel(over:GetFrameLevel() + 8)
	local face = me:CreateTexture(nil, "OVERLAY")
	face:SetAllPoints()
	face:SetTexture("Interface\\WorldMap\\WorldMapArrow")
	bend = K.Round(over, 26)
	bend:Hide()
	stone = CreateFrame("Frame", nil, over)
	stone:SetSize(34, 34)
	stone:SetFrameLevel(over:GetFrameLevel() + 10)
	UI.StoneFace(stone)
	stone:Hide()
	M.built = true
end

-- The summoning stone, the game's own mark for a summon. rim: in a round gold rim, as the minimap has them.
function UI.StoneFace(f, rim)
	local t = f:CreateTexture(nil, "ARTWORK")
	local native = K.HasAtlas("RaidFrame-Icon-SummonPending")
	local size = f:GetWidth()
	if rim then
		t:SetPoint("CENTER", 0, 1)
		t:SetSize(size * 0.86, size * 0.86)
	else
		t:SetAllPoints()
	end
	if native then t:SetAtlas("RaidFrame-Icon-SummonPending") else t:SetTexture("Interface\\RaidFrame\\Raid-Icon-SummonPending") end
	if rim then
		local back, ring = f:CreateTexture(nil, "BACKGROUND"), f:CreateTexture(nil, "OVERLAY")
		back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
		back:SetSize(size * 1.2, size * 1.2)
		back:SetPoint("CENTER")
		ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
		ring:SetSize(size * 2.6, size * 2.6)
		ring:SetPoint("CENTER", 0.19 * size * 2.6, -0.2 * size * 2.6)
	end
	return t
end

-- A line with a dark edge.
local LINE = {}
LINE.__index = LINE
for _, fn in ipairs({ "SetStartPoint", "SetEndPoint", "Show", "Hide", "SetShown" }) do
	LINE[fn] = function(self, ...)
		self[1][fn](self[1], ...)
		self[2][fn](self[2], ...)
	end
end
function Mod.Line(parent, layer)
	local l = setmetatable({ parent:CreateLine(nil, layer or "ARTWORK", nil, 1), parent:CreateLine(nil, layer or "ARTWORK", nil, 2) }, LINE)
	l[1]:SetColorTexture(0.05, 0.03, 0.02, 0.85)
	return l
end
function Mod.PaintLine(l, colour, thick)
	l[2]:SetColorTexture(colour[1], colour[2], colour[3], 1)
	l[1]:SetThickness((thick or 3) + 2.5)
	l[2]:SetThickness(thick or 3)
end

local function drawLines(pool, list)
	for i, seg in ipairs(list) do
		local l = pool[i] or Mod.Line(over)
		pool[i] = l
		local x1, y1 = px(seg[1])
		local x2, y2 = px(seg[2])
		l:SetStartPoint("TOPLEFT", clip, x1, y1)
		l:SetEndPoint("TOPLEFT", clip, x2, y2)
		Mod.PaintLine(l, seg[3] and C.live or C.idle)
		l:Show()
	end
	for i = #list + 1, #pool do pool[i]:Hide() end
end

local function pinAt(i)
	local p = pins[i]
	if p then return p end
	p = CreateFrame("Button", nil, over)
	p:SetSize(22, 22)
	p.tex = p:CreateTexture(nil, "OVERLAY")
	p.tex:SetPoint("CENTER")
	p.ring = p:CreateTexture(nil, "ARTWORK")
	p.ring:SetPoint("CENTER", 0, 0)
	p.ring:SetSize(50, 50)
	K.Atlas(p.ring, "Waypoint-MapPin-ButtonToggle", "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	p.name = K.Text(p, "GameFontNormalMed3Outline")
	p.name:SetPoint("BOTTOM", p, "TOP", 0, 3)
	p.badge = p:CreateTexture(nil, "OVERLAY", nil, 2)
	p.badge:SetSize(17, 17)
	p.badge:SetPoint("CENTER", 11, 9)
	K.Atlas(p.badge, "WhiteCircle-RaidBlips", "Interface\\CharacterFrame\\TempPortraitAlphaMask")
	p.badge:SetVertexColor(0.55, 0.08, 0.04)
	p.n = K.Text(p, "GameFontHighlightSmall", nil, nil, 20, "CENTER")
	p.n:SetDrawLayer("OVERLAY", 3)
	p.n:SetPoint("CENTER", p.badge, "CENTER", 0, 0)
	p:SetScript("OnEnter", function(self)
		self.over = true
		M.PaintPin(self)
		if self.pin.class and self.pin.count then K.Tip(self, self.pin.label, self.pin.count) end
		if M.onPin then M.onPin(self.pin, true) end
	end)
	p:SetScript("OnLeave", function(self)
		self.over = nil
		M.PaintPin(self)
		GameTooltip:Hide()
		if M.onPin then M.onPin(self.pin, false) end
	end)
	p:SetScript("OnClick", function(self) if M.onPinClick then M.onPinClick(self.pin) end end)
	pins[i] = p
	return p
end

function M.PaintPin(p)
	local pin = p.pin
	local lit = p.over or pin.lit or M.focus ~= nil and M.focus == pin.name
	p.name:SetText(not pin.class and (lit or pin.free) and pin.label or "")
	local ink = lit and C.gold or C.white
	p.name:SetTextColor(ink[1], ink[2], ink[3])
	p.ring:SetShown(lit and not pin.class and (not pin.dot or pin.ring) or false)
	local many = not pin.class and (pin.n or 0) > 1
	p.badge:SetShown(many)
	p.n:SetText(many and pin.n or "")
	p:SetFrameLevel(over:GetFrameLevel() + (pin.class and 9 or (pin.dot and 1 or 2) + (lit and 4 or 0))) -- (people stand over my arrow at 8, or it hides them)
	local size = pin.dot and 14 or 22
	p:SetSize(size, size)
	p.tex:SetTexCoord(0, 1, 0, 1)
	if pin.class then
		p.tex:SetSize(16, 16)
		K.Atlas(p.tex, "WhiteCircle-RaidBlips", "Interface\\CharacterFrame\\TempPortraitAlphaMask")
		local c = (rawget(_G, "RAID_CLASS_COLORS") or {})[pin.class]
		p.tex:SetVertexColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
		return
	end
	if pin.dot then -- a place without a Warlock now
		p.tex:SetSize((lit or pin.gold) and 13 or 10, (lit or pin.gold) and 13 or 10)
		K.Atlas(p.tex, "WhiteCircle-RaidBlips", "Interface\\CharacterFrame\\TempPortraitAlphaMask")
		local c = (lit or pin.gold) and C.gold or C.cream
		p.tex:SetVertexColor(c[1], c[2], c[3])
		return
	end
	if pin.lit and M.moving then -- (the one stone is the traveller)
		p.tex:SetSize(16, 16)
		K.Atlas(p.tex, "WhiteCircle-RaidBlips", "Interface\\CharacterFrame\\TempPortraitAlphaMask")
		p.tex:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
		return
	end
	p.tex:SetVertexColor(1, 1, 1)
	p.tex:SetSize(lit and 34 or 30, lit and 34 or 30)
	K.Atlas(p.tex, pin.art or "RaidFrame-Icon-SummonPending", "Interface\\RaidFrame\\Raid-Icon-SummonPending")
end

-- A point t (0..1) along the scene's lines, each counting the same.
local function along(list, t)
	if #list == 0 then return nil end
	local at = math.max(0, math.min(1, t)) * #list
	local i = math.min(#list, math.floor(at) + 1)
	local a, b, f = list[i][1], list[i][2], at - (i - 1)
	return { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f }
end

local shownAt, goal, from, began
local function step(self)
	local f = math.min(1, (GetTime() - began) / 0.6)
	f = 1 - (1 - f) * (1 - f)
	shownAt = { from[1] + (goal[1] - from[1]) * f, from[2] + (goal[2] - from[2]) * f }
	local x, y = px(shownAt)
	self:SetPoint("CENTER", clip, "TOPLEFT", x, y)
	if f >= 1 then self:SetScript("OnUpdate", nil) end
end
local function moveStone(p)
	if not p then
		stone:Hide()
		shownAt, goal = nil, nil
		return
	end
	if goal and math.abs(goal[1] - p[1]) + math.abs(goal[2] - p[2]) < 0.0005 then return end
	from, goal, began = shownAt or p, p, GetTime()
	stone:Show()
	stone:SetScript("OnUpdate", step)
	step(stone)
end

-- Names stand on the map where they have room; the others come with the mouse.
local function nameRoom(list)
	local taken = {}
	for i = 1, 2 * #list do -- the chosen place first: its name always stands
		local pin = list[(i - 1) % #list + 1]
		if not pin.class and (i <= #list) == (pin.lit == true) and (pin.lit or pin.named or not pin.dot) then
			local x, y = px({ pin.x, pin.y })
			local half = #(pin.label or "") * 4 + 4
			pin.free = true
			for _, t in ipairs(taken) do
				if math.abs(t[1] - x) < half + t[3] and math.abs(t[2] - y) < 34 then pin.free = nil break end
			end
			if pin.free then taken[#taken + 1] = { x, y, half } end
		end
	end
end

function M.Draw(s)
	if not M.built then return end
	M.moving = s.stone ~= nil
	nameRoom(s.pins or {})
	me:SetShown(s.me ~= nil)
	if s.me then me:SetPoint("CENTER", clip, "TOPLEFT", px(s.me)) end
	for i, pin in ipairs(s.pins or {}) do
		local p = pinAt(i)
		p.pin = pin
		p:ClearAllPoints()
		p:SetPoint("CENTER", clip, "TOPLEFT", px({ pin.x, pin.y }))
		p.name:SetPoint("BOTTOM", p, "TOP", 0, s.stone and 9 or 3) -- (clear of the stone)
		M.PaintPin(p)
		p:Show()
	end
	for i = #(s.pins or {}) + 1, #pins do pins[i]:Hide() end
	drawLines(lines, s.lines or {})
	bend:SetShown(s.bend ~= nil)
	if s.bend then
		bend.tex:SetTexture(s.bend.icon)
		bend:SetPoint("CENTER", clip, "TOPLEFT", px(s.bend))
	end
	local at = s.stone and along(s.lines or {}, s.stone)
	for _, on in ipairs({ at or false, s.me or false }) do -- under the stone or my arrow: they say enough
		if on and s.bend then
			local x, y = px(s.bend)
			local a, b = px(on)
			if math.abs(a - x) < 14 and math.abs(b - y) < 14 then bend:Hide() end
		end
	end
	moveStone(at)
end

-- The line of the offer under the mouse: straight for a summon, over the Mage for a portal.
function M.Hover(a, via, b)
	local list = {}
	if a and b then
		if via then list = { { a, via, false }, { via, b, true } } else list = { { a, b, true } } end
	elseif via and b then
		list = { { via, b, true } }
	end
	drawLines(glow, list)
	-- the line runs out to the place, as at a flight master
	local sig = a and b and ("%.3f %.3f %.3f %.3f"):format(a[1], a[2], b[1], b[2]) or ""
	if sig == M.hovered then return end
	M.hovered = sig
	local began2 = GetTime()
	over:SetScript("OnUpdate", #list > 0 and function(self)
		local f = math.min(1, (GetTime() - began2) / 0.15)
		for i, seg in ipairs(list) do
			local x1, y1 = px(seg[1])
			local x2, y2 = px(seg[2])
			glow[i]:SetEndPoint("TOPLEFT", clip, x1 + (x2 - x1) * f, y1 + (y2 - y1) * f)
		end
		if f >= 1 then self:SetScript("OnUpdate", nil) end
	end or nil)
end

function M.Focus(name)
	M.focus = name
	for _, p in ipairs(pins) do if p:IsShown() then M.PaintPin(p) end end
end
