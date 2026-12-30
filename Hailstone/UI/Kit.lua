-- Module: UI.Kit
-- Purpose: The pieces every screen is built from: the game's own fonts, art, buttons and lists.
-- API: W.UI, UI.C; Mod.Text, Icon, SpellIcon, Atlas, Button, Big, Divider, Money, Class, List, MoneyBox, Check, Choice, Segments, Search, PlaceBox, Menu;
--   for the engine: Mod.ui, OverMap, StrataRank, ScreenOrigin

local _, W = ...
local Mod = W.Module("UI.Kit", {})
local UI = type(W.UI) == "table" and W.UI or {}
W.UI = UI
UI.state = { screens = {}, tab = "Ride" }
Mod.ui = UI.state

UI.LOGO = "Interface\\AddOns\\Hailstone\\Art\\Logo"
UI.C = {
	gold = { 1, 0.82, 0 }, white = { 1, 1, 1 }, quiet = { 0.64, 0.61, 0.56 }, cream = { 0.95, 0.9, 0.75 }, off = { 0.5, 0.5, 0.5 },
	green = { 0.1, 1, 0.1 }, here = { 0.25, 0.75, 0.25 }, red = { 1, 0.125, 0.125 }, live = { 0.45, 0.85, 1 }, idle = { 0.8, 0.76, 0.68 },
	dark = { 0.42, 0.39, 0.35 }, ink = { 0.11, 0.06, 0.01 },
}
local C = UI.C

local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d = pcall(fn, ...)
	if ok then return a, b, c, d end
end
Mod.call = call

---------------------------------------------------------------------------
-- Text and art
---------------------------------------------------------------------------

-- A line of fixed width that never wraps: a long name is cut, nothing moves.
local SMALLER = { GameFontNormal = "GameFontNormalSmall", GameFontHighlight = "GameFontHighlightSmall", GameFontNormalLarge = "GameFontNormal" }
-- One size smaller where the text would be cut (other languages are longer).
local function fitted(fs, font)
	local small, set, is = SMALLER[font], fs.SetText, false
	if not small then return end
	function fs:SetText(text)
		set(self, text)
		if self:CanWordWrap() then return end
		local function size(to)
			local r, g, b, a = self:GetTextColor()
			self:SetFontObject(to)
			self:SetTextColor(r, g, b, a)
		end
		if is then size(font) end
		is = (W.Num(self:GetUnboundedStringWidth()) or 0) > (W.Num(self:GetWidth()) or 0) + 1
		if is then size(small) end
	end
end
function Mod.Text(parent, font, x, y, w, justify, colour)
	local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
	fitted(fs, font or "GameFontNormal")
	if x then fs:SetPoint("TOPLEFT", x, y) end
	if w then fs:SetWidth(w) end
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	if colour then fs:SetTextColor(colour[1], colour[2], colour[3]) end
	return fs
end

-- A title in the large font, in the normal one when it would be cut.
function Mod.Title(fs, text)
	fs:SetFontObject("GameFontNormalLarge")
	fs:SetText(text)
	if (W.Num(fs:GetUnboundedStringWidth()) or 0) > (W.Num(fs:GetWidth()) or 0) - 10 then fs:SetFontObject("GameFontNormal") end
end

-- What this client has under a name: its info, or nil.
local atlasKnown = {}
function Mod.HasAtlas(name)
	if atlasKnown[name] == nil then
		atlasKnown[name] = type(C_Texture) == "table" and call(C_Texture.GetAtlasInfo, name) or false
	end
	return atlasKnown[name] or nil
end

-- Puts an atlas on a texture, or a file when this client lacks it.
function Mod.Atlas(tex, name, file, l, r, t, b)
	if Mod.HasAtlas(name) then
		tex:SetAtlas(name)
	elseif file then
		tex:SetTexture(file)
		if l then tex:SetTexCoord(l, r, t, b) end
	end
	return tex
end

