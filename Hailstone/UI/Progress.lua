-- Module: UI.Progress
-- Purpose: What is under way, as steps: a summon (W.ride), a portal (W.Ports.Trip) or a food order (Eats.MyOrder).
-- API: UI.Journey() (ride or portal), UI.FoodJourney(), UI.Progress(side) -> panel with panel:Set(journey)
-- journey: { id, icon, place, who, key, class, price, right, steps = {...}, at, detail, colour, cancel(sent), cancelMacro(), others() (after a no: the page to choose another),
--   act = { text, on, run }, paid = all of it is done and paid (act then runs by itself after a moment), over = title, brief = the title for the small bar, back(), scene }

local _, W = ...
local Mod = W.Module("UI.Progress", { "UI.Kit", "UI.Map", "UI.Secure" })
local K = W.Mod("UI.Kit")
local MapMod = W.Mod("UI.Map")
local UI, C = W.UI, W.UI.C
local call = K.call
local L = W.L

local function clock(s) s = math.max(0, math.floor(s)) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end
UI.Clock = clock

---------------------------------------------------------------------------
-- Paying: opens the trade with whoever is paid. The gold is typed by the rider; no addon may put it in.
---------------------------------------------------------------------------

local function near(unit) return K.Near(unit) end

local function trading() return type(TradeFrame) == "table" and TradeFrame:IsShown() == true end

-- in my group, or my target
local function unitOf(key)
	local _, unit = K.ClassOf(key)
	return unit or W.Key(W.UnitName("target") or "") == key and "target" or nil
end

-- what I have put in the open trade, against what I owe
local function typing(j, left)
	local given = W.Num(call(rawget(_G, "GetPlayerTradeMoney"))) or 0
	if given > left then j.detail, j.colour = W.Lf("%s too much", K.Money(given - left)), C.red
	elseif given == left then j.detail, j.colour = L["Press Trade"], C.white
	elseif given > 0 then j.detail, j.colour = W.Lf("%s too little", K.Money(left - given)), C.red
	else j.detail, j.colour = W.Lf("Put in %s", K.Money(left)), C.white end
end

-- the Pay button and its line; debt: the words for a fare that is part paid, or went to the wrong player
local function payStep(j, key, left, name, debt)
	local unit = unitOf(key)
	if trading() then
		local partner = W.UnitName("npc")
		if partner and W.Key(partner) == key or W.TradePartnerOK() then
			typing(j, left)
			j.act = { text = L["Pay"], on = false }
		else
			j.detail, j.colour = W.Lf("Wrong player. Trade %s", W.ShowName(name or key, "driver", "as")), C.red
			j.act = { text = L["Pay"], on = false }
		end
		return
	end
	if debt then j.detail, j.colour = debt, C.red end
	if not near(unit) then j.detail, j.colour = unit and L["Too far to trade"] or L["Right-click the player, then Trade"], C.quiet end
	j.payee = W.ShowName(name or key, "driver", "as")
	j.act = { text = L["Pay"] .. "  " .. K.Money(left), on = near(unit), run = function() K.Trade(unit) end }
end

UI.PayStep = payStep
W.On("PLAYER_TRADE_MONEY", function() UI.Refresh() end)
W.On("TRADE_MONEY_CHANGED", function() UI.Refresh() end)

---------------------------------------------------------------------------
-- A summon
---------------------------------------------------------------------------

local WHY = { closed = "Closed", paused = "Paused", group = "Leave your group first", full = "Group full", busy = "Busy", crew = "Busy", price = "Price changed",
	declined = "Declined", moved = "The Warlock moved", left = "No longer in the group", noes = "Declined 3 summons", stop = "Closed", noanswer = "No answer" }
local LEFT = { removed = "Removed from the group", warlock = "The Warlock left", left = "You left the group" }
local AT = { requesting = 1, accepted = 1, invited = 1, ingroup = 2, summoning = 3, portal = 3, arrived = 4, paying = 4, done = 4 }

-- a part paid, or gold that went to a clicker
local function debtOf(r, left, paid)
	if r.wrongTo then return W.Lf("%s got %s, you owe %s", W.ShowName(r.wrongTo, "player"), K.Money(r.wrongSum or 0), K.Money(left)) end
	return (paid or 0) > 0 and W.Lf("You owe %s", K.Money(left)) or nil
