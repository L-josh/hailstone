-- Module: UI.Ride
-- Purpose: Travel. Where to: the places somebody summons to, on the map and in a list; a place opens the people who do it, and
--   pressing a price books one.
-- API: UI.Offers(text, kinds) -> everyone on offer, in order, UI.Places(offers) -> one entry per place, UI.FindOffer(key)
--   For the Mages' screen: UI.ArmPrice(button), UI.FillPrice(button, offer), UI.PersonRow, UI.FillPerson
-- The order, all of it: those who can take you now before those who cannot, then the lowest price, then a shuffle made anew
--   each time the window opens. No name, badge, version, rating or past ride is looked at. tests/ui_offers.lua holds it to that.

local _, W = ...
local Mod = W.Module("UI.Ride", { "UI.Kit", "UI.Map", "UI.Secure", "UI.Progress", "UI.Call", "UI.Want" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local search, list, people, progress, want, block, spin, caller, head, again
local group, member, ask, leave
local at -- the place that is open, or nil
local seek -- "Looking for Warlocks" under a list that still fills

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local tie = {}
local function shuffle() tie = {} end
local function rank(key)
	tie[key] = tie[key] or math.random()
	return tie[key]
end

local function ready(o) return o.state == "open" or o.state == "busy" end
local function before(a, b)
	if ready(a) ~= ready(b) then return ready(a) end
	if (a.wait == true) ~= (b.wait == true) then return not a.wait end -- (no clickers yet: not now)
	local pa, pb = a.price or math.huge, b.price or math.huge
	if pa ~= pb then return pa < pb end
	if a.tie ~= b.tie then return a.tie < b.tie end
	return tostring(a.place) < tostring(b.place)
end
Mod.before = before

-- What was typed: every place it could mean, or part of a player's name.
local function matcher(text)
	text = W.Clean(W.Plain(text) or "", 60)
	if text == "" then return function() return true end end
	local low, places = W.FoldName(text), {}
	for _, p in ipairs(W.SearchPlaces(text, 40)) do places[p.name] = true end
	return function(o)
		local p = W.ExactPlace(o.place)
		return places[p and p.name or o.place] or tostring(o.place):lower():find(low, 1, true) ~= nil
			or W.FoldName(tostring(o.name)):find(low, 1, true) ~= nil
	end
end

function UI.Offers(text, kinds)
	local out, me, fits = {}, W.myKey, matcher(text)
	local function add(o)
		o.tie = rank(o.key)
		if fits(o) and (not kinds or kinds[o.kind]) then out[#out + 1] = o end
	end
	local function warlock(d)
		if d.key ~= me and not (W.Silent and W.Silent(d.key)) and W.Str(d.dest) and d.dest ~= "" and not W.AlreadyAt(d.dest, d) then
			add({ kind = "summon", id = d.key .. ">" .. d.dest, key = d.key, name = d.name, place = d.dest, price = d.price, state = d.state, trips = W.Int(d.trips), wait = d.wait == true })
		end
	end
	for _, d in ipairs(W.DriversSorted()) do warlock(d) end
	for _, o in ipairs(W.Ports.List()) do
		o.id = o.key .. ">" .. o.place
		if not W.SamePlace((W.DestHere()), o.place) then add(o) end
	end
	if W.Heard and W.Heard.On() then
		for _, h in ipairs(W.Heard.List()) do
			if h.place and h.key ~= me and not W.AlreadyAt(h.place) and not (W.Silent and W.Silent(h.key, h.at)) then
				add({ kind = "chat", id = h.key .. ">" .. h.place, key = h.key, name = h.name, place = h.place, price = h.price, state = "open", asked = W.Heard.WasWhispered(h.key) })
			end
		end
	end
	table.sort(out, before)
	return out
end

-- One entry for each place, in the order of its first offer: { id, place, n, price, state }
function UI.Places(offers)
	local by, out = {}, {}
	for _, o in ipairs(offers) do
		local exact = W.ExactPlace(o.place)
		local name = exact and exact.name or o.place
		local p = by[name]
		if not p then
			p = { id = name, place = name, n = 0, price = o.price, state = o.state }
			by[name], out[#out + 1] = p, p
		end
		if ready(o) then p.n = p.n + 1 end
	end
	return out
end

-- Every other place, by name (or as typed), without a Warlock now: { id, place, n = 0, idle = true }; typed, also a whole zone, its towns and the one I am at (here)
local everywhere
local function others(text, places)
	local out, have, here = {}, {}, (W.DestHere())
	for _, p in ipairs(places) do have[p.place] = true end
	if not everywhere then
		everywhere = {}
		for _, p in ipairs(W.PLACES) do everywhere[#everywhere + 1] = p end
		table.sort(everywhere, function(a, b) return tostring(W.PlaceLabel(a.name)) < tostring(W.PlaceLabel(b.name)) end)
	end
	local mine, map = UI.Wanting(), text ~= "" and W.MyPosition() or nil
	for _, p in ipairs(text ~= "" and W.SearchPlaces(text, 40) or everywhere) do
		local at = W.SamePlace(here, p.name) or p.kind == "zone" and p.mapID ~= nil and p.mapID == map
		if have[p.name] then -- (its Warlocks are in the list)
		elseif at then
			if text ~= "" then out[#out + 1] = { id = p.name, place = p.name, n = 0, idle = true, here = true } end
			have[p.name] = true
		elseif text ~= "" and p.kind == "zone" or W.Bounty.Place(p.name) == p.name then
			have[p.name] = true
			local wanted = mine ~= nil and mine.place == p.name
			table.insert(out, wanted and 1 or #out + 1, { id = p.name, place = p.name, n = 0, idle = true, wanted = wanted })
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Booking
---------------------------------------------------------------------------

local SAY = { gone = "Went offline", paused = "Paused", group = "Leave your group first", price = "Price changed", active = "You already have a trip",
	here = "You're already there", soon = "Wait a moment", nonet = "Not connected", self = "That's you" }

-- [offer] = the last price shown here, and when it went up: a click right after that was meant for the old one
local shown = {}
local ROSE = 1.5
local function notePrice(o)
	local e = shown[o.id]
	if not e then e = {} shown[o.id] = e end
	if e.price and o.price and o.price > e.price then e.rose = GetTime() end
	e.price = o.price or e.price
end

-- The offer as it stands now, or nil and why this click must not go ahead.
local function standing(b)
	local o = b.offer
	if not o then return nil end
	if GetTime() - (b.since or 0) < 0.4 then return nil end -- the row changed under the mouse
	local e = shown[o.id]
	if e and e.rose and GetTime() - e.rose < ROSE then return nil, "price" end
	if W.BookPause(o.key) > 0 then return nil, "soon" end
	if o.kind == "summon" then
		local d = W.drivers[o.key]
		if not d then return nil, "gone" end
		if d.dest ~= o.place or (tonumber(d.price) or 0) > o.price then return nil, "price" end
	elseif o.kind == "portal" then
		local now
		for _, p in ipairs(W.Ports.List()) do if p.key == o.key and p.place == o.place then now = p end end
		if not now then return nil, "gone" end
		if now.price > o.price then return nil, "price" end
	end
	if W.InGroup() and not W.InGroupWith(o.key) then return nil, "group" end
	return o
end

local function refuse(why)
	if why then UI.Toast(L[SAY[why] or "Not sent"], "warn") end
	UI.Refresh(true)
	return false
end

local function macroFor(b)
	local o, why = standing(b)
	if not o then return refuse(why) end
	if o.kind == "summon" then return W.RequestMacro(o.key) end
	if o.kind == "portal" then return W.Ports.RequestMacro(o.key, o.place) end
	local line, to = W.Heard.Whisper(o.key)
	return line and to and W.WhisperMacro(to, line) or false
end

local function book(b, sent)
	local o = b.offer
	if not o then return end
	W.Sound("click")
	local ride, why
	if o.kind == "summon" then ride, why = W.RequestRide(o.key)
	elseif o.kind == "portal" then ride, why = W.Ports.Book(o.key, o.place, o.price)
	else
		if sent then W.Heard.Whispered(o.key) end
		ride = true
	end
	if not ride then return refuse(why) end
	if o.kind == "portal" and UI.Wanting() then W.Bounty.Cancel("booked") end
	UI.Refresh(true)
	if o.kind ~= "chat" then UI.Shrink() end
end

-- The same booking from a card: what its click sends, and what follows.
function UI.Booking(o)
	local b = { offer = o, since = 0 }
	return function() return macroFor(b) end, function(sent) book(b, sent) end
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function hover(o)
	if not o then
		UI.Map.Focus(nil)
		return UI.Map.Hover()
	end
	local via = o.kind == "portal" and (UI.Map.PlaceXY(o.from) or UI.Map.ZoneXY(o.mapID)) or nil
	UI.Map.Focus(o.place)
	UI.Map.Hover(UI.Map.MeXY(), via, UI.Map.PlaceXY(o.place))
end
UI.HoverOffer = hover

local function placeRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetSize(300, 44)
	K.Plate(r)
	r.place = K.Text(r, "GameFontNormalLarge", 14, -7, 176)
	r.n = K.Text(r, "GameFontHighlightSmall", 14, -26, 176, "LEFT", C.quiet)
	r.price = K.Text(r, "GameFontHighlightLarge", nil, nil, 100, "RIGHT")
	r.price:SetPoint("RIGHT", -14, 0)
	r:SetScript("OnEnter", function(self) hover(self.item) end)
	r:SetScript("OnLeave", function() hover() end)
	r:SetScript("OnClick", function(self)
		W.Sound("click")
		Mod.OpenPlace(self.item.place)
	end)
	return r
end

local function fillPlace(r, p)
	K.Title(r.place, W.PlaceLabel(p.place))
	local quiet = p.idle and not p.wanted and not p.here
	local c = quiet and C.white or C.gold
	r.place:SetTextColor(c[1], c[2], c[3])
	r.place:SetPoint("TOPLEFT", 14, quiet and -14 or -7)
	r.n:SetText(quiet and "" or p.here and L["You're here"] or p.wanted and L["Looking for a Warlock"] or p.state == "gone" and L["Offline"] or p.n > 0 and W.Plural(p.n, "%d Warlock", "%d Warlocks") or L["Paused"])
	r.price:SetText(p.n > 0 and p.state ~= "gone" and (p.price and K.Money(p.price) or L["Whisper"]) or "")
	r:SetEnabled(p.state ~= "gone" and not p.here)
end

-- My own trips with them and how many liked them, both only shown: the order never looks at them.
local function record(o)
	if o.kind == "chat" then return L["From chat"] end
	local pct, votes = W.Votes.Of(o.key)
	local mine = UI.TripsWith(o.key)
	local out = mine > 0 and W.Plural(mine, "%d trip with you", "%d trips with you") or nil
	if pct and (votes or 0) > 0 then out = (out and out .. "   " or "") .. W.Lf("%d%% liked (%d)", pct, votes) end
	return out or L["New to you"]
end

function UI.ArmPrice(b) UI.Secure.Arm(b, macroFor, book) end

function UI.PersonRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetSize(300, 52)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	K.Plate(r)
	r.name = K.Text(r, "GameFontNormal", 14, -11, 182)
	r.sub = K.Text(r, "GameFontHighlightSmall", 14, -29, 182, "LEFT", C.quiet)
	r.quiet = K.Text(r, "GameFontDisable", nil, nil, 84, "CENTER", C.quiet)
	r.quiet:SetPoint("RIGHT", -10, 0)
	r.price = K.Button(r, "", 84, 32)
	r.price:SetPoint("RIGHT", -10, 0)
	UI.ArmPrice(r.price)
	local function enter() hover(r.item) end
	local function leave() hover() end
	r:SetScript("OnEnter", enter)
	r:SetScript("OnLeave", leave)
	r.price:HookScript("OnEnter", enter)
	r.price:HookScript("OnLeave", leave)
	r:SetScript("OnClick", function(self)
		local o = self.item
		K.Menu(self, W.ShowName(o.name, "driver", "as"), {
			{ L["Whisper"], function() K.call(ChatFrame_SendTell or ChatFrameUtil and ChatFrameUtil.SendTell, o.name) end },
			{ W.IsFav(o.key) and L["Remove favourite"] or L["Add favourite"], function() W.ToggleFav(o.key) UI.Refresh(true) end },
			{ L["Hide"], function() W.HideDriver(o.key) W.Print(W.Lf("%s is hidden. Undo with /hail show", W.ShowName(o.name, "driver", "as"))) UI.Refresh(true) end },
		})
	end)
	return r
end

function UI.FillPrice(b, o)
	local was = b.offer
	if not was or was.id ~= o.id or was.price ~= o.price then b.since = GetTime() end
	b.offer = o
	notePrice(o)
	local poor = o.price and (W.Num(K.call(GetMoney)) or 0) < o.price
	local pause = W.BookPause(o.key)
	b:SetText(pause > 0 and UI.Clock(math.ceil(pause)) or o.price and (poor and "|cffff2020" or "") .. K.Money(o.price) .. (poor and "|r" or "") or L["Whisper"])
	b:SetEnabled(pause <= 0 and not W.InCombat() and not poor and not (W.InGroup() and not W.InGroupWith(o.key)))
end

function UI.FillPerson(r, o)
	local class = o.kind == "portal" and "MAGE" or "WARLOCK"
	r.name:SetText(W.ShowName(o.name, o.kind == "chat" and "seller" or "driver", "as") .. (W.IsFav(o.key) and " |A:auctionhouse-icon-favorite:14:14|a" or ""))
	if o.kind == "chat" then r.name:SetTextColor(1, 1, 1) else K.Class(r.name, class) end
	r.sub:SetText(o.wait and L["No clickers yet"] or record(o))
	local on = ready(o) and not o.asked
	r.price:SetShown(on)
	r.quiet:SetText(on and "" or o.asked and L["Whispered"] or o.state == "gone" and L["Offline"] or L["Paused"])
	UI.FillPrice(r.price, o)
end

---------------------------------------------------------------------------
-- The screen
---------------------------------------------------------------------------

-- While the mouse is on a list nothing moves: entries change in place, new ones wait, gone ones say so.
function UI.Steady(box, fresh, sign)
	local same = box.sign == sign
	box.sign = sign
	if not same or #box.items == 0 or not (box:IsShown() and box:IsMouseOver() == true) then return fresh end
	local by, out = {}, {}
	for _, o in ipairs(fresh) do by[o.id] = o end
	for i, old in ipairs(box.items) do out[i] = by[old.id] or rawget(old, "state") == "gone" and old or setmetatable({ state = "gone" }, { __index = old }) end
	return out
end

local function pinsFor(places, named)
	local out = {}
	for _, p in ipairs(places) do
		local xy = (p.n > 0 or p.idle) and UI.Map.PlaceXY(p.place)
		if xy then out[#out + 1] = { x = xy[1], y = xy[2], name = p.place, label = W.PlaceLabel(p.place), n = p.n, dot = p.idle, gold = p.wanted, ring = p.wanted, named = named, lit = p.place == at or p.wanted or nil } end
	end
	return out
end

function Mod.At() return at end
-- Everybody listed at this place is asked whether they are still there.
local function checkPlace(pressed)
	local list = {}
	for _, o in ipairs(UI.Offers(nil, { summon = true, chat = true })) do
		if W.SamePlace(o.place, at) then
			local d = W.HeardDriver(o.key)
			list[#list + 1] = { key = o.key, addr = d and d.addr or o.name, chat = o.kind == "chat" or nil }
		end
	end
	W.CheckPlace(list, pressed)
end
function Mod.OpenPlace(name)
	at = name
	if name then checkPlace() end
	if name then
		search:ClearFocus()
		local keys = {}
		for _, o in ipairs(UI.Offers(nil, { summon = true })) do if W.SamePlace(o.place, name) then keys[#keys + 1] = o.key end end
		W.Votes.Ask(keys)
		UI.Map.Bring(UI.Map.PlaceXY(name))
	end
	hover()
	UI.Refresh(true)
end

-- The way back: a gold arrow and the name of the page, a smaller word under it if it has one. y: of its middle.
function UI.BackHead(f, y, run)
	local b = CreateFrame("Button", nil, f)
	b:SetPoint("TOPLEFT", 4, y + 20)
	b:SetSize(300, 40)
	local arrow = b:CreateTexture(nil, "ARTWORK")
	arrow:SetSize(22, 22)
	arrow:SetPoint("LEFT", 6, 0)
	K.Atlas(arrow, "common-icon-backarrow", "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
	b.text = K.Text(b, "GameFontNormalLarge", nil, nil, 250)
	b.text:SetPoint("LEFT", 38, 0)
	b.under = K.Text(b, "GameFontHighlightSmall", nil, nil, 250, "LEFT", C.quiet)
	b.under:SetPoint("LEFT", 38, -10)
	function b:Say(text, under)
		self.text:SetText(text)
		self.under:SetText(under or "")
		self.text:SetPoint("LEFT", 38, under and 6 or 0)
	end
	b:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 0.82, 0) end)
	b:SetScript("OnClick", function()
		W.Sound("click")
		run()
	end)
	return b
end

local function build(f)
	search = K.Search(f, 4, -4, 300, L["Where to?"], function() UI.Refresh() end, function()
		UI.Refresh(true) -- (typed fast: the list is still the one from before)
		if list.items[1] then Mod.OpenPlace(list.items[1].place) end
	end)
	block = K.Text(f, "GameFontRed", nil, nil, 280, "CENTER")
	block:SetPoint("TOP", 0, -16)
	head = UI.BackHead(f, -24, function() Mod.OpenPlace(nil) end)
	head:SetWidth(262)
	again = K.IconButton(f, 20, "UI-RefreshButton", "Interface\\Buttons\\UI-RefreshButton", function()
		checkPlace(true)
		UI.Refresh(true)
	end, L["Refresh"])
	again:SetPoint("TOPRIGHT", -14, -14)
	again.spin = CreateFrame("Frame", nil, f, "LoadingSpinnerTemplate")
	again.spin:SetSize(48, 48)
	again.spin:SetScale(0.5)
	again.spin:SetPoint("CENTER", again, "CENTER")
	list = K.List(f, 4, -50, 300, 432, 48, placeRow, fillPlace)
	people = K.List(f, 4, -56, 300, 406, 58, UI.PersonRow, UI.FillPerson)
	want = UI.WantPanel(f)
	spin = CreateFrame("Frame", nil, list, "LoadingSpinnerTemplate")
	spin:SetSize(48, 48)
	spin:SetPoint("CENTER", 0, 20)
	spin.text = K.Text(spin, "GameFontNormalLarge", nil, nil, 280, "CENTER")
	spin.text:SetPoint("TOP", spin, "BOTTOM", 0, -10)
	spin.text:SetText(L["Looking for Warlocks"])
	seek = CreateFrame("Frame", nil, f)
	seek:SetPoint("BOTTOM", 0, 8)
	seek:SetSize(300, 40)
	seek.text = K.Text(seek, "GameFontNormal", nil, nil, 250, "CENTER")
	seek.text:SetPoint("CENTER", 14, 0)
	seek.text:SetText(L["Looking for Warlocks"])
	seek.spin = CreateFrame("Frame", nil, seek, "LoadingSpinnerTemplate")
	seek.spin:SetSize(48, 48)
	seek.spin:SetScale(0.5)
	seek.spin:SetPoint("RIGHT", seek, "CENTER", 12 - seek.text:GetStringWidth(), 0)
	group = K.Text(f, "GameFontRed", nil, nil, 300, "CENTER")
	group:SetPoint("BOTTOM", 0, 52)
	group:SetText(L["Leave your group to book"])
	member = K.Text(f, "GameFontRed", nil, nil, 300, "CENTER")
	member:SetPoint("BOTTOM", 0, 52)
	member:SetText(L["Only the leader can call"])
	ask = K.Big(f, 300, 40, function() UI.OpenCall(true) end)
	ask:SetPoint("BOTTOM", 0, 8)
	leave = K.Big(f, 300, 40, function()
		W.Sound("click")
		W.LeaveGroup()
		UI.Refresh(true)
	end)
	leave:SetPoint("BOTTOM", 0, 8)
	leave:Set(L["Leave group"], true)
	progress = UI.Progress(f)
	caller = UI.CallPanel(f)
	Mod.list, Mod.people, Mod.search, Mod.want, Mod.again = list, people, search, want, again
end

local function refresh()
	local j = UI.Journey()
	local on = j == nil
	local can = on and not W.InCombat() and UI.CanCall()
	local calling = can and UI.CallOpen()
	caller:Set(calling)
	progress:Set(j)
	on = on and not calling
	local grouped = W.InGroup() and not W.RideActive()
	local free = on and not W.InCombat()
	if at and not UI.Wanting() and W.SamePlace((W.DestHere()), at) and #UI.Offers(at, { chat = true }) == 0 then at = nil end -- (I am there)
	-- a whole group calls a Warlock; a place that is open is booked by one alone
	local follows = free and grouped and at == nil and not can and not W.Call.Leads() and not W.Ports.Active() and not UI.DriveView()
	local alone = free and grouped and (at ~= nil or not can) and not follows
	member:SetShown(follows)
	group:SetShown(alone)
	leave:SetShown(alone and not (at and UI.Wanting() and W.SamePlace(UI.Wanting().place, at)))
	ask:SetShown(follows or free and can and not alone)
	ask:Set(L["Call a Warlock"], not follows)
	search:SetShown(free and not at)
	head:SetShown(free and at ~= nil)
	local busy = W.Checking()
	again:SetShown(free and at ~= nil and not busy)
	again.spin:SetShown(free and at ~= nil and busy)
	list:SetShown(on and not at)
	people:SetShown(on and at ~= nil)
	block:SetText(on and W.InCombat() and L["In combat"] or "")
	local looking = W.Looking and W.Looking() and on -- (Warlocks are still coming in; Net.Keep is a new file: missing until the game is started again)
	seek:Hide()
	if not on then
		want:Set(nil)
		list.bar:Hide()
		people.bar:Hide()
		list.items, people.items = {}, {}
		if calling then UI.Map.Draw({ me = UI.Map.MeXY() }) end
		return
	end
	local text = search:GetText() or ""
	local all = UI.Offers(at and "" or text, { summon = true, chat = true })
	local places = UI.Places(all)
	local me = UI.Map.MeXY()
	local more = others(at and "" or text, places)
	local scene = { me = me }
	if at then
		local here, can = {}, false
		for _, o in ipairs(all) do
			if W.SamePlace(o.place, at) then here[#here + 1], can = o, can or ready(o) end
		end
		local p = W.ExactPlace(at)
		head:Say(W.PlaceLabel(at), p and p.zone and W.PlaceLabel(p.zone) or nil)
		list.bar:Hide()
		people:Set(UI.Steady(people, here, at), "")
		local to = UI.Map.PlaceXY(at)
		if me and to then scene.lines = { { me, to, true } } end
		want:Set(free and at or nil, can, looking)
	else
		people.bar:Hide()
		want:Set(nil)
		local waiting = looking and #places == 0 and text == ""
		spin:SetShown(waiting)
		seek:SetShown(looking and not waiting and not (ask:IsShown() or leave:IsShown() or member:IsShown()))
		local rows = {}
		for _, p in ipairs(places) do rows[#rows + 1] = p end
		if not waiting then for _, p in ipairs(more) do rows[#rows + 1] = p end end
		list:Set(UI.Steady(list, rows, text), waiting and "" or L["No such place"])
	end
	for _, p in ipairs(more) do places[#places + 1] = p end
	scene.pins = pinsFor(places, text ~= "" and not at)
	UI.Map.Draw(scene)
end

UI.Screen("Ride", {
	build = build, refresh = refresh,
	show = function()
		if not UI.Journey() then shuffle() end
		at = at or UI.Wanting() and UI.Wanting().place or W.RideActive() and W.ride.dest or nil -- (the page a Cancel leads back to)
		UI.Map.onPin = function(pin, on)
			for _, r in ipairs(list.rows) do
				if r:IsShown() then if on and r.item.place == pin.name then r:LockHighlight() else r:UnlockHighlight() end end
			end
		end
		UI.Map.onPinClick = function(pin) if not UI.Journey() then Mod.OpenPlace(pin.name) end end
	end,
	hide = function()
		at = nil
		hover()
	end,
	fresh = function()
		search:SetText("")
		search:ClearFocus()
		list.top, people.top = 0, 0
		if UI.CallOpen() then UI.OpenCall(nil) end
	end,
})

function UI.FindOffer(key)
	for _, o in ipairs(UI.Offers(nil, { summon = true, chat = true })) do
		if o.key == key and search then return Mod.OpenPlace(UI.Places({ o })[1].place) end
	end
end

-- "Tell me": one chat line, once, when somebody goes there.
W.Listen("WATCH_HIT", function(d)
	if type(d) ~= "table" then return end
	if UI.Wanting() then return end -- (that ends in a card)
	W.Print(W.Lf("%s summons to %s for %s.", W.ShowName(d.name, "driver", "as"), W.PlaceLabel(d.dest), W.Money(d.price)))
	W.Sound("ping", true)
end)
