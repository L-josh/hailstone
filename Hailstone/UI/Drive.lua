-- Module: UI.Drive
-- Purpose: Earn. A Warlock's place, price and clickers; a Mage's cities, food and prices; signing up as a clicker; then the
--   queue and one big button.
-- API: W.Driver.SetOnline(on, waitCrew, noAsk), W.Driver.Toggle, W.Driver.OPEN_WHY; UI.DriveView() for the strip

local _, W = ...
local Mod = W.Module("UI.Drive", { "UI.Kit", "UI.Map", "UI.Secure" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local DR, P = W.Drive, W.Ports
local call = K.call
local D = type(W.Driver) == "table" and W.Driver or {}
W.Driver = D
local J = W.Jobs
local lock, mage, click, live, slot, seg, callPanel
local clicker = false -- the second word above: a Warlock or Mage looks at the clickers' side

---------------------------------------------------------------------------
-- Open and close
---------------------------------------------------------------------------

D.OPEN_WHY = { summoner = L["You need a Warlock"], lead = L["You need lead or assist"], class = L["Only a Warlock can summon"],
	rr = L["Another summon addon is on"], provider = L["Another summon addon is on"], member = L["Only the Warlock can stop"],
	crew = L["You need 2 clickers in your group"] }

local picked, crewWas = {}, {} -- the clickers shown before Start; who was in the crew
local enlist

local function setOnline(on, waitCrew)
	if on and (call(W.Provider) or DR.Lock()) then return false end
	local ok, why = DR.SetOpen(on, on and waitCrew or nil)
	if not ok and (on or why == "member") then
		UI.Toast(D.OPEN_WHY[why or ""] or L["Can't start now"], "warn")
		return false
	end
	W.Sound(on and "open" or "close")
	if not on and DR.ShiftSummary then call(DR.ShiftSummary) end
	UI.Refresh()
	return true
end

-- off the list and out of the group (from a click)
function UI.DropRider(c, why)
	local inIt = W.InGroupWith(c.key)
	DR.Remove(c, why)
	if inIt and W.InCombat() then UI.Toast(L["In combat"], "warn")
	elseif inIt then W.Try("kick", rawget(_G, "UninviteUnit") or C_PartyInfo and C_PartyInfo.UninviteUnit, DR.CleanName(c.name) or c.name) end
end
-- one: "Kaelin paid 50s", when only one did
local function askClose(n, yes, paid, one)
	if type(StaticPopupDialogs) ~= "table" then return yes() end
	StaticPopupDialogs.HAILSTONE_CLOSE = {
		text = one and W.Lf("%s. Stop anyway?", one) or paid and paid > 0 and W.Plural(paid, "%d paid rider still waiting. Stop anyway?", "%d paid riders still waiting. Stop anyway?")
			or W.Plural(n, "%d rider still waiting. Stop anyway?", "%d riders still waiting. Stop anyway?"),
		button1 = L["Stop"], button2 = L["Cancel"],
		OnAccept = function() W.Safe("close", yes) end,
		timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
	}
	StaticPopup_Show("HAILSTONE_CLOSE")
end

function D.SetOnline(on, waitCrew, noAsk)
	on = on and true or false
	local n = not on and not noAsk and DR.IsOpen() and DR.Mode() ~= "raid" and DR.Role() == "driver" and DR.UnfinishedCount() or 0
	if n > 0 and type(StaticPopupDialogs) == "table" then
		askClose(n, function()
			setOnline(false)
			for _, c in ipairs(DR.Sorted()) do
				if c.state == "lead" or c.state == "queued" or c.state == "invited" or c.state == "joined" then UI.DropRider(c, "stop") end
			end
		end)
		return false
	end
	if not on or DR.IsOpen() or not DR.IsCaptain() then return setOnline(on, waitCrew) end
	if DR.Mode() ~= "raid" and W.Str(DR.char().dest) then DR.SetDest("") end
	enlist()
	if not setOnline(true, waitCrew) then return false end
	if not DR.Roam() then for _, m in ipairs(DR.Crew()) do if not m.me then DR.OfferCrew(m.name) end end end
	return true
end
function D.Toggle() return D.SetOnline(not DR.IsOpen()) end

-- A Mage's two trades open and close together.
local function E() return W.Eats end
local function sellsFood() return W.Char().foodOff ~= true and E() and E().IsOn() end
local function mageOpen() return P.IsOpen() or E() and E().Delivering() end
local function orders() return E() and E().Offers() or {} end
local function hasPaid(name, copper) return W.Lf("%s paid %s", W.ShowName(name, "rider"), K.Money(copper)) end
-- Off my list, from a click. Who has paid is asked about first.
local function askRemove(name, copper, yes)
	if copper <= 0 or type(StaticPopupDialogs) ~= "table" then return yes() end
	StaticPopupDialogs.HAILSTONE_REMOVE = {
		text = W.Lf("%s. Remove anyway?", hasPaid(name, copper)), button1 = L["Remove"], button2 = L["Cancel"],
		OnAccept = function() W.Safe("remove", yes) UI.Refresh(true) end,
		timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
	}
	StaticPopup_Show("HAILSTONE_REMOVE")
end
local function openMage(on, sure)
	local n, paid, one = 0, 0, nil
	local function count(name, copper)
		n = n + 1
		if copper > 0 then paid, one = paid + 1, paid == 0 and hasPaid(name, copper) or nil end
	end
	for _, r in ipairs(P.Riders()) do if r.state ~= "gone" then count(r.name, r.got or 0) end end
	for _, o in ipairs(orders()) do count(o.buyerName, o.paid or 0) end
	if not on and not sure and n > 0 then return askClose(n, function() openMage(false, true) end, paid, one) end
	if on then
		if #P.Cities() > 0 then P.Open(true) end
		if sellsFood() then
			E().SignUp()
			E().SetDelivering(true)
		end
	else
		P.Open(false)
		for i = #P.Riders(), 1, -1 do P.Remove(P.Riders()[i], "stopped") end
		for _, o in ipairs(orders()) do if o.state == "waiting" then E().DeclineOrder(o.id) else E().CancelOrder(o.id) end end
		if E() then E().SetDelivering(false) end
	end
	W.Sound(on and "open" or "close")
	UI.Refresh(true)
end

---------------------------------------------------------------------------
-- Warlock, closed
---------------------------------------------------------------------------

local function crewSlot(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(44, 44)
	local round = K.Round(b, 44)
	round:SetAllPoints()
	round:EnableMouse(false)
	b.face = round.tex
	b.plus = round:CreateTexture(nil, "OVERLAY")
	b.plus:SetPoint("CENTER")
	b.plus:SetSize(18, 18)
	K.Atlas(b.plus, "common-button-list-plus", "Interface\\PaperDollInfoFrame\\Character-Plus")
	b.name = K.Text(b, "GameFontHighlightSmall", nil, nil, 70, "CENTER")
	b.name:SetPoint("TOP", b, "BOTTOM", 0, -5)
	b:SetScript("OnEnter", function(self) self.name:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function() UI.Refresh() end)
	b:SetScript("OnClick", function(self)
		local m = self.member
		if m then
			return K.Menu(self, W.ShowName(m.name, "driver", "full"), { { L["Remove"], function()
				UI.CrewLeft(m.key, true)
				if DR.IsCrewKey(m.key) then DR.RemoveCrew(m.name) end
				crewWas[m.key] = nil
				UI.Refresh(true)
			end } })
		end
		local items, have = {}, {}
		for _, c in ipairs(DR.Crew()) do have[c.key or ""] = true end
		if not DR.IsOpen() then for _, m in ipairs(picked) do have[m.key] = true end end
		for _, unit in ipairs(K.UNITS) do
			local name = unit ~= "player" and W.UnitName(unit)
			local key = name and W.Key(name)
			if key and key ~= W.myKey and not have[key] and K.Beside(unit) then
				have[key] = true
				items[#items + 1] = { W.ShowName(name, "driver", "full"), function()
					-- they can click the portal at once; one with the addon also gets a card, and may say no
					UI.CrewLeft(key, false)
					DR.AddPlainHelper(name)
					DR.OfferCrew(name)
					UI.Refresh(true)
				end }
			end
		end
		if #items == 0 then return UI.Toast(W.InGroup() and L["Nobody else is here"] or L["Invite someone first"], "warn") end
		K.Menu(self, L["Clickers"], items)
	end)
	return b
end

-- Closed, with clickers from the group: whoever stands beside me is one, whoever is not is none. Left out: those taken off by
-- hand, those who said no or left, and riders (kept over a /reload, forgotten when they leave the group). It is only a list on
-- this screen: nobody is told or put into the crew before Start.
local loaded
local function out()
	local ch = W.Char()
	if type(ch.notClickers) ~= "table" then ch.notClickers = {} end
	return ch.notClickers
end
function UI.CrewLeft(key, on)
	if not key then return end
	out()[key] = on or nil
	if on and DR.IsOpen() and DR.units[key] and not DR.customers[key] then DR.helpers[key] = true end -- (still in the group: a friend, no rider)
end

local function gather()
	if not DR.IsCaptain() then return end
	local left, here, inGroup = out(), {}, {}
	for _, unit in ipairs(K.UNITS) do
		local name = unit ~= "player" and W.UnitName(unit)
		local key = name and W.Key(name)
		if key and key ~= W.myKey then
			inGroup[key] = true
			if K.Beside(unit) then here[#here + 1] = { name = name, key = key } end
		end
	end
	local crew, gone = {}, {}
	for _, m in ipairs(DR.Crew()) do if not m.me and m.key then crew[m.key] = m.name end end
	for key in pairs(crewWas) do if not crew[key] then left[key] = true end end
	loaded = loaded or W.Now()
	if W.Now() - loaded > 10 then for key in pairs(left) do if not inGroup[key] then left[key] = nil end end end
	picked, crewWas = {}, {}
	local at = {}
	for i = 1, 2 do -- (who is in the crew already comes first)
		for _, m in ipairs(here) do
			if (crew[m.key] ~= nil) == (i == 1) and #picked < 4 and not (left[m.key] or DR.customers[m.key]) then
				picked[#picked + 1], at[m.key] = m, true
			end
		end
	end
	for key, name in pairs(crew) do if at[key] then crewWas[key] = true else gone[#gone + 1] = name end end
	for _, name in ipairs(gone) do DR.RemoveCrew(name) end
end

function UI.CrewReady()
	gather()
	return #picked >= 2
end

-- Start: the list becomes the crew. The others beside me are friends, not riders.
enlist = function()
	local hire, at = DR.Roam(), {}
	gather()
	for _, m in ipairs(picked) do
		at[m.key] = true
		if not hire and not DR.IsCrewKey(m.key) then DR.AddPlainHelper(m.name) end
		if not hire then crewWas[m.key] = true end
	end
	for _, unit in ipairs(K.UNITS) do
		local name = unit ~= "player" and W.UnitName(unit)
		local key = name and W.Key(name)
		if key and key ~= W.myKey and K.Beside(unit) and (hire or not at[key]) and not DR.customers[key] and DR.helpers then DR.helpers[key] = true end
	end
end

-- a rider in the group is no clicker once I stop
W.OnLogin(function()
	W.Every(2, function()
		if not DR.IsOpen() then return end
		for key in pairs(DR.customers) do if not DR.IsCrewKey(key) then out()[key] = true end end
	end)
end)

-- Up to four faces: my crew, then the empty places still needed.
local function crewRow(parent, x, y, list)
	local f = CreateFrame("Frame", nil, parent)
	f:SetPoint("TOPLEFT", x, y)
	f:SetSize(288, 66)
	local slots = {}
	f.slots = slots
	function f:Load()
		local crew = {}
		for _, m in ipairs(list and list() or DR.Crew()) do if not m.me then crew[#crew + 1] = m end end
		local n = math.min(4, math.max(2, #crew))
		local boss = DR.IsCaptain()
		for i = 1, 4 do
			local s = slots[i] or crewSlot(f)
			slots[i] = s
			s:ClearAllPoints()
			s:SetPoint("TOPLEFT", (i - 1) * 72 + 12, 0)
			local m = crew[i]
			s.member = m
			s:SetShown(i <= n and (m ~= nil or boss))
			if m then
				local _, unit = K.ClassOf(m.key)
				if unit then K.Face(s.face, unit) else s.face:SetTexture("Interface\\CharacterFrame\\TempPortrait") end
				s.face:SetDesaturated(unit == nil)
				s.name:SetText(W.ShowName(m.name, "driver"))
				local c = unit and (unit == "player" or K.Beside(unit)) and C.white or C.off
				s.name:SetTextColor(c[1], c[2], c[3])
			else
				s.face:SetColorTexture(0.05, 0.04, 0.03, 1)
				s.face:SetDesaturated(false)
				s.name:SetText(L["Add"])
				s.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			end
			s.plus:SetShown(not m)
			s:SetEnabled(boss)
		end
	end
	return f
end

local function head(f, text, y, x) K.Text(f, "GameFontNormal", x or 10, y, 290 - (x or 10)):SetText(text) end

local function acceptBox(f, y)
	return K.Check(f, 6, y, L["Auto-accept riders"], function() return DR.Opt("autoAccept") ~= false end, function(v)
		DR.SetOpt("autoAccept", v)
		DR.SetOpt("autoInvite", v)
	end)
end

local raised -- the price Hire set for a Warlock who had none of their own
local function setHire(on)
	local price = DR.char().price
	if on and price == W.DEFAULT_PRICE and price < 2 * J.Pay() then
		raised = DR.SetPrice(2 * J.Pay() + 10000)
	elseif not on and raised then
		if price == raised then DR.SetPrice(W.DEFAULT_PRICE) end
		raised = nil
	end
	DR.SetRoam(on)
	UI.Refresh(true)
end

local function buildLock(f)
	lock = CreateFrame("Frame", nil, f)
	lock:SetAllPoints()
	head(lock, L["Summon to"], -58)
	lock.here = K.Text(lock, "GameFontHighlight", nil, nil, 120, "RIGHT", C.green)
	lock.here:SetPoint("TOPRIGHT", -14, -58)
	lock.here:SetText(L["Here"])
	local face = K.Round(lock, 34)
	face:SetPoint("TOPLEFT", 10, -80)
	face.tex:SetTexture(UI.OfferIcon("summon"))
	lock.place = K.Text(lock, "GameFontHighlightLarge", 56, -90, 240) -- (always where I stand: a Warlock can summon nowhere else)
	head(lock, L["Price"], -132)
	lock.price = K.MoneyBox(lock, 4, -150, function() return DR.char().price end, function(v) DR.SetPrice(v) end)
	head(lock, L["Soul Shards"], -132, 166)
	lock.shards = K.Text(lock, "GameFontHighlightLarge", 192, -163, 90)
	local gem = lock:CreateTexture(nil, "ARTWORK")
	gem:SetSize(20, 20)
	gem:SetPoint("TOPLEFT", 168, -160)
	gem:SetTexture("Interface\\Icons\\INV_Misc_Gem_Amethyst_02")
	head(lock, L["Clickers"], -200)
	lock.count = K.Text(lock, "GameFontHighlight", nil, nil, 120, "RIGHT")
	lock.count:SetPoint("TOPRIGHT", -14, -200)
	lock.how = K.Segments(lock, 4, -216, 300, { L["My group"], L["Hire"] }, function(i) setHire(i == 2) end, 26)
	lock.crew = crewRow(lock, 4, -258, function() return picked end)
	lock.hire = CreateFrame("Frame", nil, lock)
	lock.hire:SetPoint("TOPLEFT", 0, -254)
	lock.hire:SetSize(300, 110)
	head(lock.hire, L["Pay per click"], -6)
	lock.pay = K.MoneyBox(lock.hire, 4, -24, J.Pay, J.SetPay)
	head(lock.hire, L["You keep"], -6, 166)
	lock.keep = K.Text(lock.hire, "GameFontHighlightLarge", 168, -36, 120)
	lock.accept = acceptBox(lock, -344)
	lock.owed = K.List(lock, 4, -374, 300, 92, 46, UI.OwedRow, UI.FillOwed)
	lock.go = K.Big(lock, 300, 40, function()
		D.SetOnline(true)
		if DR.IsOpen() then UI.NowOn(L["Your offer is online"], DR.IsOpen) end
	end)
	lock.go:SetPoint("BOTTOM", 0, 8)
	lock.go:Set(L["Start"], true)
end

local function loadLock()
	if W.Str(DR.char().dest) then DR.SetDest("") end
	K.Title(lock.place, W.PlaceLabel(DR.Dest()))
	lock.price:Load()
	local hire = DR.Roam()
	lock.how:Set(hire and 2 or 1)
	lock.crew:SetShown(not hire)
	lock.hire:SetShown(hire)
	if hire then
		lock.pay:Load()
		local keep = (tonumber(DR.char().price) or 0) - 2 * J.Pay()
		lock.keep:SetText((keep < 0 and "|cffff2020-" or "") .. K.Money(math.abs(keep)) .. (keep < 0 and "|r" or ""))
	else
		gather()
		lock.crew:Load()
	end
	local shards = DR.Shards() or 0
	lock.shards:SetText((shards == 0 and "|cffff2020" or "") .. shards .. (shards == 0 and "|r" or ""))
	local have = #picked
	local c = have >= 2 and C.green or C.quiet
	lock.count:SetText(hire and "" or W.Lf("%d of %d here", math.min(have, 2), 2))
	lock.count:SetTextColor(c[1], c[2], c[3])
	lock.accept:Load()
	lock.owed:Set(J.Owed())
	local loses = hire and (tonumber(DR.char().price) or 0) < 2 * J.Pay()
	local need = not hire and DR.Mode() ~= "raid" and not W.LabPrivate() and math.max(0, 2 - #picked) or 0
	lock.go:Set(need > 0 and W.Plural(need, "Need %d clicker", "Need %d clickers") or loses and L["Price too low"] or L["Start"], need == 0 and not loses)
end

---------------------------------------------------------------------------
-- The clicker
---------------------------------------------------------------------------

local NOT = { group = "Leave your group first", driving = "Stop first", crew = "You're already a clicker", asking = "You already have a trip" }

-- By hand: a Warlock paid me without a trade the addon saw. Asked first.
local function askPaid(o)
	local function yes()
		J.GotPaid(o.key)
		UI.Refresh(true)
	end
	if type(StaticPopupDialogs) ~= "table" then return yes() end
	StaticPopupDialogs.HAILSTONE_PAID = {
		text = W.Lf("Did %s pay you %s?", W.ShowName(o.name, "driver", "as"), W.Money(o.owed)),
		button1 = L["Paid"], button2 = L["Cancel"],
		OnAccept = function() W.Safe("paid", yes) end,
		timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
	}
	StaticPopup_Show("HAILSTONE_PAID")
end

-- A Warlock who still owes me.
local function owedRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetSize(290, 42)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	K.Plate(r, "mid")
	r.name = K.Text(r, "GameFontHighlight", 12, -7, 162)
	r.sub = K.Text(r, "GameFontHighlightSmall", 12, -23, 162, "LEFT", C.quiet)
	r.ask = K.Button(r, "", 108, 30)
	r.ask:SetPoint("RIGHT", -7, 0)
	UI.Secure.Arm(r.ask, function() return r.item and J.AskMacro(r.item.key) or false end, function()
		J.AskSent(r.item.key)
		UI.Refresh(true)
	end)
	r:SetScript("OnClick", function(self)
		local o = self.item
		K.Menu(self, W.ShowName(o.name, "driver", "as"), { { L["Mark as paid"], function() askPaid(o) end } })
	end)
	return r
end
local function fillOwedMe(r, o)
	r.name:SetText(W.ShowName(o.name, "driver", "as"))
	K.Class(r.name, "WARLOCK")
	r.sub:SetText(W.Lf("Owes you %s", K.Money(o.owed)))
	r.ask:SetText(o.asked and L["Asked"] or L["Ask to pay"])
	r.ask:SetEnabled(not o.asked)
end

local function buildClick(f)
	click = CreateFrame("Frame", nil, f)
	click:SetAllPoints()
	local set = CreateFrame("Frame", nil, click)
	set:SetPoint("TOPLEFT")
	set:SetPoint("BOTTOMRIGHT")
	click.set = set
	local icon = K.Round(set, 42)
	icon:SetPoint("TOPLEFT", 8, -66)
	icon.tex:SetTexture(UI.OfferIcon("summon"))
	K.Text(set, "GameFontNormalLarge", 62, -67, 220):SetText(L["Clicker"])
	click.at = K.Text(set, "GameFontHighlight", 62, -89, 220)
	K.Divider(set, 4, -120, 300)
	head(set, L["Minimum per click"], -136)
	click.least = K.MoneyBox(set, 4, -154, J.MinPay, J.SetMinPay)
	click.auto = K.Check(set, 6, -204, L["Auto-accept offers"], J.Auto, J.SetAuto)
	click.wait = K.Text(set, "GameFontHighlightLarge", nil, nil, 290, "CENTER", C.quiet)
	click.wait:SetPoint("CENTER", 0, -90)
	click.spin = CreateFrame("Frame", nil, set, "LoadingSpinnerTemplate")
	click.spin:SetSize(48, 48)
	click.spin:SetPoint("CENTER", 0, -40)

	local job = CreateFrame("Frame", nil, click)
	job:SetPoint("BOTTOMRIGHT")
	click.job = job
	job.icon = K.Round(job, 42)
	job.icon:SetPoint("TOPLEFT", 8, -14)
	K.ClassIcon(job.icon, "WARLOCK")
	job.place = K.Text(job, "GameFontNormalLarge", 62, -15, 220)
	job.who = K.Text(job, "GameFontHighlight", 62, -37, 220)
	K.Divider(job, 4, -68, 300)
	local function line(y, word)
		K.Text(job, "GameFontNormalLarge", 14, y, 160):SetText(word)
		local t = K.Text(job, "GameFontHighlightLarge", nil, nil, 130, "RIGHT")
		t:SetPoint("TOPRIGHT", -14, y)
		return t
	end
	job.pay, job.n, job.owed = line(-92, L["Per click"]), line(-124, L["Clicks"]), line(-156, L["Owed"])
	job.now = K.Text(job, "GameFontNormalHuge", nil, nil, 290, "CENTER")
	job.now:SetPoint("TOP", 0, -230)

	click.owed = K.List(click, 4, -374, 300, 92, 46, owedRow, fillOwedMe)
	click.go = K.Big(click, 300, 40, function()
		click.least.gold:ClearFocus()
		click.least.silver:ClearFocus()
		if click.left and W.Now() - click.left < 1 then return end -- (the second half of a double click on Leave)
		local my = J.My()
		if my and not my.ended then
			click.left = W.Now()
			J.Quit()
			J.SetOn(false)
		elseif J.On() then
			J.SetOn(false)
		else
			local ok, why = J.SetOn(true)
			if ok == false then UI.Toast(L[NOT[why or ""] or "Not connected"], "warn") else W.Sound("open") end
			if J.On() then UI.NowOn(L["You're signed up"], J.On) end
		end
		UI.Refresh(true)
	end)
	click.go:SetPoint("BOTTOM", 0, 8)
end

-- What the clicker has to do now: the words and their colour.
function UI.ClickerNow()
	local at = J.Now()
	if at == "portal" then return W.LC("ritual", "Click the portal"), C.green end
	if at == "far" then return L["Too far away"], C.red end
	if at == "off" then return L["Offline"], C.red end
end

local function loadClick()
	local my = J.My()
	if my and my.ended then my = nil end
	click.set:SetShown(my == nil)
	click.job:SetShown(my ~= nil)
	local owed = my and {} or J.OwedMe()
	click.owed:SetShown(#owed > 0)
	click.owed:Set(owed)
	if my then
		local text, c = UI.ClickerNow()
		c = c or C.quiet
		click.job.now:SetText(text or not my.joined and L["Waiting for an invite"] or "")
		click.job.now:SetTextColor(c[1], c[2], c[3])
		K.Title(click.job.place, W.PlaceLabel(my.place))
		click.job.who:SetText(W.ShowName(my.name, "driver", "as"))
		K.Class(click.job.who, "WARLOCK")
		click.job.pay:SetText(K.Money(my.pay))
		click.job.n:SetText(my.clicks or 0)
		click.job.owed:SetText(K.Money(my.owed or 0))
		return click.go:Set(L["Leave"], true)
	end
	click.least:Load()
	click.at:SetText(W.PlaceLabel((W.DestHere()) or ""))
	click.auto:Load()
	local on = J.On()
	click.spin:SetShown(on)
	click.wait:SetText(on and L["Waiting for a Warlock"] or "")
	click.go:Set(on and L["Stop"] or L["Sign up"], true)
end

---------------------------------------------------------------------------
-- Mage, closed
---------------------------------------------------------------------------

function UI.Switch(parent, y)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(42, 42)
	b.edge = b:CreateTexture(nil, "BACKGROUND")
	b.edge:SetPoint("TOPLEFT", -9, 9)
	b.edge:SetPoint("BOTTOMRIGHT", 9, -9)
	K.Atlas(b.edge, "Waypoint-MapPin-ButtonToggle", "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local round = K.Round(b, 42)
	round:SetPoint("CENTER")
	b.icon = round.tex
	function b:Paint(on)
		self.edge:SetShown(on)
		self.icon:SetDesaturated(not on)
		local v = on and 1 or 0.5
		self.icon:SetVertexColor(v, v, v)
		local c = on and C.white or C.quiet
		self.name:SetTextColor(c[1], c[2], c[3])
	end
	b.name = K.Text(b, "GameFontHighlightSmall", nil, nil, 98, "CENTER")
	b.name:SetPoint("TOP", b, "BOTTOM", 0, -6)
	-- city i of n, named beneath
	function b:Put(i, n, c)
		local step = math.min(100, 296 / n)
		self.city = c
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", 4 + step * (i - 0.5) - 21, y)
		self.icon:SetTexture(UI.OfferIcon("portal", c[2]))
		self.name:SetWidth(step - 2)
		self.name:SetText(W.PlaceLabel(c[2]))
		self:Show()
	end
	return b
end

local function buildMage(f)
	mage = CreateFrame("Frame", nil, f)
	mage:SetAllPoints()
	head(mage, L["Portals"], -58)
	mage.cities = {}
	mage.none = K.Text(mage, "GameFontDisable", 10, -90, 280, "LEFT", C.quiet)
	head(mage, L["Price"], -156)
	mage.price = K.MoneyBox(mage, 4, -174, P.Price, P.SetPrice)
	head(mage, L["Runes"], -156, 166)
	mage.runes = K.Text(mage, "GameFontHighlightLarge", 192, -187, 90)
	local rune = mage:CreateTexture(nil, "ARTWORK")
	rune:SetSize(20, 20)
	rune:SetPoint("TOPLEFT", 168, -184)
	rune:SetTexture("Interface\\Icons\\INV_Misc_Rune_08")
	K.Divider(mage, 6, -226, 294)
	mage.food = K.Check(mage, 6, -244, L["Food and water"], sellsFood, function(on) W.Char().foodOff = not on end)
	head(mage, L["Price per order"], -284)
	mage.fee = K.MoneyBox(mage, 4, -302, function() return E() and E().Fee() end, function(v) if E() and v > 0 then E().SetFee(v) end end)
	mage.accept = acceptBox(mage, -358)
	mage.go = K.Big(mage, 300, 40, function()
		openMage(true)
		if mageOpen() then UI.NowOn(L["Your offer is online"], mageOpen) end
	end)
	mage.go:SetPoint("BOTTOM", 0, 8)
end

local function loadMage()
	local known = P.Known()
	for i, c in ipairs(known) do
		local b = mage.cities[i]
		if not b then
			b = UI.Switch(mage, -78)
			b:SetScript("OnClick", function(self)
				P.ToggleCity(self.city[1])
				UI.Refresh(true)
			end)
			mage.cities[i] = b
		end
		b:Put(i, #known, c)
		b:Paint(P.CityOn(c[1]))
	end
	for i = #known + 1, #mage.cities do mage.cities[i]:Hide() end
	mage.none:SetText(#known == 0 and L["No portal spells yet"] or "")
	mage.food:Load()
	mage.price:Load()
	mage.fee:Load()
	mage.accept:Load()
	local runes, cities = P.Runes(), #P.Cities()
	mage.runes:SetText((runes == 0 and "|cffff2020" or "") .. runes .. (runes == 0 and "|r" or ""))
	local some = cities > 0 and runes > 0 or sellsFood() or false
	mage.go:Set(some and L["Start"] or cities > 0 and L["No Rune of Portals"] or #known > 0 and L["Pick a portal"] or L["Start"], some)
end

---------------------------------------------------------------------------
-- Open: the queue
---------------------------------------------------------------------------

local function zoneOf(unit) return K.ZoneOf(unit) end

local STATE = { queued = "In line", invited = "Invited", joined = "In group", waiting = "Summoned", summoned = "Summoned", ingroup = "In group", accepted = "Trade" }

local debt
local dropped = {} -- debts the Mage has put away, by trip or order id
-- Whose gold the Mage still has, for something that never came: a row until it is given back.
local function owedRow(out, id, key, name, copper)
	if dropped[id] then return end
	local class, unit = K.ClassOf(key)
	out[#out + 1] = { key = key, name = name, class = class, unit = unit, where = W.Lf("You owe %s", K.Money(copper)), owed = copper, back = true,
		menu = { { L["Remove"], function() dropped[id] = true UI.Refresh(true) end } } }
end
local function owedRows(out)
	for _, r in ipairs(P.Debts()) do owedRow(out, r.id, r.key, r.name, r.got) end
	for _, o in ipairs(E() and E().Debts() or {}) do owedRow(out, o.id, o.buyer, o.buyerName, o.paid) end
	return out
end
local function isFood(item)
	for _, id in ipairs(E().ITEMS.food) do if id == item then return true end end
	return false
end

-- Everyone served now, in the order they booked.
local function queue()
	local out = {}
	local first
	for _, c in ipairs(DR.Role() and DR.Sorted() or {}) do
		local class, unit = K.ClassOf(c.key)
		local zone, id = zoneOf(unit)
		local e = { key = c.key, name = c.name, class = class, where = zone, map = id, unit = unit, c = c, state = c.state }
		if c.state == "lead" or DR.ClickInvites(c) then
			e.yes, e.no, e.price = function() DR.Invite(c) end, function() DR.Remove(c, "drop") end, DR.Due(c)
			if DR.MustAsk(c.key) then e.where = L["Did not pay last time"] end
		elseif c.state == "arrived" then
			e.right = c.gifted and "" or K.Money(DR.Due(c))
		elseif c.state == "paid" or c.state == "done" then
			e.right = "|A:common-icon-checkmark:16:16|a"
		end
		if c.priority and c.state == "joined" then first = e end
		e.menu = { { L["Summon next"], function() DR.SetPriority(c) end }, { L["Mark as paid"], function() DR.MarkPaid(c) end }, { L["Remove"], function() UI.DropRider(c, "drop") end } }
		out[#out + 1] = e
	end
	if not first then for _, e in ipairs(out) do if e.state == "joined" then first = e break end end end
	local nextUp = P.Next()
	for _, r in ipairs(P.Riders()) do
		local class, unit = K.ClassOf(r.key)
		local _, id = zoneOf(unit)
		local e = { key = r.key, name = r.name, class = class, where = W.PlaceLabel(r.city[2]), map = id, unit = unit, state = r.state, r = r }
		local over = (r.got or 0) - r.price
		if r.state == "asking" then e.yes, e.no, e.price = function() P.Accept(r) end, function() P.Decline(r) end, r.price
		elseif P.Offline(r) then e.right = L["Offline"]
		elseif r.paid then e.right = "|A:common-icon-checkmark:16:16|a"
		elseif r.state == "ingroup" and unit and K.Near(unit) then e.right = K.Money(P.Owed(r)) end
		local away = r.state == "ingroup" and P.Away(r)
		if away then e.where = W.Lf("%s (in %s)", e.where, away) end
		if over > 0 then e.where = "|cffff2020" .. W.Lf("%s too much", K.Money(over)) .. "|r" end
		if r == nextUp then first = e end
		e.menu = { { L["Remove"], function() askRemove(r.name, r.got or 0, function() P.Remove(r, "removed") end) end } }
		if not r.paid then table.insert(e.menu, 1, { L["Mark as paid"], function() P.MarkPaid(r) end }) end
		out[#out + 1] = e
	end
	for _, o in ipairs(E() and E().Offers() or {}) do
		local n = { water = 0, food = 0 }
		for _, r in ipairs(o.rows or {}) do
			local kind = isFood(r.item) and "food" or "water"
			n[kind] = n[kind] + r.stacks
		end
		n.water, n.food = math.max(0, n.water * 20 - (o.water or 0)), math.max(0, n.food * 20 - (o.food or 0)) -- (what is still to hand over)
		local parts = {}
		if n.water > 0 then parts[1] = W.Lf("%d water", n.water) end
		if n.food > 0 then parts[#parts + 1] = W.Lf("%d food", n.food) end
		local info = o.map and type(C_Map) == "table" and call(C_Map.GetMapInfo, o.map)
		parts[#parts + 1] = type(info) == "table" and W.Str(info.name) or nil
		local e = { key = o.buyer, name = o.buyerName, where = table.concat(parts, ", "), map = o.map, state = o.state, order = o, n = n }
		if o.state == "waiting" then e.yes, e.no, e.price = function() E().AcceptOrder(o.id) end, function() E().DeclineOrder(o.id) end, o.fee
		else e.right = K.Money(math.max(0, o.fee - (o.paid or 0))) end
		e.menu = { { L["Remove"], function() askRemove(o.buyerName, o.paid or 0, function() E().CancelOrder(o.id) end) end } }
		out[#out + 1] = e
	end
	owedRows(out)
	if first then first.first = true end
	for _, o in ipairs(J.Owed()) do out[#out + 1] = debt(o) end
	return out, first
end

UI.Queue = queue

-- Pay a clicker: opens the trade; the gold is typed by hand.
local function payClicker(e)
	local _, unit = K.ClassOf(e.key)
	if not K.Near(unit) then return UI.Toast(unit and L["Too far to trade"] or L["Right-click the player, then Trade"], "warn") end
	if not K.Trade(unit) then return end
	UI.Toast(W.Lf("Put in %s", K.Money(e.owed)))
end
UI.PayClicker = payClicker

local function row(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetSize(290, 42)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	K.Plate(r, "mid")
	r.name = K.Text(r, "GameFontHighlight", 12, -7, 162)
	r.where = K.Text(r, "GameFontHighlightSmall", 12, -23, 172, "LEFT", C.quiet)
	r.state = K.Text(r, "GameFontHighlight", nil, nil, 90, "RIGHT")
	r.state:SetPoint("RIGHT", -12, 0)
	local function mark(x, atlas, file, which)
		local b = K.IconButton(r, 26, atlas, file, function()
			local fn = r.item and r.item[which]
			W.Sound("click")
			if fn then fn() end
			UI.Refresh(true)
		end)
		b:SetPoint("RIGHT", x, 0)
		return b
	end
	r.yes = mark(-44, "common-icon-checkmark", "Interface\\RaidFrame\\ReadyCheck-Ready", "yes")
	r.no = mark(-10, "common-icon-redx", "Interface\\RaidFrame\\ReadyCheck-NotReady", "no")
	r.pay = K.Button(r, "", 108, 30, function() payClicker(r.item) end)
	r.pay:SetPoint("RIGHT", -7, 0)
	r:SetScript("OnClick", function(self) K.Menu(self, W.ShowName(self.item.name, "rider", "as"), self.item.menu) end)
	return r
end

local function fill(r, e)
	r.gold:SetShown(e.first == true)
	r.name:SetText(W.ShowName(e.name, "rider", "as"))
	K.Class(r.name, e.class or "")
	r.where:SetText(e.where ~= "" and e.where or e.yes and not e.order and L["Wants a summon"] or "")
	local ask = e.yes ~= nil and e.price ~= nil
	r.name:SetWidth(ask and 140 or 172)
	r.where:SetWidth(ask and 140 or 172)
	r.state:SetPoint("RIGHT", ask and -76 or -12, 0)
	local w = e.first and C.white or C.quiet
	r.where:SetTextColor(w[1], w[2], w[3])
	r.yes:SetShown(e.yes ~= nil)
	r.no:SetShown(e.no ~= nil)
	r.pay:SetShown(e.owed ~= nil)
	if e.owed then r.pay:SetText(e.back and L["Trade"] or L["Pay"] .. "  " .. K.Money(e.owed)) end
	r.state:SetText(ask and K.Money(e.price) or (e.yes or e.owed) and "" or e.right or e.first and L["Next"] or L[STATE[e.state] or "In line"])
	local c = (e.first or e.right or ask) and C.white or C.quiet
	r.state:SetTextColor(c[1], c[2], c[3])
end

-- Clickers still to be paid, as rows of the same list.
debt = function(o)
	return { key = o.key, name = o.name, class = K.ClassOf(o.key), where = W.Plural(o.clicks, "%d click", "%d clicks"), owed = o.owed,
		menu = { { L["Mark as paid"], function() J.Settle(o.key) UI.Refresh(true) end } } }
end
UI.OwedRow = row
UI.FillOwed = function(r, o)
	r.item = debt(o)
	fill(r, r.item)
end

---------------------------------------------------------------------------
-- The Mage's big button: portal, conjure or trade, whichever is next
---------------------------------------------------------------------------

local function spellName(id) return type(C_Spell) == "table" and W.Str(call(C_Spell.GetSpellName, id)) or W.Str((call(rawget(_G, "GetSpellInfo"), id))) end

local function near(o)
	local yards = W.Num(call(E().Distance, o.id))
	return yards == nil or yards < 30
end

local function owes(name, copper) return W.Lf("%s owes %s", W.ShowName(name, "rider"), K.Money(copper)) end

-- What the open trade still lacks: items on my side, then their gold; or the gold I give back. nil: no trade that is for a trip.
local function tradeLine(list)
	local gold, owed, name, order, back
	for _, e in ipairs(list) do
		local sum = e.order and e.order.state == "accepted" and E().TradeSum(e.order.id)
		local deal = P.Deal(e.key)
		if e.back and deal then back = back or { deal, e.owed }
		elseif sum or deal and e.r and e.state ~= "asking" then
			gold, owed, name = sum and sum.gold or deal or gold, (owed or 0) + (sum and E().Owed(e.order) or e.r and P.Owed(e.r) or 0), e.name
			if sum then order = { math.max(0, e.n.water - sum.water), math.max(0, e.n.food - sum.food) } end
		end
	end
	if order and order[1] + order[2] > 0 then return W.Lf("Put in %s", E().ItemsText(order[1], order[2])), order end
	if owed and gold and (owed > 0 or gold > 0) then
		return gold < owed and owes(name, owed - math.max(0, gold)) or gold > owed and W.Lf("%s too much", K.Money(gold - owed)) or L["Press Trade"], order
	end
	if owed and order then return L["Press Trade"], order end
	if back then return -back[1] >= back[2] and L["Press Trade"] or W.Lf("Put in %s", K.Money(back[2] + math.min(0, back[1]))) end
end

-- { text, on, macro, after, short and line = the words for the small bar, line when there is nothing to press, food = it is about food,
--   warn = a word in red }: a paid portal first, then food, then what is waited for
local function mageStep(list)
	local open, forFood = tradeLine(list)
	if open then return { text = open, trade = true, food = forFood ~= nil } end
	local r, held = P.Next(), nil
	if r then
		local wait, spell, away = P.Cooldown(r.city), P.PortalSpell(r.city), P.Away and P.Away(r)
		local free = P.Owing(r.city)
		free = free and owes(free.name, P.Owed(free)) or nil
		if P.Casting and P.Casting() then return { text = W.Lf("Portal: %s", W.PlaceLabel(r.city[2])), warn = free } end
		if away then held = W.Lf("%s is in %s", W.ShowName(r.name, "rider"), away)
		elseif wait > 0 then held = W.Lf("Portal in %s", UI.Clock(wait))
		elseif P.Runes() == 0 then held = L["No Rune of Portals"]
		else return { text = W.Lf("Portal: %s", W.PlaceLabel(r.city[2])), on = spell ~= nil, macro = spell and "/cast " .. spell, warn = free } end
	end
	for _, e in ipairs(list) do
		if e.order and e.order.state == "accepted" then
			local s = E().Stock()
			for _, kind in ipairs({ "water", "food" }) do
				local have = tonumber(s[kind]) or 0
				if have < e.n[kind] then
					local spell = spellName(kind == "water" and 5504 or 587)
					local n = "  " .. W.Lf("%d of %d", have, e.n[kind])
					return { text = (kind == "water" and L["Conjure water"] or L["Conjure food"]) .. n, short = (kind == "water" and L["Water"] or L["Food"]) .. n,
						food = true, on = spell ~= nil, macro = spell and "/cast " .. spell }
				end
			end
			if near(e.order) then return { text = W.Lf("Trade %s", W.ShowName(e.name, "rider")), food = true, on = true, macro = "/target " .. W.Full(e.name), after = function()
				local _, unit = K.ClassOf(e.key)
				if not unit and W.Key(W.UnitName("target") or "") == e.key then unit = "target" end
				if unit then K.Trade(unit) else UI.Toast(L["Right-click the player, then Trade"], "warn") end
			end } end
			if not held then held = W.Lf("Trade %s", W.ShowName(e.name, "rider")) end
		end
	end
	r = P.Unpaid()
	if r and not held then
		local away = P.Away and P.Away(r)
		held = away and W.Lf("%s is in %s", W.ShowName(r.name, "rider"), away) or owes(r.name, P.Owed(r))
	end
	for _, x in ipairs(held and {} or P.Riders()) do
		local left = x.state == "sent" and P.Standing and P.Standing(x.city)
		if left then held = L["Portal open"] .. "  " .. UI.Clock(left) end
	end
	local n = 0
	for _, e in ipairs(list) do if not e.back then n = n + 1 end end
	local foodOnly = not P.IsOpen() and #P.Riders() == 0
	return { text = held or L[foodOnly and "Trade" or "Portal"], line = not held and (n > 0 and W.Lf("%d waiting", n) or L["Nobody waiting"]) or nil, food = foodOnly }
end

function UI.MageButton(parent, w, h)
	local b = K.Big(parent, w, h)
	UI.Secure.Arm(b, function(self) return self.step and self.step.on and self.step.macro or false end, function(self)
		if self.step and self.step.after then self.step.after() end
		UI.Refresh()
	end)
	function b:Load(list)
		self.step = mageStep(list)
		local held = self.step.on and W.InCombat()
		self:Set(held and L["In combat"] or w < 200 and self.step.short or self.step.text, self.step.on and not held or false)
	end
	return b
end

---------------------------------------------------------------------------
-- Open: the screen
---------------------------------------------------------------------------

local function buildLive(f)
	live = CreateFrame("Frame", nil, f)
	live:SetAllPoints()
	live.icon = K.Round(live, 42)
	live.icon:SetPoint("TOPLEFT", 8, -14)
	live.place = K.Text(live, "GameFontNormalLarge", 62, -15, 150)
	live.price = K.Text(live, "GameFontHighlight", 62, -37, 150)
	live.close = K.Button(live, L["Stop"], 84, 32, function()
		if live.mage then return openMage(not mageOpen() and #P.Riders() + #orders() == 0) end
		if live.held then DR.SetPaused(false) return UI.Refresh(true) end
		if DR.Role() == "helper" then DR.LeaveCrew() return UI.Refresh(true) end
		D.SetOnline(false)
	end)
	live.close:SetPoint("TOPRIGHT", -4, -18)
	K.Divider(live, 4, -68, 300)
	live.short = K.List(live, 4, -84, 300, 276, 46, row, fill)
	live.long = K.List(live, 4, -84, 300, 368, 46, row, fill)
	live.crewLabel = K.Text(live, "GameFontNormal", 10, -374, 120)
	live.crewLabel:SetText(L["Clickers"])
	live.cut = K.Text(live, "GameFontHighlight", nil, nil, 150, "RIGHT")
	live.cut:SetPoint("TOPRIGHT", -14, -374)
	live.call = K.Button(live, "", 150, 28, function()
		if J.Calling() then
			J.StopCall()
		else
			local ok, why = J.Call()
			if ok == false then UI.Toast(L[why == "lead" and "Only the leader can invite" or why == "combat" and "In combat" or "Can't start now"], "warn") end
		end
		UI.Refresh(true)
	end)
	live.call:SetPoint("TOPRIGHT", -10, -366)
	live.crew = crewRow(live, 4, -400)
	live.portal = UI.MageButton(live, 300, 40)
	live.portal:SetPoint("BOTTOM", 0, 8)
	Mod.rows = live.long.rows
	live.now = K.Text(live, "GameFontNormalHuge", nil, nil, 290, "CENTER")
	live.now:SetPoint("BOTTOM", 0, 18)
	-- the engine's own secure button lies over this place
	slot = CreateFrame("Frame", nil, live)
	slot:SetSize(300, 40)
	slot:SetPoint("BOTTOM", 0, 8)
end

-- Why no rider comes right now, in red: a clicker walked off, no Soul Shards, away.
function UI.DrivePause()
	local why = not DR.IsPaused() and not DR.Roam() and DR.AutoPauseReason()
	if not why then return nil end
	local need = why == "crew" and math.max(1, DR.CREW_NEED - DR.CrewHere())
	return "|cffff2020" .. (need and W.Plural(need, "Need %d clicker", "Need %d clickers") or DR.AutoPauseLine() or L["Paused"]) .. "|r"
end

-- What this character is doing for others right now, for the strip: "mage", "lock" or nil.
function UI.DriveView()
	if mageOpen() or #P.Riders() > 0 or #orders() > 0 or P.IsMage() and #owedRows({}) > 0 then return "mage" end
	if DR.Active() and (DR.IsOpen() or DR.Role() == "helper" or DR.UnfinishedCount() > 0) then return "lock" end
end

-- Why no portal is booked right now, in red: no rune, away.
function UI.MagePause()
	local why = P.IsOpen() and P.Paused and P.Paused() or not P.IsOpen() and E() and E().Delivering() and E().PauseReason and E().PauseReason() and "away"
	return why and "|cffff2020" .. (why == "rune" and L["No Rune of Portals"] or why == "group" and L["In a group"] or L["Paused: AFK"]) .. "|r" or nil, why
end

-- The two lines above the list: what I sell, and for how much. Both trades: a line each. warn: a word in red in place of the second.
-- Then: food only, for now.
local function mageLines(warn)
	local names = {}
	for _, c in ipairs(P.IsOpen() and P.Cities() or {}) do names[#names + 1] = W.PlaceLabel(c[2]) end
	local portals = #names > 1 and L["Portals"] or names[1]
	local food = E() and E().Delivering() and L["Food and water"]
	local text, why = UI.MagePause()
	text = text or warn and "|cffff2020" .. warn .. "|r"
	if not mageOpen() then return P.Cities()[1] and L["Portals"] or L["Food and water"], text or L["Closed"], not P.Cities()[1] end
	if not (portals and food) then return portals or L["Food and water"], text or K.Money(portals and P.Price() or E() and E().Fee() or 0), not portals end
	if why then return why == "away" and food or food .. "  " .. K.Money(E().Fee()), text, true end -- (food goes on)
	return portals .. "  " .. K.Money(P.Price()), text or food .. "  " .. K.Money(E().Fee()), false
end

-- my own offer on the map, as riders see it
function UI.SpotPin(at)
	return { x = at[1], y = at[2], name = DR.Dest(), label = W.PlaceLabel(DR.Dest()) .. "  " .. K.Money(DR.char().price), n = 1, named = true, lit = true }
end

function UI.MageIcon(food)
	local c = not food and P.Cities()[1]
	return c and UI.OfferIcon("portal", c[2]) or K.ItemIcon(8079, "Interface\\Icons\\INV_Drink_18")
end

local function drawLive(kind)
	local list, first = queue()
	live.mage = kind == "mage"
	local helper = not live.mage and DR.Role() == "helper"
	if live.mage then
		live.portal:Load(list)
		local title, line, food = mageLines(live.portal.step.warn)
		live.icon.tex:SetTexture(UI.MageIcon(food))
		K.Title(live.place, title)
		live.price:SetText(line)
	else
		live.icon.tex:SetTexture(UI.OfferIcon("summon"))
		K.Title(live.place, helper and W.ShowName(DR.char().captain, "driver", "full") or W.PlaceLabel(DR.Dest()))
		live.price:SetText(DR.IsPaused() and L["Paused"] or UI.DrivePause() or helper and L["Clicker"] or K.Money(DR.EffectivePrice and DR.EffectivePrice() or DR.char().price))
	end
	live.held = not live.mage and not helper and DR.IsPaused()
	live.close:SetText(live.held and L["Resume"] or helper and L["Leave"] or live.mage and not mageOpen() and #P.Riders() + #orders() == 0 and L["Start"] or L["Stop"])
	live.short:SetShown(not live.mage)
	live.long:SetShown(live.mage)
	live.short.bar:SetShown(not live.mage)
	live.long.bar:SetShown(live.mage)
	local box = live.mage and live.long or live.short
	box:Set(list, L["Nobody waiting"])
	for _, f in ipairs({ live.crewLabel, live.cut, live.crew, live.call }) do f:SetShown(not live.mage) end
	live.portal:SetShown(live.mage)
	slot:SetShown(not live.mage)
	local now, tint = nil, nil
	if helper then now, tint = UI.ClickerNow() end
	live.now:SetText(now or "")
	if tint then live.now:SetTextColor(tint[1], tint[2], tint[3]) end
	if not live.mage then
		live.crew:Load()
		local mine = 0 -- (a clicker's own share)
		if helper then for _, r in ipairs(call(DR.Cut) or {}) do if r.key == W.myKey then mine = r.share or 0 end end end
		local calling, can = J.Calling(), J.CanCall()
		live.call:SetShown(calling ~= nil or can == true)
		live.call:SetText(calling and L["Stop hiring"] or L["Hire"] .. "  " .. K.Money(J.Pay()))
		live.cut:SetText(not (calling or can) and mine > 0 and K.Money(mine) or "")
		live.crewLabel:SetText(calling and W.Lf("%d of %d clickers", #(calling.yes or {}), calling.need) or L["Clickers"])
	end
	-- the map: everyone's line to me
	local me = UI.Map.MeXY()
	local pins, lines = {}, {}
	for _, e in ipairs(list) do
		local at = UI.Map.ZoneXY(e.map)
		if at and me then
			pins[#pins + 1] = { x = at[1], y = at[2], class = e.class or "PRIEST", label = W.ShowName(e.name, "rider", "as"), count = e.where }
			lines[#lines + 1] = { at, me, e.first == true }
		end
	end
	local spot = #list == 0 and not live.mage and not helper and UI.Map.PlaceXY(DR.Dest())
	if spot then pins[1] = UI.SpotPin(spot) end
	UI.Map.Draw({ me = me, pins = pins, lines = lines })
end

local function dock()
	if DR.Button and DR.Button.Dock then DR.Button.Dock(UI.IsShown() and UI.state.tab == "Drive" and live and live:IsShown() and not live.mage and DR.Role() ~= "helper" and slot or UI.StripSlot and UI.StripSlot() or nil) end
end
Mod.dock = dock

UI.Screen("Drive", {
	build = function(f)
		seg = K.Segments(f, 4, -4, 300, { P.IsMage() and L["Mage"] or L["Warlock"], L["Clicker"] }, function(i)
			clicker = i == 2
			UI.Refresh(true)
		end)
		buildLock(f)
		buildMage(f)
		buildClick(f)
		buildLive(f)
		callPanel = UI.CallPanel(f)
		Mod.lock, Mod.mage, Mod.click, Mod.live = lock, mage, click, live
		lock:Hide()
		mage:Hide()
		click:Hide()
		live:Hide()
	end,
	refresh = function()
		local kind = UI.DriveView()
		local job = J.My()
		if job and not job.ended then kind, clicker = nil, true end
		if job and job.ended then job = nil end
		local called = UI.CallWork() ~= nil
		if called then kind = nil end
		callPanel:Set(called)
		local isMage = P.IsMage() and not DR.InCrew()
		local sells = isMage or DR.IsWarlock() or DR.InCrew()
		local asClicker = kind == nil and (clicker or not sells)
		seg:SetShown(kind == nil and job == nil and not called)
		click.job:SetPoint("TOPLEFT")
		seg:Set((clicker or not sells) and 2 or 1)
		for _, b in ipairs(seg.b) do b:SetShown(sells) end
		click.set:SetPoint("TOPLEFT", 0, sells and 0 or 52)
		live:SetShown(kind ~= nil)
		click:SetShown(asClicker and not called)
		lock:SetShown(kind == nil and not asClicker and not isMage and not called)
		mage:SetShown(kind == nil and not asClicker and isMage and not called)
		if kind then
			drawLive(kind)
		elseif called then
			UI.Map.Draw({ me = UI.Map.MeXY() })
		else
			local me = UI.Map.MeXY()
			if asClicker then loadClick() elseif isMage then loadMage() else loadLock() end
			local pins = lock:IsShown() and UI.WantPins() or {}
			local spot = lock:IsShown() and UI.Map.PlaceXY(DR.Dest())
			for _, p in ipairs(pins) do if W.SamePlace(p.name, DR.Dest()) then spot = nil end end -- (one name a place: the request's)
			if spot then -- (what riders will see)
				pins[#pins + 1] = UI.SpotPin(spot)
			end
			UI.Map.Draw({ me = me, pins = pins })
		end
		if Mod.was ~= kind then
			Mod.was = kind
			dock()
		end
	end,
	show = function()
		Mod.was = false
		UI.Map.onPinClick = function(pin) -- a request on the map: its place and price are taken over
			if not pin.want then return end
			W.Sound("click")
			DR.SetDest(pin.want.place)
			DR.SetPrice(pin.want.low)
			UI.Refresh(true)
		end
	end,
	hide = function() W.After(0, dock) end,
	fresh = function() clicker = W.Jobs.On() == true end,
})

---------------------------------------------------------------------------
-- What the engine has to say
---------------------------------------------------------------------------

-- A friend in the group beside the Warlock is a clicker without a question, for as long as they are in one group.
local function idle()
	return not DR.IsOpen() and not DR.InCrew() and not J.On() and not (J.My() and not J.My().ended) and not mageOpen() and not W.Call.State() and not W.Call.Job()
end
W.Listen("DRIVE_OFFER", function(name, service)
	if type(name) ~= "string" then return end
	local _, unit = K.ClassOf(W.Key(name))
	if unit and service ~= "raid" and W.Beside(unit) and idle() then
		W.Char().helps = W.Key(name)
		return DR.AnswerOffer(name, true)
	end
	UI.Card({ id = "crew" .. name, class = "WARLOCK", title = W.ShowName(name, "driver", "full"), titleClass = "WARLOCK", sub = L["Wants you as a clicker"], buttons = {
		{ L["Accept"], function() DR.AnswerOffer(name, true) end },
		{ L["Decline"], function() DR.AnswerOffer(name, false) end },
	} })
	W.Sound("ping")
end)
W.OnLogin(function()
	local out = nil
	W.Every(2, function()
		local key = W.Char().helps
		if not key then return end
		if DR.CaptainKey() ~= key or DR.IsCaptain() then W.Char().helps, out = nil, nil return end
		out = not W.InGroupWith(key) and (out or W.Now()) or nil
		if out and W.Now() - out > 15 then
			W.Char().helps, out = nil, nil
			DR.LeaveCrew()
			UI.Refresh()
		end
	end)
end)
W.Listen("DRIVE_ALERT", function(text, kind)
	if type(text) ~= "string" then return end
	if kind == "portal" then W.Sound("found") end
	UI.Toast(text, kind)
end)
W.Listen("DRIVE_CREW", function()
	if not DR.IsCaptain() then return end
	for _, m in ipairs(DR.Crew()) do
		local o = m.key and DR.offers[m.key]
		if o and o.state == "no" then
			DR.offers[m.key] = nil
			UI.CrewLeft(m.key, true)
			DR.RemoveCrew(m.name)
			return UI.Refresh()
		end
	end
	UI.Refresh()
end)
W.Listen("DRIVE_REMOVED", function(c, why)
	if why == "full" and type(c) == "table" then UI.Toast(L["Group full"], "warn") end
	if why == "moved" and type(c) == "table" then UI.Toast(W.Lf("You moved. %s is off the list.", W.ShowName(c.name, "rider", "as")), "warn") end
end)
-- a rider who came by themselves is heard
W.OnLogin(function()
	local had = {}
	W.Every(1, function()
		local now, fresh = {}, false
		for key, c in pairs(DR.customers) do
			local on = c.state == "queued" or c.state == "invited" or c.state == "joined"
			now[key] = on or had[key]
			fresh = fresh or on and not had[key]
		end
		had = now
		if fresh and DR.IsOpen() and DR.IsCaptain() then W.Sound("ping") end
	end)
end)
W.Listen("DRIVE_BLOCKED", function(name) if type(name) == "string" then UI.Toast(W.Lf("%s is blocked", W.ShowName(name, "rider", "as")), "warn") end end)
W.Listen("PORTS", function(what, r)
	if what == "riders" then UI.Strip() end
	local text = what == "again" and "%s asks again" or what == "missed" and "%s missed the portal" or what == "left" and "%s paid and left" or what == "late" and "%s did not pay"
	if text then
		W.Sound("ping")
		UI.Toast(W.Lf(text, W.ShowName(r.name, "rider")), "warn")
	end
end)

-- Few runes left (Settings: Low rune warning): said once a count, while portals are on.
local runesWere
W.On("BAG_UPDATE_DELAYED", function()
	if not (P.IsMage and P.IsMage()) then return end
	local n, was = P.Runes(), runesWere
	runesWere = n
	if P.IsOpen() and was and n < was and n <= (tonumber(DR.Opt("lowShards")) or 3) then
		UI.Toast(n == 0 and L["No Rune of Portals"] or W.Plural(n, "%d Rune of Portals left", "%d Runes of Portals left"), "warn")
	end
end)

-- The buyer accepted a trade with too little gold in it, or too much: said before I accept. Too much: again when it went through.
local short
W.Listen("EATS", function(what, id)
	local over = what == "delivered" and E().Order(id)
	if over and over.role == "mage" and (over.paid or 0) > over.fee then UI.Toast(W.Lf("%s paid %s too much", W.ShowName(over.buyerName, "rider"), K.Money(over.paid - over.fee)), "warn") end
	if what ~= "trade" then return end
	for _, o in ipairs(orders()) do
		local sum = o.state == "accepted" and E().TradeSum and E().TradeSum(o.id)
		if sum then
			local owed = E().Owed(o)
			for _, r in ipairs(P.Riders()) do if r.key == o.buyer and r.state ~= "asking" then owed = owed + P.Owed(r) end end
			local gold = sum.theirs and sum.gold or owed
			local text = gold < owed and owes(o.buyerName, owed - math.max(0, gold)) or gold > owed and W.Lf("%s too much", K.Money(gold - owed)) or nil
			if text and text ~= short then
				W.Sound("alert")
				UI.Toast(text, "warn")
			end
			short = text
		end
	end
	UI.Strip()
end)

-- A /reload keeps the food orders and that food is on sale, for ten minutes (Net.Ports does the same for portals).
W.On("PLAYER_LOGOUT", function()
	local list = E() and E().Dump and E().Dump() or {}
	local on = E() and E().Delivering() == true
	W.Char().foodSave = (on or #list > 0) and { at = time(), on = on, list = list } or nil
end)
W.OnLogin(function()
	local s = W.Char().foodSave
	W.Char().foodSave = nil
	if type(s) ~= "table" or type(s.at) ~= "number" or time() < s.at or time() - s.at > 600 or not (E() and E().Load and E().IsOn()) then return end
	W.Safe("food saved", E().Load, s.list, time() - s.at)
	if s.on and sellsFood() then W.After(1, function() E().SignUp() E().SetDelivering(true) end) end
end)

-- "Accept riders automatically" is for food too, from my own zone: who is elsewhere asks. Each order is tried once.
local tried = {}
W.Listen("EATS", function()
	if DR.Opt("autoAccept") == false then return end
	for _, o in ipairs(orders()) do
		if o.state == "waiting" and not tried[o.id] and o.map ~= nil and o.map == W.MyPosition() then
			tried[o.id] = true
			W.After(0.5, function() E().AcceptOrder(o.id) end)
		end
	end
end)