-- Art that stretches from its middle, so its corners keep their shape. m: the corner's size, for art that names none itself.
function Mod.Slice(tex, name, m, l, t, r, b)
	local a = Mod.HasAtlas(name)
	if a then tex:SetAtlas(name) else tex:SetColorTexture(0.07, 0.05, 0.04, 0.9) end
	if a and not a.sliceData and tex.SetTextureSliceMargins then tex:SetTextureSliceMargins(m, m, m, m) end
	if l then
		tex:SetPoint("TOPLEFT", l, t)
		tex:SetPoint("BOTTOMRIGHT", r, b)
	end
	return tex
end

-- The window's dark ground and bronze edge, on any frame.
function Mod.Panel(f)
	local back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	back:SetPoint("TOPLEFT", 5, -5)
	back:SetPoint("BOTTOMRIGHT", -5, 5)
	back:SetColorTexture(0.07, 0.045, 0.03, 0.97)
	Mod.Slice(f:CreateTexture(nil, "BORDER"), "heavybronze-frame-basic", 26, -4, 4, 4, -4)
end

-- The game's own row plate: dark, lighter under the mouse, gold when chosen (row.gold).
function Mod.Plate(row, kind)
	local a = "common-button-list-" .. (kind or "mid2")
	local bg = Mod.Slice(row:CreateTexture(nil, "BACKGROUND"), a, 14, -4, 4, 4, -4)
	bg:SetAlpha(0.85)
	-- (the game draws HIGHLIGHT over the row's words: added as a glow, or it hides them)
	local lit = Mod.Slice(row:CreateTexture(nil, "HIGHLIGHT"), a .. "-hover", 14, -4, 4, 4, -4)
	lit:SetBlendMode("ADD")
	lit:SetAlpha(0.4)
	row.gold = Mod.Slice(row:CreateTexture(nil, "BORDER"), a .. "-selected", 14, -4, 4, 4, -4)
	row.gold:Hide()
	return bg
end

-- A round picture in a bronze ring. f.tex takes the picture.
function Mod.Round(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetPoint("TOPLEFT", 1, -1)
	f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local mask = f:CreateMaskTexture()
	mask:SetAllPoints(f.tex)
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	f.tex:AddMaskTexture(mask)
	local ring = f:CreateTexture(nil, "OVERLAY")
	ring:SetPoint("TOPLEFT", -size * 0.1, size * 0.1)
	ring:SetPoint("BOTTOMRIGHT", size * 0.1, -size * 0.1)
	Mod.Atlas(ring, "character-create-icon-circle-frame")
	return f
end
function Mod.ClassIcon(f, class)
	f.tex:SetTexCoord(0, 1, 0, 1)
	if Mod.HasAtlas("classicon-" .. class:lower()) then f.tex:SetAtlas("classicon-" .. class:lower()) end
end

-- A spell or item icon on a thin black square.
function Mod.Icon(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", -1, 1)
	bg:SetPoint("BOTTOMRIGHT", 1, -1)
	bg:SetColorTexture(0, 0, 0, 1)
	f.tex = f:CreateTexture(nil, "ARTWORK")
	f.tex:SetAllPoints()
	f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	return f
end

function Mod.SpellIcon(id, fallback)
	return type(C_Spell) == "table" and call(C_Spell.GetSpellTexture, id) or call(rawget(_G, "GetSpellTexture"), id) or fallback
end
function Mod.ItemIcon(id, fallback)
	return type(C_Item) == "table" and id and call(C_Item.GetItemIconByID, id) or fallback
end
UI.SUMMON_ICON = "Interface\\Icons\\Spell_Shadow_Twilight"
local PORTAL_ART = { Stormwind = "PortalStormWind", Ironforge = "PortalIronForge", Darnassus = "PortalDarnassus",
	Orgrimmar = "PortalOrgrimmar", Undercity = "PortalUnderCity", ["Thunder Bluff"] = "PortalThunderBluff" }
function UI.OfferIcon(kind, place)
	if kind ~= "portal" then return Mod.SpellIcon(698, UI.SUMMON_ICON) end
	for _, c in ipairs(W.Ports.CITIES) do
		if c[2] == place then return Mod.SpellIcon(c[3], "Interface\\Icons\\Spell_Arcane_" .. (PORTAL_ART[place] or "PortalStormWind")) end
	end
end

function Mod.Divider(parent, x, y, w)
	local t = parent:CreateTexture(nil, "ARTWORK")
	Mod.Atlas(t, "bank-divider", "Interface\\Common\\UI-TooltipDivider-Transparent")
	t:SetSize(w, 8)
	y = y + 3
	t:SetPoint("TOPLEFT", x, y)
	return t
end

function Mod.Money(copper)
	copper = math.floor(tonumber(copper) or 0)
	return call(rawget(_G, "GetMoneyString"), copper) or W.Money(copper)
end

function Mod.Class(fs, class)
	local c = type(C_ClassColor) == "table" and call(C_ClassColor.GetClassColor, class) or (rawget(_G, "RAID_CLASS_COLORS") or {})[class]
	if c then fs:SetTextColor(c.r, c.g, c.b) else fs:SetTextColor(1, 1, 1) end
end

local unitNames = { "player", "party1", "party2", "party3", "party4" }
for i = 1, 40 do unitNames[#unitNames + 1] = "raid" .. i end
Mod.UNITS = unitNames
-- The class of someone in my group, else nil.
function Mod.ClassOf(key)
	for _, unit in ipairs(unitNames) do
		local name = W.UnitName(unit)
		if name and W.Key(name) == key then
			local _, class = call(UnitClass, unit)
			return W.Plain(class), unit
		end
	end
end

-- Close enough to trade, the zone a unit is in, a unit's face.
function Mod.Near(unit)
	if not unit then return false end
	if W.InCombat() then return true end -- (may not be asked in combat; the game itself says when it is too far)
	local v = call(CheckInteractDistance, unit, 2)
	if v == nil then return false end
	v = W.Plain(v)
	return v == nil or v == true or v == 1
end

-- Close enough to click a portal, and online.
Mod.Beside = W.Beside

-- Opens the trade with a unit, from a click. Refused by the game: the player's own way is named.
function Mod.Trade(unit)
	if not unit then return false end
	if W.Try("trade-open", InitiateTrade, unit) then return true end
	W.UI.Toast(W.L["Right-click the player, then Trade"], "warn")
	return false
end
function Mod.ZoneOf(unit)
	local id = unit and type(C_Map) == "table" and W.Num(call(C_Map.GetBestMapForUnit, unit))
	local info = id and call(C_Map.GetMapInfo, id)
	return type(info) == "table" and W.Str(info.name) or "", id
end
function Mod.Face(tex, unit) SetPortraitTexture(tex, unit) end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------

-- A red button's face: the game's own art, its right end cut to fit a short button.
function Mod.RedFace(b)
	local kind = "128-RedButton"
	local li, ri = Mod.HasAtlas(kind .. "-Left"), Mod.HasAtlas(kind .. "-Right")
	if not (li and ri) then
		local t = b:CreateTexture(nil, "BACKGROUND")
		t:SetAllPoints()
		t:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
		t:SetTexCoord(0, 0.625, 0, 0.6875)
		b.Paint = function(_, on) t:SetDesaturated(not on) end
		return
	end
	local left, right, mid = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
	left:SetPoint("TOPLEFT")
	right:SetPoint("TOPRIGHT")
	mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
	mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	Mod.Atlas(glow, kind .. "-Highlight")
	glow:SetBlendMode("ADD")
	b.Paint = function(self, on, down)
		local tail = not on and "-Disabled" or down and "-Pressed" or ""
		local w, h = self:GetWidth(), self:GetHeight()
		local s = h / li.height
		left:SetAtlas(kind .. "-Left" .. tail)
		mid:SetAtlas("_" .. kind .. "-Center" .. tail)
		left:SetSize(li.width * s, h)
		local whole = ri.width * s
		local room = math.min(whole, w - li.width * s)
		local r = Mod.HasAtlas(kind .. "-Right" .. tail)
		if r and r.file and room < whole then
			right:SetTexture(r.file)
			right:SetTexCoord(r.rightTexCoord - (r.rightTexCoord - r.leftTexCoord) * room / whole, r.rightTexCoord, r.topTexCoord, r.bottomTexCoord)
		else
			right:SetAtlas(kind .. "-Right" .. tail)
		end
		right:SetSize(math.max(1, room), h)
		mid:SetShown(w - li.width * s - room > 0.5)
		glow:SetShown(on and true or false)
	end
end

-- The one main action of a screen. b:Set(text, on).
function Mod.Big(parent, w, h, fn, font)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	Mod.RedFace(b)
	b.label = Mod.Text(b, font or "GameFontNormalLarge", nil, nil, nil, "CENTER")
	b.label:SetPoint("LEFT", 5, 0)
	b.label:SetPoint("RIGHT", -5, 0)
	b:SetFontString(b.label)
	local set = b.SetText
	function b:SetText(text) -- (a long word in another language takes the small font)
		self.label:SetFontObject(font or "GameFontNormalLarge")
		set(self, text)
		if (W.Num(self.label:GetUnboundedStringWidth()) or 0) > self:GetWidth() - 9 then self.label:SetFontObject("GameFontNormalSmall") end
		local c = self:IsEnabled() and C.gold or C.off
		self.label:SetTextColor(c[1], c[2], c[3])
	end
	local function look(self, down)
		local on = self:IsEnabled() and true or false
		self:Paint(on, down)
		self.label:SetTextColor(unpack(on and C.gold or C.off))
	end
	b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then look(self, true) end end)
	b:SetScript("OnMouseUp", function(self) look(self) end)
	b:SetScript("OnEnable", function(self) look(self) end)
	b:SetScript("OnDisable", function(self) look(self) end)
	b:SetScript("OnSizeChanged", function(self) look(self) end)
	b:SetScript("OnClick", function(self, ...)
		Mod.Commit()
		if self.run then self.run(self, ...) end
	end)
	b.run = fn
	function b:Set(text, on)
		self:SetText(text)
		self:SetEnabled(on ~= false)
		look(self)
	end
	look(b)
	return b
end

function Mod.Button(parent, text, w, h, fn)
	local b = Mod.Big(parent, w, h, fn, "GameFontNormal")
	b:SetText(text or "")
	return b
end

-- A small round button with one of the game's icons.
function Mod.IconButton(parent, size, atlas, file, fn, tip)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	for layer, alpha in pairs({ ARTWORK = 1, HIGHLIGHT = 0.5 }) do
		local t = b:CreateTexture(nil, layer)
		t:SetAllPoints()
		Mod.Atlas(t, atlas, file)
		t:SetAlpha(alpha)
		if layer == "HIGHLIGHT" then t:SetBlendMode("ADD") else b.tex = t end
	end
	b:SetScript("OnClick", fn)
	if tip then
		b:SetScript("OnEnter", function(self) Mod.Tip(self, tip) end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	return b
end

---------------------------------------------------------------------------
-- A list: a fixed set of rows over any number of entries, moved by the wheel or the bar
---------------------------------------------------------------------------

function Mod.List(parent, x, y, w, h, pitch, make, fill)
	local list = CreateFrame("Frame", nil, parent)
	list:SetPoint("TOPLEFT", x, y)
	list:SetSize(w, h)
	list:EnableMouseWheel(true)
	list.rows, list.items, list.top = {}, {}, 0
	local shown = math.floor(h / pitch)
	local bar = CreateFrame("Slider", nil, parent)
	bar:SetPoint("TOPRIGHT", list)
	bar:SetSize(8, h)
	bar:SetOrientation("VERTICAL")
	bar:SetValueStep(1)
	bar:SetObeyStepOnDrag(true)
	local track = bar:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	if Mod.HasAtlas("!minimal-scrollbar-track-middle") then track:SetAtlas("!minimal-scrollbar-track-middle") else track:SetColorTexture(0, 0, 0, 0.45) end
	local thumb = bar:CreateTexture(nil, "ARTWORK")
	local native = Mod.HasAtlas("minimal-scrollbar-small-thumb-middle")
	if native then thumb:SetAtlas("minimal-scrollbar-small-thumb-middle") else thumb:SetTexture("Interface\\Buttons\\WHITE8X8") end
	bar:SetThumbTexture(thumb)
	thumb:SetSize(native and 8 or 6, 40)
	if not native then thumb:SetVertexColor(0.55, 0.5, 0.4) end
	list.bar = bar
	local empty = Mod.Text(list, "GameFontDisable", nil, nil, w - 20, "CENTER", C.quiet)
	empty:SetPoint("CENTER", 0, 20)
	list.empty = empty

	function list:Draw()
		for i = 1, shown do
			local item, row = self.items[self.top + i], self.rows[i]
			if item and not row then
				row = make(self)
				row:SetPoint("TOPLEFT", 0, -(i - 1) * pitch)
				self.rows[i] = row
			end
			if row then
				row.item = item
				row:SetWidth(bar:IsShown() and w - 10 or w)
				row:SetShown(item ~= nil)
				if item then fill(row, item, self.top + i) end
			end
		end
	end
	function list:Set(items, emptyText)
		self.items = items
		local most = math.max(0, #items - shown)
		self.top = math.min(self.top, most)
		bar:SetShown(most > 0)
		self.filling = true
		bar:SetMinMaxValues(0, most)
		bar:SetValue(self.top)
		self.filling = false
		empty:SetText(#items == 0 and emptyText or "")
		self:Draw()
	end
	bar:SetScript("OnValueChanged", function(_, v)
		if list.filling then return end
		v = math.floor(v + 0.5)
		if v ~= list.top then
			list.top = v
			list:Draw()
		end
	end)
	list:SetScript("OnMouseWheel", function(_, d) bar:SetValue(list.top - d) end)
	return list
end

function Mod.RowGlow(row)
	local t = row:CreateTexture(nil, "HIGHLIGHT")
	t:SetAllPoints()
	t:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	t:SetBlendMode("ADD")
	return t
end

---------------------------------------------------------------------------
-- Entry: gold and silver, a tick, a choice, and a place
---------------------------------------------------------------------------

-- An entry field in the game's bronze edge.
local function edge(e, h)
	local l, m, r = e:CreateTexture(nil, "BACKGROUND"), e:CreateTexture(nil, "BACKGROUND"), e:CreateTexture(nil, "BACKGROUND")
	l:SetPoint("LEFT")
	l:SetSize(h * 0.4, h)
	r:SetPoint("RIGHT")
	r:SetSize(h * 0.4, h)
	m:SetPoint("TOPLEFT", l, "TOPRIGHT")
	m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
	Mod.Atlas(l, "common-search-border-left")
	Mod.Atlas(m, "common-search-border-middle")
	Mod.Atlas(r, "common-search-border-right")
	e:SetAutoFocus(false)
	e:ClearFocus() -- (one made while its parent shows takes the keyboard at once)
	e:SetScript("OnEscapePressed", e.ClearFocus)
	e:SetScript("OnEnterPressed", e.ClearFocus)
end

-- A press on a button takes the price still being typed first (the game leaves the keyboard in the field).
local entering
function Mod.Commit()
	local e = entering
	entering = nil
	if e and e:HasFocus() then e:ClearFocus() end
end

-- Gold and silver. get() -> copper, set(copper)
function Mod.MoneyBox(parent, x, y, get, set)
	local f = CreateFrame("Frame", nil, parent)
	f:SetPoint("TOPLEFT", x, y)
	f:SetSize(180, 34)
	local function part(px, w, letters, atlas, file, l, r)
		local e = CreateFrame("EditBox", nil, f)
		e:SetSize(w, 34)
		e:SetPoint("TOPLEFT", px, 0)
		e:SetFontObject("GameFontHighlight")
		e:SetTextInsets(10, 26, 0, 0)
		e:SetJustifyH("RIGHT")
		e:SetNumeric(true)
		e:SetMaxLetters(letters)
		edge(e, 34)
		local c = e:CreateTexture(nil, "ARTWORK")
		c:SetSize(15, 15)
		c:SetPoint("RIGHT", -9, 0)
		Mod.Atlas(c, atlas, file, l, r, 0, 1)
		return e
	end
	local gold = part(0, 84, 4, "coin-gold", "Interface\\MoneyFrame\\UI-MoneyIcons", 0, 0.25)
	local silver = part(90, 66, 2, "coin-silver", "Interface\\MoneyFrame\\UI-MoneyIcons", 0.25, 0.5)
	function f:Load()
		if gold:HasFocus() or silver:HasFocus() then return end
		local v = tonumber(get()) or 0
		gold:SetText(tostring(math.floor(v / 10000)))
		silver:SetText(tostring(math.floor(v % 10000 / 100)))
	end
	local function keep() -- (a price left empty is 1 silver, the least these two boxes can show)
		local typed = (tonumber(gold:GetText()) or 0) * 10000 + (tonumber(silver:GetText()) or 0) * 100
		set(typed)
		if typed == 0 and get() == W.MIN_PRICE then set(100) end
		return typed
	end
	local function save()
		local typed = keep()
		W.After(0.05, function() -- (from gold to silver: not done typing yet)
			if gold:HasFocus() or silver:HasFocus() then return end
			local kept = tonumber(get()) or 0
			if kept > typed then UI.Toast(W.Lf("%s minimum", W.Money(kept)), "warn") end
			f:Load()
		end)
		UI.Refresh()
	end
	for _, e in ipairs({ gold, silver }) do
		e:HookScript("OnEditFocusLost", save)
		e:HookScript("OnTextChanged", function(_, user) -- (the page follows what is typed)
			if not user then return end
			keep()
			UI.Refresh()
		end)
		e:HookScript("OnEditFocusGained", function(self) entering = self end)
	end
	gold:SetScript("OnTabPressed", function() silver:SetFocus() end)
	silver:SetScript("OnTabPressed", function() gold:SetFocus() end)
	f.gold, f.silver = gold, silver
	return f
end

-- A tick with its words. get() -> bool, set(bool)
function Mod.Check(parent, x, y, text, get, set)
	local b = CreateFrame("Button", nil, parent)
	b:SetPoint("TOPLEFT", x, y)
	b.label = Mod.Text(b, "GameFontHighlight", nil, nil, nil)
	b.label:SetPoint("LEFT", 32, 0)
	b.label:SetText(text)
	b:SetSize(40 + (W.Num(b.label:GetStringWidth()) or 100), 26)
	local bg, on = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "ARTWORK")
	for _, t in ipairs({ bg, on }) do
		t:SetSize(26, 25)
		t:SetPoint("LEFT")
	end
	Mod.Atlas(bg, "checkbox-minimal", "Interface\\Buttons\\UI-CheckBox-Up")
	Mod.Atlas(on, "checkmark-minimal", "Interface\\Buttons\\UI-CheckBox-Check")
	function b:Load() on:SetShown(get() and true or false) end
	b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 0.82, 0) end)
	b:SetScript("OnLeave", function(self) self.label:SetTextColor(1, 1, 1) end)
	b:SetScript("OnClick", function()
		W.Sound("click")
		set(not get())
		UI.Refresh(true)
	end)
	return b
end

-- Words, then one of several values between two arrows.
function Mod.Choice(parent, x, y, w, text, get, set, values, show)
	local f = CreateFrame("Frame", nil, parent)
	f:SetPoint("TOPLEFT", x, y)
	f:SetSize(w, 26)
	f.label = Mod.Text(f, "GameFontHighlight", nil, nil, w - 120)
	f.label:SetPoint("LEFT", 2, 0)
	f.label:SetText(text)
	f.value = Mod.Text(f, "GameFontNormal", nil, nil, 60, "CENTER")
	f.value:SetPoint("RIGHT", -24, 0)
	local function at()
		local v, best = get(), 1
		for i, x2 in ipairs(values) do if math.abs(x2 - v) < math.abs(values[best] - v) then best = i end end
		return best
	end
	local function arrow(art, d)
		local b = CreateFrame("Button", nil, f)
		b:SetSize(26, 26)
		b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art .. "-Up")
		b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art .. "-Down")
		b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art .. "-Disabled")
		b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
		b:SetScript("OnClick", function()
			W.Sound("click")
			set(values[math.max(1, math.min(#values, at() + d))])
			UI.Refresh(true)
		end)
		return b
	end
	f.less, f.more = arrow("PrevPage", -1), arrow("NextPage", 1)
	f.more:SetPoint("RIGHT")
	f.less:SetPoint("RIGHT", -82, 0)
	function f:Load()
		local i = at()
		self.value:SetText(show(get()))
		self.less:SetEnabled(i > 1)
		self.more:SetEnabled(i < #values)
	end
	return f
end

-- Two or three words in a row, one of them chosen. s:Set(i)
function Mod.Segments(parent, x, y, w, words, pick, h)
	h = h or 34
	local s = CreateFrame("Frame", nil, parent)
	s:SetPoint("TOPLEFT", x, y)
	s:SetSize(w, h + 6)
	local each = w / #words
	s.b = {}
	for i, word in ipairs(words) do
		local b = CreateFrame("Button", nil, s)
		b:SetSize(each - 4, h)
		b:SetPoint("LEFT", (i - 1) * each + 2, 0)
		Mod.Plate(b, "small")
		b.label = Mod.Text(b, "GameFontNormal", nil, nil, each - 16, "CENTER")
		b.label:SetPoint("CENTER")
		b.label:SetText(word)
		b:SetScript("OnClick", function()
			W.Sound("click")
			pick(i)
		end)
		s.b[i] = b
	end
	function s:Set(at)
		for i, b in ipairs(self.b) do
			b.gold:SetShown(i == at)
			local c = i == at and C.white or C.gold
			b.label:SetTextColor(c[1], c[2], c[3])
		end
	end
	return s
end

-- The big search field. changed() on every letter, enter() on Enter.
function Mod.Search(parent, x, y, w, hint, changed, enter)
	local e = CreateFrame("EditBox", nil, parent)
	e:SetPoint("TOPLEFT", x, y)
	e:SetSize(w, 40)
	e:SetMaxLetters(32)
	e:SetFontObject("GameFontHighlightLarge")
	e:SetTextInsets(38, 34, 0, 0)
	edge(e, 40)
	local glass = e:CreateTexture(nil, "ARTWORK")
	glass:SetSize(20, 20)
	glass:SetPoint("LEFT", 12, 0)
	e.glass = glass
	Mod.Atlas(glass, "common-search-magnifyingglass", "Interface\\Common\\UI-Searchbox-Icon")
	e.hint = Mod.Text(e, "GameFontHighlightLarge", nil, nil, nil, "LEFT", C.quiet)
	e.hint:SetPoint("LEFT", 38, 0)
	e.hint:SetText(hint)
	local clear = Mod.IconButton(e, 18, "common-search-clearbutton", "Interface\\FriendsFrame\\ClearBroadcastIcon", function()
		e:SetText("")
		e:ClearFocus()
	end)
	clear:SetPoint("RIGHT", -12, 0)
	clear:Hide()
	e:SetScript("OnTextChanged", function(self)
		local some = self:GetText() ~= ""
		self.hint:SetShown(not some)
		clear:SetShown(some)
		changed()
	end)
	e:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		if enter and self:GetText() ~= "" then enter() end
	end)
	return e
end

-- A place typed by hand, with matches under it. get() -> text, set(name or "")
function Mod.PlaceBox(parent, x, y, w, hint, get, set)
	local e = Mod.Search(parent, x, y, w, type(hint) == "function" and "" or hint, function() end)
	local drop = CreateFrame("Frame", nil, e, "TooltipBackdropTemplate")
	drop:SetPoint("TOPLEFT", e, "BOTTOMLEFT", 0, 2)
	drop:SetFrameStrata("DIALOG")
	drop:Hide()
	local rows = {}
	local function pick(name)
		e.picked = name
		e:SetText(name ~= "" and W.PlaceLabel(name) or "")
		e:ClearFocus()
		drop:Hide()
		set(name)
	end
	for i = 1, 6 do
		local b = CreateFrame("Button", nil, drop)
		b:SetSize(w - 12, 26)
		b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 26)
		b.label = Mod.Text(b, "GameFontHighlight", 8, -7, w - 28)
		Mod.RowGlow(b)
		b:SetScript("OnClick", function(self) pick(self.place) end)
		rows[i] = b
	end
	local function match()
		local found = e:HasFocus() and W.SearchPlaces(e:GetText(), 6) or {}
		for i, b in ipairs(rows) do
			b.place = found[i] and found[i].name
			b:SetShown(b.place ~= nil)
			if b.place then b.label:SetText(W.PlaceLabel(b.place)) end
		end
		drop:SetSize(w, #found * 26 + 12)
		drop:SetShown(#found > 0)
	end
	e:HookScript("OnTextChanged", function(self, user)
		if user then match() elseif self:GetText() == "" and self.picked and self.picked ~= "" and not self.loading then pick("") end
	end)
	e:SetScript("OnEnterPressed", function() pick(rows[1]:IsShown() and rows[1].place or W.CleanDest(e:GetText())) end)
	-- a place typed out in full counts without Enter
	e:HookScript("OnEditFocusLost", function(self)
		local text = self:GetText()
		W.After(0.2, function()
			drop:Hide()
			local p = text ~= "" and self:GetText() == text and W.ExactPlace(text)
			if p and p.name ~= self.picked then pick(p.name) end
			self:Load()
		end)
	end)
	function e:Load()
		if self:HasFocus() then return end
		self.loading = true
		self.picked = get() or ""
		if type(hint) == "function" then
			self.hint:SetText(hint())
			self.hint:SetTextColor(1, 1, 1)
		end
		self:SetText(self.picked ~= "" and W.PlaceLabel(self.picked) or "")
		self.loading = nil
	end
	return e
end

-- A right-click style menu: { { text, fn }, ... } under a title.
function Mod.Menu(owner, title, items)
	local MU = rawget(_G, "MenuUtil")
	if type(MU) ~= "table" or type(MU.CreateContextMenu) ~= "function" then return end
	MU.CreateContextMenu(owner, function(_, root)
		if title then root:CreateTitle(title) end
		for _, it in ipairs(items) do root:CreateButton(it[1], it[2]) end
	end)
end

function Mod.Tip(owner, title, line)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title, 1, 0.82, 0)
	if line then GameTooltip:AddLine(line, 1, 1, 1) end
	GameTooltip:Show()
end

---------------------------------------------------------------------------
-- What the engine asks the window for
---------------------------------------------------------------------------

local RANK = { WORLD = 1, BACKGROUND = 2, LOW = 3, MEDIUM = 4, HIGH = 5, DIALOG = 6, FULLSCREEN = 7, FULLSCREEN_DIALOG = 8, TOOLTIP = 9 }
function Mod.StrataRank(strata) return RANK[strata or ""] or 0 end

-- Where something must lie to be over the open world map: strata, level, and a word that changes when the map opens or shuts.
function Mod.OverMap(strata, level)
	local map = rawget(_G, "WorldMapFrame")
	local up = type(map) == "table" and map.IsShown and map:IsShown() == true
	if up and Mod.StrataRank(strata) < RANK.FULLSCREEN_DIALOG then strata = "FULLSCREEN_DIALOG" end
	return strata, level, up and "map" or ""
end

-- UIParent's bottom left corner in screen units.
function Mod.ScreenOrigin()
	local s = W.Num(UIParent:GetEffectiveScale()) or 1
	return (W.Num(UIParent:GetLeft()) or 0) * s, (W.Num(UIParent:GetBottom()) or 0) * s
end
