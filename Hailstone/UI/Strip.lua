-- Module: UI.Strip
-- Purpose: The small bar while something is under way and the window is shut, and the cards that ask something. Who only
--   waits for work sees nothing: the bar comes when there is something to do.
-- API: UI.Strip() (draws, or hides, it), UI.Shrink() (the window makes way for the bar), UI.NowOn(title, on) (signed up: it makes way), UI.StripSlot() (where the driver's big button lies), HailstoneStrip (the bar)

local _, W = ...
W.Module("UI.Strip", { "UI.Kit", "UI.Secure", "UI.Map", "UI.Progress", "UI.Drive" })
local K = W.Mod("UI.Kit")
local MapMod = W.Mod("UI.Map")
local UI, C, L = W.UI, W.UI.C, W.L
local bar, dockOn

-- What the bar's right-hand button says has just changed under the mouse, or the bar has just moved: this click meant something else.
local function fresh() return GetTime() - (bar.since or 0) < 0.4 end

local function home()
	local at = W.db.stripAt
	bar:ClearAllPoints()
	if type(at) == "table" and at[1] then bar:SetPoint(at[1], UIParent, at[1], at[2], at[3]) else bar:SetPoint("TOP", 0, -64) end -- (62 high: it ends above the game's own boxes, which start at 135)
end

-- The game's own boxes (a summon, an invite) open near the top, over everything: while one would cover a bar that was dragged there, the bar lies under them.
local function edges(f)
	local l, b, w, h = f:GetRect()
	l, b, w, h = W.Num(l), W.Num(b), W.Num(w), W.Num(h)
	local s = W.Num(f:GetEffectiveScale())
	if l and b and w and h and s then return l * s, b * s, (l + w) * s, (b + h) * s end
end
local function dodge()
	if bar.drag or dockOn and W.InCombat() then return end -- (the Summon button on it may not move in combat)
	local was = bar.under
	if was then home() end
	local l, b, r, t = edges(bar)
	local low, lowest, hit = nil, nil, false
	for i = 1, 4 do
		local f = rawget(_G, "StaticPopup" .. i)
		if type(f) == "table" and f.IsVisible and W.Plain(f:IsVisible()) then
			local fl, fb, fr, ft = edges(f)
			if l and fl and fl < r and l < fr then
				if fb < t and b < ft then hit = true end
				if not lowest or fb < lowest then low, lowest = f, fb end
			end
		end
	end
	bar.under = hit and low or nil
	if bar.under then
		bar:ClearAllPoints()
		bar:SetPoint("TOP", low, "BOTTOM", 0, -8)
	end
	if bar.under == was then return end
	bar.since = GetTime()
	if dockOn then W.Mod("UI.Drive").dock() end
end

local function build()
	bar = CreateFrame("Button", "HailstoneStrip", UIParent)
	bar:SetSize(404, 62)
	K.Panel(bar)
	K.RowGlow(bar)
	bar:SetFrameStrata("MEDIUM")
	bar:SetClampedToScreen(true)
	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	home()
	bar:SetScript("OnDragStart", function(self)
		self.drag, self.under = true, nil
		self:StartMoving()
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self.drag = nil
		local p, _, _, x, y = self:GetPoint()
		W.db.stripAt = { p, x, y }
		if dockOn then
			W.Mod("UI.Drive").dock()
		end
	end)
	bar:SetScript("OnClick", function() UI.Open(bar.tab) end)
	bar.icon = K.Round(bar, 36)
	bar.icon:SetPoint("LEFT", 14, 0)
	bar.title = K.Text(bar, "GameFontNormal", nil, nil, 104)
	bar.sub = K.Text(bar, "GameFontHighlightSmall", nil, nil, 104, "LEFT", C.quiet)
	bar.pins = {}
	for i = 1, 5 do
		local p = bar:CreateTexture(nil, "OVERLAY")
		p:SetSize(9, 9)
		K.Atlas(p, "WhiteCircle-RaidBlips", "Interface\\CharacterFrame\\TempPortraitAlphaMask")
		local l = i > 1 and MapMod.Line(bar) or nil
		bar.pins[i] = { p, l }
	end
	bar.stone = CreateFrame("Frame", nil, bar)
	bar.stone:SetSize(26, 26)
	UI.StoneFace(bar.stone)
	bar.act = K.Button(bar, "", 110, 34, function()
		if fresh() then return end
		if bar.run then bar.run() end
		UI.Strip()
	end)
	bar.act:SetPoint("RIGHT", -14, 0)
	bar.cancel = K.Button(bar, "", 110, 34)
	bar.cancel:SetPoint("RIGHT", -14, 0)
	UI.Secure.Arm(bar.cancel, function()
		local s = bar.stop
		if fresh() or not s or UI.SummonBox() then return false end
		return s.cancelMacro and s.cancelMacro() or nil
	end, function()
		if bar.stop then bar.stop.cancel() end
		UI.Strip()
	end)
	bar.port = UI.MageButton(bar, 158, 34)
	bar.port.label:SetFontObject("GameFontNormal")
	bar.port:SetPoint("RIGHT", -14, 0)
	bar.call = UI.CallButton(bar, 158, 34)
	bar.call:SetPoint("RIGHT", -14, 0)
	bar.call:Hide()
	bar.slot = CreateFrame("Frame", nil, bar)
	bar.slot:SetSize(158, 34)
	bar.slot:SetPoint("RIGHT", -14, 0)
	local wait, look = 0, 0
	bar:SetScript("OnUpdate", function(_, dt)
		wait, look = wait + dt, look + dt
		if look > 0.1 then
			look = 0
			dodge()
		end
		if wait > 1 then
			wait = 0
			UI.Strip()
		end
	end)
	bar:Hide()
end

local function dock(on)
	if dockOn == on then return end
	dockOn = on
	W.Mod("UI.Drive").dock()
end
function UI.StripSlot() return dockOn and bar and bar:IsShown() and bar.slot or nil end

-- The one button on the right: what there is to do, or else the way out.
local function right(act, stop)
	if UI.SummonBox() then stop = nil end -- (a press while a summon is up is never meant as a no)
	bar.act:SetShown(act ~= nil)
	bar.cancel:SetShown(act == nil and stop ~= nil)
	bar.run, bar.stop = act and act.run, act == nil and stop or nil
	local text = act and act.text or bar.stop and (stop.cancelText or L["Cancel"]) or ""
	if act then
		bar.act:SetText(text)
		bar.act:SetEnabled(act.on)
	elseif stop then
		bar.cancel:SetText(text)
	end
	if bar.said ~= text then bar.said, bar.since = text, GetTime() end
end

local function textAt(x)
	bar.title:ClearAllPoints()
	bar.title:SetPoint("TOPLEFT", x, -15)
	bar.sub:ClearAllPoints()
	bar.sub:SetPoint("TOPLEFT", x, -33)
	local w = x == 136 and 138 or x == 60 and 166 or 250
	bar.title:SetWidth(w)
	bar.sub:SetWidth(w)
end

local function ride(j, tab)
	bar.tab = tab
	textAt(j.over and 20 or 136)
	bar.icon:Hide()
	bar.port:Hide()
	bar.call:Hide()
	local n = #j.steps
	for i, p in ipairs(bar.pins) do
		local on = i <= n and not j.over
		local x = 20 + (i - 1) * 96 / (n - 1)
		p[1]:SetShown(on and i ~= j.at)
		p[1]:SetPoint("CENTER", bar, "LEFT", x, 0)
		local dot = i < j.at and C.live or C.dark
		p[1]:SetVertexColor(dot[1], dot[2], dot[3])
		if p[2] then
			p[2]:SetShown(on)
			p[2]:SetStartPoint("LEFT", bar, x - 96 / (n - 1), 0)
			p[2]:SetEndPoint("LEFT", bar, x, 0)
			MapMod.PaintLine(p[2], i <= j.at and C.live or C.dark, 2)
		end
		if on and i == j.at then bar.stone:SetPoint("CENTER", bar, "LEFT", x, 0) end
	end
	bar.stone:SetShown(not j.over)
	bar.title:SetText(W.PlaceLabel(j.place))
	bar.sub:SetText(j.brief or j.over or j.detail or j.payee or j.at < #j.steps and j.steps[j.at] or W.ShowName(j.who or "", "driver", "as"))
	local tint = not j.over and j.colour or C.quiet
	bar.sub:SetTextColor(tint[1], tint[2], tint[3])
	right(j.over and { text = j.others and L["Back"] or L["Close"], on = true, run = function()
		j.back()
		if j.others then j.others() end
	end } or j.act, j.cancel and j)
end

-- the clicker to pay next: one who is still in the group
local function due()
	for _, o in ipairs(W.Jobs.Owed()) do if W.InGroupWith(o.key) then return o end end
end
local function pay(o)
	bar.again = true
	bar.sub:SetText(W.Lf("Pay %s %s", W.ShowName(o.name, "player"), K.Money(o.owed)))
	bar.act:SetText(L["Pay"])
	bar.act:SetEnabled(true)
	bar.run = function() UI.PayClicker(o) end
	bar.act:Show()
end

local function drive(kind)
	bar.tab = (kind == "call" or kind == "calling" or kind == "want") and "Ride" or "Drive"
	bar.again = nil
	bar.sub:SetTextColor(C.quiet[1], C.quiet[2], C.quiet[3])
	bar.call:Hide()
	textAt(60)
	for _, p in ipairs(bar.pins) do
		p[1]:Hide()
		if p[2] then p[2]:Hide() end
	end
	bar.stone:Hide()
	bar.act:Hide()
	bar.cancel:Hide()
	bar.icon:Show()
	bar.port:SetShown(kind == "mage")
	local DR = W.Drive
	if kind == "call" then
		local c, inIt, line = UI.CallWork()
		bar.icon.tex:SetTexture(UI.OfferIcon("summon"))
		bar.title:SetText(W.PlaceLabel(c.place))
		bar.sub:SetText(inIt and line or L["Waiting for an invite"])
		bar.call:Load(inIt)
	elseif kind == "calling" then
		bar.icon.tex:SetTexture(UI.OfferIcon("summon"))
		bar.title:SetText(W.PlaceLabel(W.Call.State().place))
		bar.sub:SetText(UI.CallLine())
		right(nil, { cancel = UI.CancelCall })
	elseif kind == "want" then
		bar.icon.tex:SetTexture(UI.OfferIcon("summon"))
		bar.title:SetText(W.PlaceLabel(UI.Wanting().place))
		bar.sub:SetText(L["Looking for a Warlock"] .. "  " .. UI.WantClock())
		right(nil, { cancel = function() W.Bounty.Cancel() end })
	elseif kind == "job" then
		local my = W.Jobs.My()
		local text, tint = UI.ClickerNow()
		bar.icon.tex:SetTexture(UI.OfferIcon("summon"))
		bar.title:SetText(W.PlaceLabel(my.place))
		local gold = my.joined and ((my.owed or 0) > 0 and L["Owed"] .. "  " .. K.Money(my.owed) or (my.clicks or 0) == 0 and W.Lf("%s per click", K.Money(my.pay)) or L["Paid"])
		bar.sub:SetText(text and (my.owed or 0) > 0 and W.Jobs.Now() ~= "portal" and text .. "  " .. K.Money(my.owed) or text or gold or L["Waiting for an invite"])
		if tint then bar.sub:SetTextColor(tint[1], tint[2], tint[3]) end
	elseif kind == "pay" then
		bar.icon.tex:SetTexture(UI.OfferIcon("summon"))
		bar.title:SetText(L["Clicker"])
		pay(due())
	elseif kind == "mage" then
		-- the next thing to do: a button, or one line where it would be
		local list = UI.Queue()
		bar.port:Load(list)
		local step, why, reason = bar.port.step, UI.MagePause()
		local food = step.food or #list == 0 and (reason == "rune" or reason == "group") and W.Eats.Delivering() or not W.Ports.Cities()[1]
		bar.icon.tex:SetTexture(UI.MageIcon(food))
		bar.title:SetText(food and L["Food and water"] or L["Portals"])
		bar.port:SetShown(step.on == true)
		if step.on then
			bar.sub:SetText(step.warn and "|cffff2020" .. step.warn .. "|r" or W.Lf("%d waiting", #list))
		else
			bar.title:SetWidth(328)
			bar.sub:SetWidth(328)
			bar.sub:SetText(#list == 0 and why or step.warn and "|cffff2020" .. step.warn .. "|r" or step.line or step.text)
			if step.trade then bar.sub:SetTextColor(1, 1, 1) end
		end
	else
		local helper = DR.Role() == "helper"
		bar.icon.tex:SetTexture(UI.OfferIcon("summon"))
		bar.title:SetText(helper and L["Clicker"] or W.PlaceLabel(DR.Dest()))
		local calling = W.Jobs.Calling()
		local text, tint = nil, nil
		if helper then text, tint = UI.ClickerNow() end
		if text then
			bar.sub:SetTextColor(tint[1], tint[2], tint[3])
			return bar.sub:SetText(text)
		end
		local idle = DR.Roam() and not helper and not calling and not DR.IsPaused() and DR.CrewShort() and DR.UnfinishedCount() == 0
		local near = idle and W.Jobs.Near(true) or 0
		if idle and (near == 0 or W.Jobs.CanCall() ~= true) then return bar.sub:SetText(L["No clickers yet"]) end
		bar.sub:SetText(DR.IsPaused() and L["Paused"] or not calling and UI.DrivePause() or calling and W.Lf("%d of %d clickers", #(calling.yes or {}), calling.need) or helper and DR.UnfinishedCount() == 0 and W.ShowName(DR.char().captain, "driver", "as") or (DR.UnfinishedCount() == 0 and L["Nobody waiting"] or W.Lf("%d waiting", DR.UnfinishedCount())))
		local o = not helper and not calling and DR.UnfinishedCount() == 0 and due()
		if o then
			pay(o)
		elseif DR.RoamWaiting and DR.RoamWaiting() and not calling and W.Jobs.CanCall() == true then -- nobody came: ask again
			bar.again = true
			bar.sub:SetText(L["No clickers found"])
			bar.act:SetText(L["Hire"] .. "  " .. K.Money(W.Jobs.Pay()))
			bar.act:SetEnabled(true)
			bar.run = function() W.Jobs.Call() end
			bar.act:Show()
		elseif not helper and not calling and not DR.IsPaused() and (near > 0 or DR.UnfinishedCount() > 0 or not DR.Roam()) and W.Jobs.CanCall() == true then -- a clicker left, or some signed up here
			bar.again = true
			bar.sub:SetText(near > 0 and W.Plural(near, "%d clicker here", "%d clickers here") or W.Lf("%d of %d clickers", math.max(0, DR.CrewHere() - 1), DR.CREW_NEED - 1))
			bar.act:SetText(L["Hire"] .. "  " .. K.Money(W.Jobs.Pay()))
			bar.act:SetEnabled(true)
			bar.run = function() W.Jobs.Call() end
			bar.act:Show()
		end
	end
end

-- Is there something for me to do, or to know? Waiting for a rider, an order or the next portal is no reason for a bar.
local function busy(kind)
	local DR = W.Drive
	if kind == "job" then return not W.Jobs.My().joined or UI.ClickerNow() ~= nil end
	if kind == "mage" then return #UI.Queue() > 0 or select(2, UI.MagePause()) == "rune" end
	if kind ~= "lock" then return true end
	if DR.Role() == "helper" then return UI.ClickerNow() ~= nil end
	if DR.UnfinishedCount() > 0 or W.Jobs.Calling() or due() then return true end
	for _, c in ipairs(DR.Sorted()) do if c.state == "lead" then return true end end -- (asked by whisper, not on the list yet)
	local why = not DR.IsPaused() and not DR.Roam() and DR.AutoPauseReason()
	return why == "crew" or why == "shards"
end

local watch = CreateFrame("Frame") -- (looks once a second while I am on and the bar is away)
watch:Hide()
local waited = 0
watch:SetScript("OnUpdate", function(_, dt)
	waited = waited + dt
	if waited < 1 then return end
	waited = 0
	UI.Strip()
end)

function UI.Strip()
	if not W.loggedIn then return end
	local on = not UI.IsShown() and W.db.strip ~= false and W.db.rideStrip ~= false
	local j = on and UI.Journey()
	local tab = j and j.kind == "portal" and "Food" or "Ride"
	local kind = on and not j and UI.DriveView()
	local my = on and W.Jobs.My()
	if my and not my.ended then kind = not j and "job" end
	if on and not j and UI.CallWork() then kind = "call" end
	if on and not j and not kind then j, tab = UI.FoodJourney(), "Food" end
	if on and not j and not kind and due() then kind = "pay" end
	if on and not j and not kind then kind = W.Call.State() and "calling" or UI.Wanting() and "want" or nil end
	local idle = kind and not busy(kind)
	watch:SetShown(idle == true)
	if idle then kind = nil end
	if not (j or kind) then
		if bar then bar:Hide() end
		return dock(false)
	end
	if not bar then build() end
	bar:Show()
	dodge()
	if j then ride(j, tab) else drive(kind) end
	dock(kind == "lock" and not bar.again and W.Drive.Role() ~= "helper")
end

-- Something has been asked for: from here on the bar says it all. A press on the bar opens the window again.
function UI.Shrink()
	if not UI.IsShown() or W.db.strip == false or W.db.rideStrip == false then return end
	UI.Hide()
	UI.Strip()
end

-- Signed up, or online: the window makes way, a word says so for a moment, and nothing more shows until there is work.
-- With pop-ups or the bar turned off the window stays: the work would come unseen.
function UI.NowOn(title, on)
	if not UI.IsShown() or W.db.strip == false or W.db.rideStrip == false or W.db.onlyWhenOpened then return end
	UI.Hide()
	UI.Strip()
	UI.Card({ id = "on", note = true, title = title, sub = L["Hailstone pops up when you're needed"], untilAt = W.Now() + 6, buttons = {}, alive = on })
end

---------------------------------------------------------------------------
-- What waits for a yes: riders, orders and clickers' work. Each is asked once.
---------------------------------------------------------------------------

local asked = {} -- [who] = when a card came, or false: seen in the window
local function ask()
	local me, now = UI.DriveView() and UI.Queue() or {}, {}
	for _, e in ipairs(me) do if e.yes then now[e.key .. (e.order and e.order.id or "")] = true end end
	for id in pairs(asked) do if not now[id] then asked[id] = nil end end
	local inWindow = UI.IsShown() and UI.state.tab == "Drive"
	if inWindow and UI.Looking() then
		for id in pairs(now) do if asked[id] == nil then asked[id] = false end end
		return
	end
	for _, e in ipairs(me) do
		local id = e.yes and e.key .. (e.order and e.order.id or "")
		if id and not asked[id] and not (inWindow and asked[id] == false) then
			asked[id] = W.Now()
			W.Sound("ping")
			UI.Card({ id = id, class = e.class, icon = e.order and K.ItemIcon(8079, "Interface\\Icons\\INV_Drink_18") or nil, title = W.ShowName(e.name, "rider", "as"), titleClass = e.class or "PRIEST",
				sub = e.where and e.where ~= "" and e.where or L["Wants a summon"], right = e.price and K.Money(e.price) or nil, buttons = { { L["Accept"], e.yes }, { L["Decline"], e.no } },
				alive = function()
					for _, x in ipairs(UI.Queue()) do if x.key == e.key and x.yes then return true end end
					return false
				end })
		end
	end
end

local offered
local function job()
	local o = W.Jobs.Offer()
	local id = o and o.key .. ":" .. math.floor(o.untilAt or 0)
	if not id or id == offered then return end
	offered = id
	W.Sound("ping")
	UI.Card({ id = "job", class = "WARLOCK", title = W.Lf("Click at %s", W.PlaceLabel(o.place)), sub = W.ShowName(o.name, "driver", "as"), subClass = "WARLOCK", right = K.Money(o.pay), untilAt = o.untilAt,
		buttons = { { L["Accept"], function() W.Jobs.Take() UI.Refresh() end }, { L["Decline"], function() W.Jobs.Pass() end } },
		alive = function() return W.Jobs.Offer() ~= nil end })
end

-- After a paid trip: a thumb up or down, asked once.
local voted
local ART = "|TInterface\\AddOns\\Hailstone\\Art\\Thumb%s:24:24|t"
local function vote()
	local t = W.Votes.Can() and W.Votes.Trip()
	if not t or voted == t then return end
	voted = t
	local class = t.kind == "summon" and "WARLOCK" or "MAGE"
	UI.Card({ id = "vote", class = class, title = W.ShowName(t.name, "driver", "as"), titleClass = class, sub = t.lost and W.Lf(t.kind == "food" and "You paid %s, got nothing" or "You paid %s, no portal", K.Money(t.lost)) or t.kind == "food" and L["How was it?"] or L["How was the trip?"],
		buttons = { { ART:format("Up"), function() W.Votes.Give(true) end }, { ART:format("Down"), function() W.Votes.Give(false) end } },
		untilAt = W.Now() + 60, alive = function() return W.Votes.Can() == true and W.Votes.Trip() == t end })
end
W.Listen("VOTES", function()
	vote()
	UI.Refresh()
end)

-- A clicker asks for their gold.
local function owed(key)
	for _, o in ipairs(W.Jobs.Owed()) do
		if o.key == key then
			W.Sound("ping")
			UI.Card({ id = "owed" .. key, class = K.ClassOf(key), title = W.ShowName(o.name, "player", "as"), titleClass = K.ClassOf(key), sub = W.Lf("You owe %s", K.Money(o.owed)),
				buttons = { { L["Pay"], function() UI.PayClicker(o) end }, { L["Not now"] } },
				alive = function() return W.Jobs.Owes(key) > 0 end })
		end
	end
end

W.Listen("JOBS", function(what, who, copper, name)
	job()
	if what == "ask" then return owed(who) end
	name = name and W.ShowName(name, "player", "as")
	if what == "job" and W.Jobs.Auto() then
		W.Sound("ping")
	elseif what == "paid" and copper then
		W.Sound("coin")
		UI.Toast(W.Lf("%s paid %s", name, W.Money(copper)))
	elseif what == "group" then
		W.Sound("alert")
		UI.Toast(L["No longer signed up"], "warn")
	elseif what == "far" then
		W.Sound("alert")
		UI.Toast(W.Lf("%s is too far away", name), "warn")
	end
	if what == "late" then
		W.Sound("ping")
		UI.Toast(L["No clickers found"], "warn")
	end
	UI.Refresh()
end)
W.OnLogin(function() W.Every(1, function() ask() vote() end) end)