end

-- Waiting on a Warlock who is away, or who does nothing for me in two minutes though I am next: the words, or nil.
local SILENT = 120
local function noOne(r, n, short, unit)
	local d = W.drivers[r.driverKey or ""]
	if d and d.state == "paused" or unit and W.Plain(call(UnitIsAFK, unit)) == true then return W.Lf("%s is away", W.ShowName(r.driver, "driver", "as")) end
	if not short and (n == nil or n == 1) and W.Now() - (r.changed or W.Now()) >= SILENT then return L["No answer"] end
end
-- the others who go there now
local function others(r)
	for _, o in ipairs(UI.Offers(nil, { summon = true })) do
		if o.key ~= r.driverKey and o.state == "open" and W.SamePlace(o.place, r.dest) then return true end
	end
	return false
end
local function toOthers(r)
	local place, leave = r.dest, W.InGroup() and not r.wasGrouped
	if W.CancelRide() == false then return end
	W.ClearRide()
	if leave then W.LeaveGroup() end
	W.Mod("UI.Ride").OpenPlace(place)
end

-- Not in the group yet. Their addon says "invited" when it tries: the invite can come later, from another player in the group, or
-- never. Once it is here the game's own box asks (it is answered by itself with Auto-join on).
local function inviteLine(r, since)
	return (W.InviteBox(r) == "ride" and W.LC("rider", "Invited") or L["Waiting for an invite"]) .. "  " .. clock(W.Now() - since)
end

-- Is the game's own summon box on the screen?
function UI.SummonBox()
	local seen = rawget(_G, "IsSummonConfirmationDialogVisible")
	if type(seen) == "function" then return W.Plain(call(seen)) and true or false end
	return W.Plain(call(rawget(_G, "StaticPopup_Visible"), "CONFIRM_SUMMON")) and true or false
end

