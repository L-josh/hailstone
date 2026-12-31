-- Module: UI.Food
-- Purpose: The Mages: portals, and water and food. Those where I am come first, then the cheapest, ties shuffled.
-- API: (a screen)

local _, W = ...
local Mod = W.Module("UI.Food", { "UI.Kit", "UI.Map", "UI.Progress", "UI.Ride" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local MAX = 6
local want = { water = 1, food = 1 }
local list, ports, progress, steps, shop, seg, find, open
local group
local mode = 1 -- 1 portals, 2 food and water
local tie = {}

local function mapName(id)
	local info = id and type(C_Map) == "table" and K.call(C_Map.GetMapInfo, id)
	return type(info) == "table" and W.Str(info.name) or ""
end

-- the best kind this Mage makes that I can use
local function best(c, kind)
	local E = W.Eats
	local pick = E.BestRank(kind, E.MyLevel() or 1, kind == "water" and c.maxWater or kind == "food" and c.maxFood or nil)
	return pick and pick.id
end

local function can(c, kind)
	if want[kind] == 0 then return true end
	local most, bags = c[kind == "water" and "maxWater" or "maxFood"], c[kind]
	return (most == nil or most > 0) and best(c, kind) ~= nil or bags == "r" or (tonumber(bags) or 0) >= want[kind] * 20
end

local function before(a, b)
	if (a.sameZone == true) ~= (b.sameZone == true) then return a.sameZone == true end -- (the others must travel to me)
	if a.fee ~= b.fee then return a.fee < b.fee end
	return a.tie < b.tie
end
Mod.before = before

local function mages()
	local out, short = {}, false
	for _, c in ipairs(W.Eats and W.Eats.Couriers() or {}) do
		local mine = c.key == W.myKey or W.IsHidden(c.key)
		if not mine and not (can(c, "water") and can(c, "food")) then short = true
		elseif not mine then
			tie[c.key] = tie[c.key] or math.random()
			c.tie = tie[c.key]
			out[#out + 1] = c
		end
	end
	table.sort(out, before)
	return out, short
end

-- A portal needs me at the Mage: those where I am first, each half in the usual order (first those to the city I came for).
local toCity
local function portals()
	local first, here, away = {}, {}, {}
	local place = W.DestHere()
	for _, o in ipairs(UI.Offers(nil, { portal = true })) do
		o.here = W.SamePlace(place, o.from)
		local t = toCity and W.SamePlace(o.place, toCity) and first or o.here and here or away
		t[#t + 1] = o
	end
	for _, t in ipairs({ here, away }) do for _, o in ipairs(t) do first[#first + 1] = o end end
	return first
end

local WHY = { combat = "In combat", mage = "Went offline", live = "You already have an order", limit = "Too many orders", zone = "Zone unknown", fee = "Price changed", off = "Closed" }

local function order(b)
	local c = b.mage
	if not c or GetTime() - (b.since or 0) < (b.dearer and 1.5 or 0.4) then return end -- (the row changed under the mouse)
	local rows = {}
	for _, kind in ipairs({ "water", "food" }) do
		if want[kind] > 0 then rows[#rows + 1] = { item = best(c, kind) or (kind == "water" and "w" or "f"), stacks = want[kind] } end
	end
	W.Sound("click")
	local id, why, n = W.Eats.PlaceOrder(c.key, rows, b.fee)
	if not id then UI.Toast(why == "wait" and W.Lf("Wait %ds", n or 0) or L[WHY[why or ""] or "Not sent. Try again"], "warn") end
	UI.Refresh(true)
	if id then UI.Shrink() end
end

local function base(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(290, 56)
	r:EnableMouse(true)
	K.Plate(r)
	return r
end

local function row(parent)
	local r = base(parent)
	r.name = K.Text(r, "GameFontNormal", 14, -11, 182)
	r.sub = K.Text(r, "GameFontHighlightSmall", 14, -29, 182)
	r.price = K.Button(r, "", 84, 32, order)
	r.price:SetPoint("RIGHT", -10, 0)
	r:SetScript("OnEnter", function(self) UI.Map.Hover(UI.Map.ZoneXY(self.item.map), nil, UI.Map.MeXY()) end)
	r:SetScript("OnLeave", function() UI.Map.Hover() end)
	return r
end

local function fill(r, c)
	r.name:SetText(W.ShowName(c.name, "mage", "as"))
	K.Class(r.name, "MAGE")
	r.sub:SetText(mapName(c.map))
	local col = c.sameZone and C.here or C.quiet
	r.sub:SetTextColor(col[1], col[2], col[3])
	local b = r.price
	local same = b.mage and b.mage.key == c.key
	if not same or b.fee ~= c.fee then b.since, b.dearer = GetTime(), same and c.fee > b.fee end
	b.mage, b.fee = c, c.fee
	local poor = (W.Num(K.call(GetMoney)) or 0) < c.fee
	b:SetText((poor and "|cffff2020" or "") .. K.Money(c.fee) .. (poor and "|r" or ""))
	b:SetEnabled(want.water + want.food > 0 and not W.InCombat() and not poor)
end

local function portRow(parent)
	local r = base(parent)
	r.icon = K.Round(r, 34)
	r.icon:SetPoint("LEFT", 12, 0)
	r.name = K.Text(r, "GameFontNormal", 58, -11, 148)
	r.sub = K.Text(r, "GameFontHighlightSmall", 58, -29)
	r.from = K.Text(r, "GameFontHighlightSmall")
	r.from:SetPoint("LEFT", r.sub, "RIGHT", 12, 0)
	r.price = K.Button(r, "", 84, 32)
	r.price:SetPoint("RIGHT", -10, 0)
	UI.ArmPrice(r.price)
	local function enter() UI.HoverOffer(r.item) end
	local function leave() UI.HoverOffer() end
	r:SetScript("OnEnter", enter)
	r:SetScript("OnLeave", leave)
	r.price:HookScript("OnEnter", enter)
	r.price:HookScript("OnLeave", leave)
	return r
end

local function fillPort(r, o)
	r.icon.tex:SetTexture(UI.OfferIcon("portal", o.place))
	r.name:SetText(W.PlaceLabel(o.place))
	-- the name gives way, never the Mage's place
	r.from:SetText(W.Lf("in %s", W.PlaceLabel(o.from)))
	r.sub:SetWidth(0)
	r.sub:SetText(W.ShowName(o.name, "mage"))
	K.Class(r.sub, "MAGE")
	local room = 136 - math.min(80, W.Num(r.from:GetUnboundedStringWidth()) or 60)
	local wide = W.Num(r.sub:GetUnboundedStringWidth()) or 0
	if wide > room then r.sub:SetWidth(room) end
	r.from:SetWidth(math.max(1, 136 - math.min(wide, room)))
	local c = o.here and C.here or C.quiet
	r.from:SetTextColor(c[1], c[2], c[3])
	r.price:SetShown(o.state ~= "gone")
	UI.FillPrice(r.price, o)
end

-- icon, less, number, more
local function stepper(parent, x, kind, id, art)
	local s = { icon = K.Round(parent, 30) }
	s.icon:SetPoint("TOPLEFT", x, -58)
	s.icon.tex:SetTexture(K.ItemIcon(id, art))
	s.icon:EnableMouse(true)
	s.icon:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local pick = W.Eats.BestRank(kind, W.Eats.MyLevel() or 1)
		GameTooltip:SetItemByID(pick and pick.id or id)
		GameTooltip:Show()
	end)
	s.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local function arrow(px, art2, d)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(24, 24)
		b:SetPoint("TOPLEFT", px, -61)
		b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art2 .. "-Up")
		b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art2 .. "-Down")
		b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. art2 .. "-Disabled")
		b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
		b:SetScript("OnClick", function()
			want[kind] = math.max(0, want[kind] + d)
			UI.Refresh(true)
		end)
		return b
	end
	s.less, s.more = arrow(x + 34, "PrevPage", -1), arrow(x + 120, "NextPage", 1)
	s.n = K.Text(parent, "GameFontHighlightSmall", x + 58, -67, 62, "CENTER")
	s.kind = kind
	return s
end

-- The Mages on the map, one pin for each zone.
local function pinsOf(items)
	local pins, zones = {}, {}
	for _, c in ipairs(items) do
		local id = c.map or c.mapID
		local z = zones[id or 0]
		local at = not z and UI.Map.ZoneXY(id)
		if at then
			z = { x = at[1], y = at[2], name = mapName(id), label = mapName(id), n = 0, art = "groupfinder-icon-class-mage", who = {} }
			zones[id or 0], pins[#pins + 1] = z, z
		end
		if z and not z.who[c.key] then z.who[c.key], z.n = true, z.n + 1 end
	end
	return pins
end

---------------------------------------------------------------------------
-- Mages without the addon, by /who
---------------------------------------------------------------------------

local F = W.FindMage
local function foundRow(parent)
	local r = base(parent)
	r.name = K.Text(r, "GameFontNormal", 14, -11, 160)
	r.sub = K.Text(r, "GameFontHighlightSmall", 14, -29, 160)
	r.act = K.Button(r, "", 108, 32)
	r.act:SetPoint("RIGHT", -10, 0)
	UI.Secure.Arm(r.act, function()
		local m = r.item
		find.price.gold:ClearFocus() -- (a price just typed counts)
		find.price.silver:ClearFocus()
		if m.here or m.said then return nil end
		return F.WhisperMacro(m) or false
	end, function(_, sent)
		local m = r.item
		if m.here then
			local _, unit = K.ClassOf(m.key)
			if K.Near(unit) then K.Trade(unit) else UI.Toast(L["Too far to trade"], "warn") end
		elseif m.said then
			local ok, why = F.Invite(m)
			if not ok and why == "lead" then UI.Toast(L["Only the leader can invite"], "warn") end
		elseif sent then F.Whispered(m) end
		UI.Refresh(true)
	end)
	return r
end
local function fillFound(r, m)
	r.name:SetText(W.ShowName(m.name, "mage", "as"))
	K.Class(r.name, "MAGE")
	local up = m.here and m.paid and m.upTill and m.upTill > W.Now()
	local c = (up or m.said and not m.here) and C.green or m.no and not m.here and C.red or C.quiet
	r.sub:SetText(up and L["Click the portal"] or m.here and L["In group"]
		or m.said and (m.deal and W.PlaceLabel(m.deal[1]) .. "  " .. K.Money(m.deal[2]) or m.asks and K.Money(m.asks) or m.words or L["Replied"]) or m.no and L["Said no"]
		or (m.level or "") .. "  " .. (m.area or ""))
	r.sub:SetTextColor(c[1], c[2], c[3])
	local invited = m.invitedAt and W.Now() - m.invitedAt < 30
	r.act:SetText(m.here and (m.paid and L["Paid"] or L["Pay"] .. "  " .. K.Money(F.Owed(m))) or m.said and (invited and L["Invited"] or L["Invite"]) or m.asked and L["Whispered"] or L["Whisper"])
	r.act:SetEnabled(m.here and not m.paid or not m.here and (m.said and not invited or not m.said and not m.asked) or false)
end

local function buildFind(f)
	find = CreateFrame("Frame", nil, f)
	find:SetAllPoints()
	UI.BackHead(find, -58, function()
		open = nil
		UI.Refresh(true)
	end).text:SetText(L["Portal to"])
	find.cities = {}
	K.Text(find, "GameFontNormal", 10, -156, 200):SetText(L["Price"])
	find.price = K.MoneyBox(find, 4, -174, F.Price, F.SetPrice)
	find.list = K.List(find, 4, -226, 300, 232, 58, foundRow, fillFound)
	find.go = K.Big(find, 300, 40, function()
		find.price.gold:ClearFocus()
		find.price.silver:ClearFocus()
		F.Search()
		UI.Refresh(true)
	end)
	find.go:SetPoint("BOTTOM", 0, 8)
	function find:Fill()
		local all, now = F.Cities(), F.City()
		for i, c in ipairs(all) do
			local b = self.cities[i]
			if not b then
				b = UI.Switch(self, -78)
				b:SetScript("OnClick", function(s)
					W.Sound("click")
					F.SetCity(s.city)
					UI.Refresh(true)
				end)
				self.cities[i] = b
			end
			b:Put(i, #all, c)
			b:Paint(c == now)
		end
		for i = #all + 1, #self.cities do self.cities[i]:Hide() end
		self.price:Load()
		local zone, wait = F.Next(), math.ceil(W.WhoWait())
		self.list:Set(F.List(), W.WhoOpen() and L["Searching"] or not F.Failed() and F.Searched() and W.Lf("No Mages in %s", F.Searched()) or "")
		local word = F.Failed() and L["Try again"] or W.Lf("Search %s", zone or "")
		self.go:Set(wait > 0 and (F.Failed() and word or L["Search"]) .. "  " .. UI.Clock(wait) or word, wait == 0 and zone ~= nil and not W.InCombat())
	end
end

-- The Mages who sell a portal to a city, from another page.
function UI.OpenPortals(city)
	mode, open, toCity = 1, nil, city
	UI.Open("Food")
	UI.Refresh(true)
end

UI.Screen("Food", {
	build = function(f)
		seg = K.Segments(f, 4, -4, 300, { L["Portals"], L["Food and water"] }, function(i)
			mode, open = i, nil
			UI.Refresh(true)
		end)
		ports = K.List(f, 4, -56, 300, 406, 58, portRow, fillPort)
		buildFind(f)
		ports.find = K.Big(f, 300, 40, function()
			open = true
			if not F.Searched() and not W.WhoOpen() then F.Search() end
			UI.Refresh(true)
		end)
		ports.find:SetPoint("BOTTOM", 0, 8)
		ports.find:Set(L["Find a Mage"], true)
		group = K.Text(f, "GameFontRed", nil, nil, 300, "CENTER")
		group:SetPoint("BOTTOM", 0, 56)
		group:SetText(L["Leave your group to book"])
		shop = CreateFrame("Frame", nil, f)
		shop:SetAllPoints()
		steps = { stepper(shop, 4, "water", 8079, "Interface\\Icons\\INV_Drink_18"),
			stepper(shop, 156, "food", 22895, "Interface\\Icons\\INV_Misc_Food_73CinnamonRoll") }
		list = K.List(shop, 4, -108, 300, 418, 58, row, fill)
		progress = UI.Progress(f)
	end,
	show = function()
		tie = {}
		local t = not toCity and W.Ports.Active() and W.Ports.Trip()
		if t then mode, open, toCity = 1, nil, t.place elseif UI.FoodJourney() then mode, open = 2, nil end -- (the page a Cancel leads back to)
		W.Ports.Ask()
		if W.Eats and W.Eats.AskMages then W.Eats.AskMages() end
	end,
	hide = function()
		toCity = nil
		UI.HoverOffer()
	end,
	fresh = function() mode, open, ports.top, list.top = 1, nil, 0, 0 end,
	refresh = function()
		local trip = UI.Journey()
		local j = trip and trip.kind == "portal" and trip or UI.FoodJourney()
		seg:SetShown(j == nil)
		seg:Set(mode)
		local finding = j == nil and mode == 1 and open == true
		find:SetShown(finding)
		ports.find:SetShown(j == nil and mode == 1 and not finding)
		ports:SetShown(j == nil and mode == 1 and not finding)
		shop:SetShown(j == nil and mode == 2)
		progress:Set(j)
		group:SetShown(j == nil and mode == 1 and not finding and W.InGroup())
		if j or mode == 2 or finding then ports.bar:Hide() end
		if not finding then find.list.bar:Hide() end
		if j then return end
		if finding then
			find:Fill()
			return UI.Map.Draw({ me = UI.Map.MeXY(), pins = {} })
		end
		local me = UI.Map.MeXY()
		if mode == 1 then
			local offers = portals()
			ports:Set(UI.Steady(ports, offers, "ports"), L["No Mages online"])
			return UI.Map.Draw({ me = me, pins = pinsOf(offers) })
		end
		for _, s in ipairs(steps) do
			s.n:SetText(W.Lf(s.kind == "water" and "%d water" or "%d food", want[s.kind] * 20))
			s.less:SetEnabled(want[s.kind] > 0)
			s.more:SetEnabled(want.water + want.food < MAX)
		end
		local items, short = mages()
		list:Set(items, short and L["No Mage can fill this"] or L["No Mages online"])
		UI.Map.Draw({ me = me, pins = pinsOf(items) })
	end,
})
