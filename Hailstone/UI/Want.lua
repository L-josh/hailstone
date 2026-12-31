-- Module: UI.Want
-- Purpose: A place nobody summons to. The rider asks for a summon there at a price (W.Bounty); every Warlock in that zone gets
--   a card. Each one who opens there comes to the rider as a card to book; the request goes on until one is booked. Warlocks on Wuber see the same request in its own list.
-- API: UI.WantPanel(side) -> panel with panel:Set(place or nil, whether somebody is there), UI.Wanting() -> the open request or nil, UI.WantClock(),
--   UI.WantPins() -> what riders ask for, for a Warlock's map

local _, W = ...
local Mod = W.Module("UI.Want", { "UI.Kit", "UI.Map", "UI.Secure" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local ASK_AGAIN = 600 -- one card for a place in ten minutes

function UI.Wanting() return W.Bounty and W.Bounty.Mine() end
function UI.WantClock()
	local b = UI.Wanting()
	return b and UI.Clock(b.left or 0) or ""
end

---------------------------------------------------------------------------
-- The rider: a place without Warlocks
---------------------------------------------------------------------------

local function price() return math.max(W.MIN_PRICE, W.Int(W.db.wantPrice) or 10000) end

function UI.WantPanel(f)
	local p = CreateFrame("Frame", nil, f)
	p:SetPoint("TOPLEFT", 4, -50)
	p:SetPoint("BOTTOMRIGHT", -4, 0)
	p.none = K.Text(p, "GameFontHighlightLarge", nil, nil, 280, "CENTER", C.quiet)
	p.none:SetPoint("TOP", 0, -120)
	p.form = CreateFrame("Frame", nil, p)
	p.form:SetPoint("TOPLEFT", 0, -180)
	p.form:SetSize(300, 70)
	K.Text(p.form, "GameFontNormal", 6, 0, 200):SetText(L["Price"])
	local fixed, went = -9, -9 -- when a price too low was put right, and when the button last did something
	p.price = K.MoneyBox(p.form, 0, -18, price, function(v)
		v = math.floor(tonumber(v) or 0)
		fixed = v < 100 and GetTime() or -9
		W.db.wantPrice = math.max(100, math.min(99999999, v))
	end)
	p.spin = CreateFrame("Frame", nil, p, "LoadingSpinnerTemplate")
	p.spin:SetSize(48, 48)
	p.spin:SetPoint("TOP", 0, -60)
	-- a Mage sells the way there: opens the Mages with that city
	p.portal = CreateFrame("Button", nil, p)
	p.portal:SetPoint("TOPLEFT", 0, -270)
	p.portal:SetSize(300, 44)
	K.Plate(p.portal)
	K.Text(p.portal, "GameFontNormalLarge", 14, -14, 176):SetText(L["Portal"])
	p.portal.price = K.Text(p.portal, "GameFontHighlightLarge", nil, nil, 100, "RIGHT")
	p.portal.price:SetPoint("RIGHT", -14, 0)
	p.portal:SetScript("OnClick", function()
		W.Sound("click")
		UI.OpenPortals(p.place)
	end)
	p.time = K.Text(p, "GameFontHighlight", nil, nil, 280, "CENTER")
	p.time:SetPoint("TOP", p.none, "BOTTOM", 0, -10)
	p.go = K.Big(p, 300, 40, function()
		p.price.gold:ClearFocus()
		p.price.silver:ClearFocus()
		-- (this very press changed the price: it is shown first; and a double click is one click)
		if not p.on and GetTime() - fixed < 0.5 or GetTime() - went < 1 then return UI.Refresh(true) end
		went = GetTime()
		W.Sound("click")
		local asked = not p.on and W.Bounty.Pin(p.place, price())
		if p.on then W.Bounty.Cancel() end
		UI.Refresh(true)
		if asked then UI.Shrink() end
	end)
	p.go:SetPoint("BOTTOM", 0, 8)
	p:Hide()
	function p:Set(place, peopled, looking) -- (looking: Warlocks are still coming in)
		local b = UI.Wanting()
		local on = b ~= nil and place ~= nil and W.SamePlace(b.place, place)
		if peopled and not on then place = nil end -- (a dearer Warlock came: the request can still be taken back)
		self:SetShown(place ~= nil)
		if not place then return end
		local can = W.Bounty.Place(place) ~= nil and not W.InGroup()
		self.place, self.on = place, on
		local least
		for _, o in ipairs(not peopled and W.Ports.List() or {}) do
			if W.SamePlace(o.place, place) and o.price < (least or math.huge) then least = o.price end
		end
		self.portal:SetShown(least ~= nil)
		if least then self.portal.price:SetText(K.Money(least)) end
		self.none:SetText(peopled and "" or on and L["Looking for a Warlock"] or looking and L["Looking for Warlocks"] or L["No Warlocks"])
		self.spin:SetShown((on or looking) and not peopled)
		self.time:SetText(on and not peopled and UI.WantClock() .. "    " .. K.Money(b.copper) or "")
		self.form:SetShown(can and not on)
		self.go:SetShown(on or can)
		if not on then self.price:Load() end
		local rich = (W.Num(K.call(GetMoney)) or 0) >= price()
		self.go:Set(on and L["Cancel request"] or rich and L["Request summon"] or L["Not enough gold"], on or rich)
	end
	return p
end

local place -- of the request that is open: the engine only says why it ended
local told = {} -- [Warlock's key] = when a card came for them
local OFFER_AGAIN = 600
-- the rider looks at that place now: whoever is there is on the page
local function looking() return UI.InView() and UI.state.tab == "Ride" and W.UIMod("UI.Ride").At() == place end
local function found()
	if not place or UI.Journey() then return end
	for _, o in ipairs(UI.Offers(nil, { summon = true })) do
		if W.SamePlace(o.place, place) and (o.state == "open" or o.state == "busy") and not o.past and not (told[o.key] and W.Now() - told[o.key] < OFFER_AGAIN) then
			told[o.key] = W.Now()
			W.Sound("found")
			if looking() then return UI.Refresh() end
			local macro, done = UI.Booking(o)
			return UI.Card({ id = "found" .. o.key, class = "WARLOCK", title = W.Lf("Summon to %s", W.PlaceLabel(o.place)), sub = W.ShowName(o.name, "driver", "as"), subClass = "WARLOCK",
				right = K.Money(o.price), untilAt = W.Now() + 120, alive = function() return W.drivers[o.key] ~= nil and UI.Journey() == nil and not looking() end,
				buttons = { { L["Book"], done, macro }, { L["Not now"] } } })
		end
	end
end
W.OnLogin(function() W.Every(2, function() if UI.Wanting() then found() end end) end)

W.Listen("BOUNTY", function(what, b, why)
	if what ~= "mine" then return end
	if b then
		place, told = b.place, {}
		return UI.Refresh()
	end
	if why == "served" then found() end
	if why == "expired" and place then
		local name = place
		UI.Card({ id = "nobody", title = W.PlaceLabel(name), sub = L["No Warlock came"], alive = function() return UI.Journey() == nil and UI.Wanting() == nil end, buttons = {
			{ L["Request again"], function()
				if W.Bounty.Pin(name, price()) then return end
				UI.Open("Ride") -- (somebody goes there after all)
				W.UIMod("UI.Ride").OpenPlace(name)
			end }, { L["Close"] } } })
	end
	place = nil
	UI.Refresh()
end)
W.OnLogin(function()
	local b = UI.Wanting()
	place = b and b.place
end)

---------------------------------------------------------------------------
-- The Warlock: somebody wants a summon to where I am
---------------------------------------------------------------------------

local asked = {} -- [place] = when
Mod.asked = asked

local function here(name) return W.SamePlace((W.DestHere()), name) end
local function near(name)
	local p, map = W.ExactPlace(name), W.MyPosition()
	return here(name) or p ~= nil and map ~= nil and p.mapID == map
end

-- Takes a request on: place and price are set. Started at once when I stand there with clickers, or hire them; else Earn opens.
local function take(d)
	local DR, J = W.Drive, W.Jobs
	DR.SetPrice(d.low)
	local ready
	if DR.Roam() then ready = d.low >= 2 * J.Pay() else ready = UI.CrewReady() end
	if not (ready and here(d.place) and W.Driver.SetOnline(true)) then UI.Open("Drive") end
end
UI.TakeWant = take

local function demand(name)
	for _, d in ipairs(W.Bounty.Demand()) do if d.place == name then return d end end
end

local function look()
	local DR = W.Drive
	if not DR.IsWarlock() or DR.IsOpen() or DR.Role() == "helper" or not UI.MayOpen() or UI.Journey() then return end
	for _, d in ipairs(W.Bounty.Demand()) do
		if near(d.place) and not (asked[d.place] and W.Now() - asked[d.place] < ASK_AGAIN) then
			asked[d.place] = W.Now()
			W.Sound("ping")
			UI.Card({ id = "want" .. d.place, icon = UI.OfferIcon("summon"), title = W.PlaceLabel(d.place), sub = W.Plural(d.riders, "%d wants a summon", "%d want a summon"),
				right = K.Money(d.low), untilAt = W.Now() + 60, alive = function() return not DR.IsOpen() and demand(d.place) ~= nil end,
				buttons = { { L["Start"], function() take(d) end }, { L["Not now"] } } })
		end
	end
end
Mod.look = look
W.Listen("BOUNTY", function(what)
	if what ~= "demand" then return end
	look()
	UI.Refresh()
end)
W.OnLogin(function() W.Every(5, look) end) -- (I may have come to a zone somebody waits for)

function UI.WantPins()
	local out = {}
	for _, d in ipairs(W.Bounty.Demand()) do
		local at = UI.Map.PlaceXY(d.place)
		if at then out[#out + 1] = { x = at[1], y = at[2], name = d.place, label = W.PlaceLabel(d.place) .. "  " .. K.Money(d.low), n = d.riders, dot = true, gold = true, named = true, lit = W.SamePlace(W.Drive.Dest(), d.place) or nil, want = d } end
	end
	return out
end