local function summon(r)
	local j = { id = r.id, icon = UI.OfferIcon("summon"), place = r.dest, who = r.driver, key = r.driverKey, class = "WARLOCK", price = r.price,
		steps = { r.state == "requesting" and L["Asked"] or L["Booked"], L["In group"], L["Summon"], W.PlaceLabel(r.dest) }, at = AT[r.state] or 1 }
	local me, to = UI.Map.MeXY(), UI.Map.PlaceXY(r.dest)
	if r.state == "requesting" or r.state == "accepted" or r.state == "invited" or r.state == "ingroup" then Mod.from = me or Mod.from end
	local from = Mod.from or me
	j.scene = { me = me, pins = to and { { x = to[1], y = to[2], name = r.dest, label = W.PlaceLabel(r.dest), lit = true } } or {},
		lines = from and to and { { from, to, true } } or {}, stone = (j.at - 1) / 3 }
	if r.state == "declined" or r.state == "timeout" or r.state == "failed" then
		j.over = r.state == "timeout" and L["No answer"] or r.reason == "left" and LEFT[r.leftHow or ""] and L[LEFT[r.leftHow]] or L[WHY[r.reason or ""] or r.state == "declined" and "Declined" or W.drivers[r.driverKey or ""] and "Timed out" or "Went offline"]
		j.back = function() W.ClearRide() UI.Refresh(true) end
		if r.reason ~= "left" then j.others = function() UI.Open("Ride") W.Mod("UI.Ride").OpenPlace(r.dest) end end
		return j
	end
	if r.state == "done" and r.removed and not r.paid then -- (while the summon was up)
		j.over, j.back = L["Removed from the group"], function() W.ClearRide() UI.Refresh(true) end
		return j
	end
	if r.state == "requesting" then j.detail = W.Lf("No answer yet  %s", clock(W.Now() - (r.at or r.changed or W.Now())))
	elseif r.state == "invited" and not W.InGroup() then
		j.detail = inviteLine(r, r.changed or W.Now())
	elseif r.state == "accepted" or r.state == "ingroup" then
		local n = W.Int(r.position)
		local short = type(r.ritual) == "table" and r.ritual.phase == "w"
		j.detail = r.refused and L["Summon declined"] or r.missed and L["Summon missed"] or short and L["Waiting for clickers"] or n == 1 and r.state == "ingroup" and L["You're next"] or n and W.Lf("#%d in line", n) or L["Waiting"]
		if not (r.refused or r.missed) then j.detail = j.detail .. "  " .. clock(W.Now() - (r.changed or W.Now())) end
		if r.held then
			j.act = { text = L["Ask again"], on = true, run = function() W.AskAgain() UI.Refresh(true) end }
			j.need = true
		end
		local _, unit = K.ClassOf(r.driverKey)
		local gone = not r.held and noOne(r, n, short, unit)
		if unit and W.Plain(call(UnitIsConnected, unit)) == false then gone = L["Warlock offline"] end
		if gone then
			j.detail, j.colour = gone, C.red
			if not r.paid and (r.paidSoFar or 0) == 0 and others(r) then j.act = { text = L["Other Warlocks"], on = true, run = function() toOthers(r) UI.Refresh(true) end } end
		end
	elseif r.state == "portal" and r.summonUp then
		local left = call(type(C_SummonInfo) == "table" and C_SummonInfo.GetSummonConfirmTimeLeft or rawget(_G, "GetSummonConfirmTimeLeft"))
		left = W.Num(left) or 0
		local took = r.tookBox or r.summonAccepted
		if left > 0 and not took then j.detail, j.brief = clock(left), L["Summon"] .. "  " .. clock(left) end
		local stuck = W.Plain(call(rawget(_G, "PlayerCanTeleport"))) == false -- (the game's own box greys out then too)
		if not took then -- (beside the game's own box: whoever presses here means yes)
			j.act = { text = L["Accept"], on = not W.InCombat() and not stuck, run = function()
				local ok, why = W.AcceptSummon()
				if not ok and why then UI.Toast(why, "warn") end
			end }
		end
		if W.InCombat() then j.detail, j.colour, j.brief = L["In combat"], C.red, nil elseif stuck then j.detail, j.colour, j.brief = L["You can't teleport now"], C.red, nil end
		j.need = not took
	elseif r.state == "arrived" or r.state == "paying" then
		local left, paid = W.FareLeft()
		if left > 0 then payStep(j, W.Key(r.payee or r.driver), left, r.payee or r.driver, debtOf(r, left, paid)) end
		j.act = j.act or { text = L["Done"], on = true, run = function() W.EndRide("rider") end }
		j.need = left > 0
	elseif r.state == "done" then
		local left, to = W.FareLeft(), r.payee or r.driver
		local function away() W.ClearRide() UI.Refresh(true) end
		if left > 0 and (W.TradePartnerOK() or not trading() and near(unitOf(W.Key(to)))) then -- (it can still be paid)
			payStep(j, W.Key(to), left, to)
			if not j.detail then j.detail, j.colour = L["Not paid"], C.red end
			j.cancel, j.cancelText = away, L["Done"]
			return j
		end
		if r.unpaid then j.detail, j.colour = L["Not paid"], C.red
		else j.right, j.detail, j.colour = "|A:common-icon-checkmark:16:16|a", L["Paid"], C.green end
		j.act = { text = L["Done"], on = true, run = away }
		j.paid = not r.unpaid
	end
	if j.at < 3 or j.at == 3 and not (r.tookBox or r.summonAccepted) then
		j.cancelMacro = function() return W.CancelMacro() end
		j.cancel = function()
			if W.CancelRide() ~= false then W.ClearRide() end
			UI.Refresh(true)
		end
	end
	return j
end

---------------------------------------------------------------------------
-- A portal
---------------------------------------------------------------------------

local function setPin(t)
	local x, y = nil, nil
	local p = W.ExactPlace(t.from)
	if p then x, y = p.x, p.y end
	local mapID = t.mapID or p and p.mapID
	if type(C_Map) ~= "table" or not mapID then return end
	if x and p.mapID == mapID and C_Map.SetUserWaypoint and UiMapPoint and (not C_Map.CanSetUserWaypointOnMap or W.Plain(call(C_Map.CanSetUserWaypointOnMap, mapID)) ~= false) then
		call(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
		if C_SuperTrack then call(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
	end
	-- (the C one: the Lua OpenWorldMap would run the map's own code as this addon's)
	if C_Map.OpenWorldMap and not W.InCombat() then call(C_Map.OpenWorldMap, mapID) end
end

local PORT_WHY = { closed = "Closed", full = "Group full", busy = "Busy", price = "Price changed", declined = "Declined", group = "The Mage is in a group", rune = "No Rune of Portals" }
local PORT_END = { stopped = "The Mage stopped", removed = "Removed from the group", gone = "The Mage left", out = "No longer in the group", late = "Timed out",
	group = "The Mage is in a group" }
-- the unit of this player has gone offline
local function offline(key)
	local _, unit = K.ClassOf(key)
	return unit ~= nil and W.Plain(call(UnitIsConnected, unit)) == false
end

local function portal(t)
	local j = { id = t.id, kind = "portal", icon = UI.OfferIcon("portal", t.place), place = t.place, who = t.name, key = t.key, class = "MAGE", price = t.price,
		steps = { t.state == "requesting" and L["Asked"] or L["Booked"], L["In group"], W.PlaceLabel(t.from), L["Portal"], W.PlaceLabel(t.place) } }
	local paid, over = (t.paid or 0) >= t.price, (t.paid or 0) - t.price
	j.at = t.state == "done" and 5 or t.state == "portal" and 4 or t.state == "ingroup" and (t.here and 3 or 2) or 1
	local me, via, to = UI.Map.MeXY(), UI.Map.PlaceXY(t.from) or UI.Map.ZoneXY(t.mapID), UI.Map.PlaceXY(t.place)
	local lines = {}
	if me and via and not t.here and t.state ~= "done" then lines[#lines + 1] = { me, via, false } end
	if via and to then lines[#lines + 1] = { via, to, true } end
	j.scene = { me = me, lines = lines, bend = via and { via[1], via[2], icon = j.icon } or nil,
		pins = to and { { x = to[1], y = to[2], name = t.place, label = W.PlaceLabel(t.place), lit = true } } or {},
		stone = t.state == "done" and 1 or t.state == "portal" and 0.75 or #lines == 2 and (t.here and 0.5 or 0) or 0 }
	if t.state == "declined" or t.state == "timeout" or t.state == "failed" or t.state == "cancelled" then
		j.over = t.state == "timeout" and L["No answer"] or t.state == "declined" and L[PORT_WHY[t.reason or ""] or "Declined"] or L[PORT_END[t.reason or ""] or "Cancelled"]
		if (t.paid or 0) > 0 and t.reason ~= "out" then j.brief, j.over = j.over, W.Lf("You paid %s, no portal", K.Money(t.paid))
		elseif (t.paid or 0) > 0 then j.right = W.Lf("Paid %s", K.Money(t.paid)) end
		j.back = function() W.Ports.Clear() UI.Refresh(true) end
		if (t.paid or 0) == 0 and t.state ~= "cancelled" then j.others = function() UI.OpenPortals(t.place) end end
		return j
	end
	if t.state == "requesting" then j.detail = W.Lf("No answer yet  %s", clock(W.Now() - t.at))
	elseif t.state == "accepted" and not W.InGroup() then
		j.detail = inviteLine({ driverKey = t.key }, t.stateAt or t.at)
	elseif t.state == "ingroup" and not t.here then
		j.act = { text = L["Map pin"], on = true, run = function() setPin(t) end }
	elseif t.state == "ingroup" and not paid then
		local both = trading() and W.Eats and W.Eats.OrderWith(t.key) -- (one trade for the portal and the food)
		payStep(j, t.key, -over + (both and W.Eats.Owed(both) or 0), t.name, (t.paid or 0) > 0 and W.Lf("You owe %s", K.Money(-over)) or nil)
		if not j.act.on and not trading() then j.act = { text = L["Map pin"], on = true, run = function() setPin(t) end } end
		j.need = j.act.text ~= L["Map pin"]
	elseif t.state == "ingroup" and t.missed and not t.asked then
		j.detail, j.colour, j.need = L["The portal is gone"], C.red, true
		j.act = { text = L["Ask again"], on = true, run = function() W.Ports.Again() UI.Refresh(true) end }
	elseif t.state == "ingroup" and (t.wait == "rune" or over > 0) then
		j.detail, j.colour = t.wait == "rune" and L["No Rune of Portals"] or W.Lf("%s too much", K.Money(over)), C.red
	elseif t.state == "ingroup" then
		j.detail, j.colour = (t.asked and L["Asked again"] or L["Paid"]) .. "  " .. clock(W.Now() - (t.paidAt or t.at)), C.green
	elseif t.state == "portal" then
		j.detail, j.need = L["Click the portal"], true
	elseif t.state == "done" then
		j.act = { text = L["Done"], on = true, run = function() W.Ports.Clear() UI.Refresh(true) end }
		j.paid = paid and over == 0
		if not paid then j.detail, j.colour = L["Not paid"], C.red end
	end
	if paid then j.right = "|A:common-icon-checkmark:16:16|a" end
	if (t.state == "ingroup" or t.state == "accepted") and offline(t.key) then j.detail, j.colour = L["Mage offline"], C.red end
	-- (paid: not at once, a Mage needs a moment to cast)
	if j.at < 4 and (not paid or t.missed or offline(t.key) or W.Now() - (t.paidAt or t.at) >= 60) then j.cancel = function() W.Ports.Clear() UI.Refresh(true) end end
	return j
end

function UI.Journey()
	local r, t = W.ride, W.Ports.Trip()
	if r and r.state ~= "cancelled" and AT[r.state] or r and (r.state == "declined" or r.state == "timeout" or r.state == "failed") then
		if W.RideActive() or not W.Ports.Active() then return summon(r) end
	end
	if t and t.state ~= "cancelled" then return portal(t) end
	return UI.CallJourney()
end

---------------------------------------------------------------------------
-- A food order
---------------------------------------------------------------------------

local OVER = { declined = "Declined", busy = "Busy", stock = "Out of stock", noanswer = "No answer", silent = "No answer", timeout = "No answer",
	gone = "Went offline", off = "Closed", reach = "Cancelled", mcancel = "Cancelled", handover = "Cancelled" }
local hidden -- the ended order the buyer has put away

function UI.FoodJourney()
	local E = W.Eats
	local o = E and E.MyOrder and E.MyOrder()
	if not o or o.id == hidden or o.state == "cancelled" or W.Now() - (o.at or 0) > 1800 then return nil end
	local j = { id = o.id, icon = K.ItemIcon(8079, "Interface\\Icons\\INV_Drink_18"), place = L["Food and water"], who = o.mageName, key = o.mage, class = "MAGE",
		price = o.fee, steps = { L["Ordered"], L["On the way"], L["Delivered"] }, at = o.state == "waiting" and 1 or o.state == "accepted" and 2 or 3 }
	local function away() hidden = o.id UI.Refresh(true) end
	local whole, water, food, owed = { rows = o.rows }, 0, 0, o.fee
	if E.Left and type(o.rows) == "table" then
		j.place = E.ItemsText(E.Left(whole))
		water, food = E.Left(o)
		owed = E.Owed(o)
	end
	local me, from = UI.Map.MeXY(), UI.Map.ZoneXY(o.map)
	j.scene = { me = me, pins = {} }
	for _, c in ipairs(E.Couriers()) do if c.key == o.mage then from = UI.Map.ZoneXY(c.map) or from end end
	if from and me and o.state == "accepted" then
		j.scene.lines, j.scene.stone = { { from, me, true } }, 0.5
		j.scene.pins = { { x = from[1], y = from[2], class = "MAGE" } }
	end
	if o.state == "waiting" then j.detail = W.Lf("No answer yet  %s", clock(W.Now() - o.at))
	elseif o.state == "accepted" then
		local yards = W.Num(call(E.Distance, o.id))
		j.detail = yards and yards >= 20 and W.Lf("%d yards", math.floor(yards)) or nil
		if trading() then
			local warn, sum = call(E.TradeWarning, o.id), E.TradeSum and E.TradeSum(o.id)
			if not warn and sum and sum.theirs and (sum.water < water or sum.food < food) then -- (the Mage has accepted: that is all they give)
				warn = W.Lf("%s missing", E.ItemsText(math.max(0, water - sum.water), math.max(0, food - sum.food)))
			end
			if type(warn) == "string" then j.detail, j.colour = warn, C.red
			else typing(j, owed) end
			j.need = true
		elseif o.traded and water + food > 0 then
			j.detail, j.colour, j.need = W.Lf("%s missing", E.ItemsText(water, food)), C.red, true
		elseif o.traded and owed > 0 then
			payStep(j, o.mage, owed, o.mageName)
			j.detail, j.colour, j.need = W.Lf("You owe %s", K.Money(owed)), C.red, true
		elseif offline(o.mage) then j.detail, j.colour = L["Mage offline"], C.red
		end
		if o.traded and owed == 0 then j.right = "|A:common-icon-checkmark:16:16|a" end
	elseif o.state == "delivered" then
		j.act = { text = L["Done"], on = true, run = away }
		j.right = "|A:common-icon-checkmark:16:16|a"
		j.paid = (o.paid or 0) == (o.fee or 0)
		if (o.paid or 0) > o.fee then j.detail, j.colour = W.Lf("%s too much", K.Money(o.paid - o.fee)), C.red end
	else
		j.over, j.back = L[OVER[o.state] or "Cancelled"], away
		local got = (o.water or 0) + (o.food or 0) > 0
		if (o.paid or 0) > 0 and not got then j.brief, j.over = j.over, W.Lf("You paid %s, got nothing", K.Money(o.paid))
		elseif (o.paid or 0) > 0 then j.right = W.Lf("Paid %s", K.Money(o.paid))
		elseif got then j.over = L["Not paid"]
		else j.others = function() UI.Open("Food") end end
	end
	if j.at < 3 and not j.over then j.cancel = function() E.CancelOrder(o.id) away() end end
	return j
end

-- A Warlock on the move: the summon now goes somewhere else.
W.Listen("RIDE_MOVED", function(r) if type(r) == "table" and r.dest then UI.Toast(W.Lf("The summon now goes to %s", W.PlaceLabel(r.dest)), "warn") end end)

-- One sound when a step needs me, one when it falls through, whichever screen is up.
local told
-- Done and paid: it puts itself away after a moment, so nobody has to press Done.
local PAID_FOR = 5
local paidId, paidAt
local function putAway(id, run)
	if id ~= paidId then paidId, paidAt = id, W.Now() end
	if id and W.Now() - paidAt >= PAID_FOR then
		paidId = nil
		run()
	end
end
W.OnLogin(function()
	W.Every(1, function()
		local j = UI.Journey() or UI.FoodJourney()
		if j and j.paid and not j.over then putAway(j.id, j.act.run) else putAway(UI.CallPaid()) end
		local now = j and (j.over and "over" or j.need and "need") and j.id .. (j.over and "over" or j.need and "need" .. j.at) or nil
		if now and now ~= told then W.Sound(j.over and "alert" or "found") end
		told = now or told
	end)
end)

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

function UI.Progress(side)
	local p = CreateFrame("Frame", nil, side)
	p:SetAllPoints()
	p:Hide()
	p.icon = K.Round(p, 42)
	p.icon:SetPoint("TOPLEFT", 8, -14)
	p.place = K.Text(p, "GameFontNormalLarge", 62, -15, 146)
	p.who = CreateFrame("Button", nil, p)
	p.who:SetPoint("TOPLEFT", 62, -37)
	p.who:SetSize(146, 16)
	p.who.label = K.Text(p.who, "GameFontHighlight", 0, -1, 146)
	p.who:SetScript("OnClick", function() if p.j and p.j.who then call(ChatFrame_SendTell or ChatFrameUtil and ChatFrameUtil.SendTell, p.j.who) end end)
	K.Divider(p, 4, -68, 300)
	p.over = K.Text(p, "GameFontNormalHuge", nil, nil, 280, "CENTER")
	p.over:SetPoint("CENTER", 0, 20)
	p.steps = {}
	local rail = CreateFrame("Frame", nil, p)
	rail:SetAllPoints()
	local top = CreateFrame("Frame", nil, p)
	top:SetAllPoints()
	top:SetFrameLevel(rail:GetFrameLevel() + 2)
	for i = 1, 5 do
		local s = {}
		if i > 1 then s.line = MapMod.Line(rail, "BACKGROUND") end
		s.pin = top:CreateTexture(nil, "ARTWORK")
		s.pin:SetSize(14, 14)
		K.Atlas(s.pin, "WhiteCircle-RaidBlips", "Interface\\CharacterFrame\\TempPortraitAlphaMask")
		s.label = K.Text(top, "GameFontNormal", nil, nil, 200)
		p.steps[i] = s
	end
	p.stone = CreateFrame("Frame", nil, top)
	p.stone:SetSize(34, 34)
	UI.StoneFace(p.stone)
	local halo = p.stone:CreateTexture(nil, "BACKGROUND")
	halo:SetPoint("CENTER")
	halo:SetSize(50, 50)
	K.Atlas(halo, "Waypoint-MapPin-ButtonToggle", "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	halo:SetAlpha(0)
	local pulse = halo:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local a = pulse:CreateAnimation("Alpha")
	a:SetFromAlpha(0.2)
	a:SetToAlpha(1)
	a:SetDuration(0.8)
	p.detail = K.Text(top, "GameFontHighlight", nil, nil, 194)

	p.cancel = K.Button(p, L["Cancel"], 84, 32)
	p.cancel:SetPoint("TOPRIGHT", -4, -18)
	UI.Secure.Arm(p.cancel, function()
		if not p.j or not p.j.cancel then return false end
		return p.j.cancelMacro and p.j.cancelMacro() or nil
	end, function() if p.j and p.j.cancel then p.j.cancel() end end)
	p.act = K.Big(p, 300, 40, function() if p.j and p.j.act and p.j.act.run then p.j.act.run() UI.Refresh() end end)
	p.act:SetPoint("BOTTOM", 0, 8)

	function p:Set(j)
		self.j = j
		self:SetShown(j ~= nil)
		if not j then return end
		if j.over then j.act = { text = j.backText or L["Back"], on = true, run = j.back } end
		self.icon.tex:SetTexture(j.icon)
		K.Title(self.place, W.PlaceLabel(j.place))
		self.who.label:SetText((j.who and W.ShowName(j.who, "driver", "short") .. "   " or "") .. "|cffffffff" .. (j.right or K.Money(j.price)) .. "|r")
		K.Class(self.who.label, j.class)
		self.over:SetText(j.over or "")
		local n = #j.steps
		local gap = 304 / (n - 1)
		for i, s in ipairs(self.steps) do
			local text = not j.over and j.steps[i]
			local y = -112 - (i - 1) * gap
			s.pin:SetShown(text and i ~= j.at or false)
			s.label:SetShown(text and true or false)
			if s.line then s.line:SetShown(text and true or false) end
			if text then
				s.pin:ClearAllPoints()
				s.pin:SetPoint("CENTER", top, "TOPLEFT", 34, y)
				local dot = i < j.at and C.live or C.dark
				s.pin:SetVertexColor(dot[1], dot[2], dot[3])
				s.label:ClearAllPoints()
				s.label:SetPoint("LEFT", top, "TOPLEFT", 66, y)
				s.label:SetFontObject(i == j.at and "GameFontHighlightLarge" or "GameFontNormal")
				s.label:SetText(text)
				local c = i == j.at and C.white or i < j.at and C.gold or C.quiet
				s.label:SetTextColor(c[1], c[2], c[3])
				if s.line then
					s.line:SetStartPoint("TOPLEFT", rail, 34, y + gap)
					s.line:SetEndPoint("TOPLEFT", rail, 34, y)
					MapMod.PaintLine(s.line, i <= j.at and C.live or C.dark)
				end
				if i == j.at then
					self.stone:ClearAllPoints()
					self.stone:SetPoint("CENTER", top, "TOPLEFT", 34, y)
					self.detail:ClearAllPoints()
					self.detail:SetPoint("TOPLEFT", top, "TOPLEFT", 66, y - 13)
				end
			end
		end
		self.stone:SetShown(not j.over)
		if j.need and not pulse:IsPlaying() then pulse:Play() elseif not j.need and pulse:IsPlaying() then pulse:Stop() end
		self.detail:SetText(not j.over and j.detail or "")
		local dc = j.colour or C.quiet
		self.detail:SetTextColor(dc[1], dc[2], dc[3])
		self.cancel:SetShown(j.cancel ~= nil and not j.over)
		self.cancel:SetText(j.cancelText or L["Cancel"])
		self.act:SetShown(j.act ~= nil)
		if j.act then
			self.act:Set(j.act.text, j.act.on)
		end
		UI.Map.Draw(j.scene)
	end
	return p
end
