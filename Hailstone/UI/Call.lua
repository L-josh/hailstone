-- Module: UI.Call
-- Purpose: "Call a Warlock", on the Ride tab while in a group: who is missing and what is paid, then the Warlocks found,
--   then the steps once one has joined. And the card a Warlock near gets.
-- API: UI.CanCall(), UI.CancelCall(), UI.CallPanel(side) -> panel with panel:Set(on), UI.CallJourney(), UI.CallWork(), UI.CallButton(parent, w, h), UI.CallLine()

local _, W = ...
W.Module("UI.Call", { "UI.Kit", "UI.Map", "UI.Secure", "UI.Progress" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local call = W.Call

local open -- the form is up
function UI.OpenCall(on)
	open = on
	UI.Refresh(true)
end
function UI.CallOpen() return call.State() ~= nil or call.Job() ~= nil or open and W.InGroup() and true or false end
function UI.CanCall() return call.Job() ~= nil or call.State() ~= nil or W.InGroup() and call.Leads() and not W.RideActive() and not W.Ports.Active() and not UI.DriveView() or false end

local NOT = { lead = "Only the leader can invite", combat = "In combat" }
local function invite(w)
	local ok, why = call.Invite(w)
	if not ok and NOT[why or ""] then UI.Toast(L[NOT[why]], "warn") end
end
local function inviteWord() return call.MakesRaid() and L["Raid invite"] or L["Invite"] end
-- what a Warlock without Hailstone wrote back: their price, or their words
local function answer(w) return w.ask and K.Money(w.ask) or w.words or L["Replied"] end

-- Cancel: asked once more when somebody was summoned and is not paid for.
function UI.CancelCall()
	local function yes()
		if call.State() then call.Stop() end
		UI.OpenCall(nil)
	end
	local owes = call.Owes()
	if owes <= 0 or type(StaticPopupDialogs) ~= "table" then return yes() end
	StaticPopupDialogs.HAILSTONE_OWE = {
		text = W.Lf("You owe %s. Cancel anyway?", W.Money(owes)),
		button1 = L["Cancel"], button2 = L["Back"],
		OnAccept = function() W.Safe("cancel", yes) end,
		timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
	}
	StaticPopup_Show("HAILSTONE_OWE")
end

-- "Cam", "Cam, Lu"; more of them are only counted
local function names(list, one, many)
	local out = {}
	for i, m in ipairs(list) do out[i] = W.ShowName(m.name, "player") end
	local all = table.concat(out, ", ")
	return #out > 1 and #all > 14 and W.Lf(many, #out) or W.Lf(one, all) -- (what the line has room for)
end

---------------------------------------------------------------------------
-- Before: who is missing, what is paid
---------------------------------------------------------------------------

local function memberRow(parent)
	local r
	r = K.Check(parent, 0, 0, "", function() return r.item and r.item.on end, function() call.Toggle(r.item.key) end)
	r:SetSize(280, 28)
	r:SetScript("OnEnter", nil)
	r:SetScript("OnLeave", nil)
	return r
end

local function before(f)
	local p = CreateFrame("Frame", nil, f)
	p:SetAllPoints()
	K.Text(p, "GameFontNormal", 10, -86, 240):SetText(L["Missing"])
	p.list = K.List(p, 6, -108, 284, 160, 32, memberRow, function(r, m)
		r:Load()
		r.label:SetText(W.ShowName(m.name, "player", "as") .. (m.offline and "   |cff808080" .. L["Offline"] .. "|r" or ""))
		K.Class(r.label, m.class)
	end)
	local label = K.Text(p, "GameFontNormal", 10, -286, 100)
	label:SetText(L["Total price"])
	p.price = K.MoneyBox(p, 4, -304, call.Price, call.SetPrice)
	p.go = K.Big(p, 300, 40, function()
		p.price.gold:ClearFocus()
		p.price.silver:ClearFocus()
		if call.Start() then W.Sound("click") end
		UI.Refresh(true)
	end)
	p.go:SetPoint("BOTTOM", 0, 8)
	function p:Fill()
		local missing = call.Missing()
		self.list:Set(missing, L["Everyone is here"])
		local y = -126 - 32 * math.max(1, math.min(5, #missing))
		label:SetPoint("TOPLEFT", 10, y)
		self.price:SetPoint("TOPLEFT", 4, y - 18)
		self.price:Load()
		local why = call.Why()
		self.go:Set(why == "clickers" and L["Need 1 clicker"] or why == "lead" and L["Only the leader can invite"] or why == "combat" and L["In combat"] or why == "missing" and #missing > 0 and L["Pick who is missing"] or L["Call"], why == nil)
	end
	return p
end

---------------------------------------------------------------------------
-- During: the Warlocks found
---------------------------------------------------------------------------

local function warlockRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(300, 52)
	K.Plate(r)
	r.name = K.Text(r, "GameFontNormal", 14, -11, 160)
	r.sub = K.Text(r, "GameFontHighlightSmall", 14, -29, 160, nil, C.quiet)
	r.act = K.Button(r, "", 108, 32)
	r.act:SetPoint("RIGHT", -10, 0)
	UI.Secure.Arm(r.act, function()
		local w = r.item
		if w.no then return false end
		if w.yes or w.said then return nil end
		return call.WhisperMacro(w) or false
	end, function(_, sent)
		local w = r.item
		if w.yes or w.said then
			invite(w)
		elseif sent then
			call.Whispered(w)
		end
		UI.Refresh(true)
	end)
	return r
end

local function fillWarlock(r, w)
	r.name:SetText(W.ShowName(w.name, "player", "as"))
	K.Class(r.name, "WARLOCK")
	local c = w.yes and C.green or w.ask and not w.no and C.white or C.quiet
	r.sub:SetText(w.yes and L["Will summon"] or w.no and L["Said no"] or w.said and answer(w) or w.level and w.area and w.level .. "  " .. w.area or "")
	r.sub:SetTextColor(c[1], c[2], c[3])
	local invited = w.invitedAt and W.Now() - w.invitedAt < 30
	local can = w.yes or w.said
	r.act:SetShown(not w.no or w.yes == true)
	r.act:SetText(can and (invited and L["Invited"] or inviteWord()) or w.asked and L["Whispered"] or L["Whisper"])
	r.act:SetEnabled(can and not invited or not can and not w.asked)
end

-- "Looking for a Warlock  8:20", or what came of it
function UI.CallLine()
	local left = call.Left()
	return call.State().over and L["No Warlock came"] or left > 0 and L["Looking for a Warlock"] .. "  " .. UI.Clock(math.ceil(left)) or ""
end

local function during(f)
	local p = CreateFrame("Frame", nil, f)
	p:SetAllPoints()
	p.list = K.List(p, 4, -84, 300, 292, 58, warlockRow, fillWarlock)
	p.note = K.Text(p, "GameFontHighlightLarge", nil, nil, 280, "CENTER", C.quiet)
	p.again = K.Big(p, 300, 40, function()
		call.Again()
		UI.Refresh(true)
	end)
	p.again:SetPoint("BOTTOM", 0, 54)
	p.again:Set(L["Call again"], true)
	p.search = K.Big(p, 300, 40, function()
		call.Search()
		UI.Refresh(true)
	end)
	p.search:SetPoint("BOTTOM", 0, 8)
	function p:Fill()
		local s = call.State()
		local rows = call.List()
		self.list:Set(rows, s.whoOpen and L["Searching"] or s.searched and W.Lf("No Warlocks in %s", s.searched) or "")
		self.note:SetText(UI.CallLine())
		self.note:SetPoint("BOTTOM", 0, s.over and 104 or 62)
		self.again:SetShown(s.over == true)
		local zone, wait, soon = call.NextSearch()
		self.search:SetShown(#s.zones > 0)
		local word = s.failed and L["Try again"] or W.Lf("Search %s", zone or soon or "")
		self.search:Set(zone and word or word .. "  " .. UI.Clock(math.ceil(wait or 0)), zone ~= nil)
	end
	return p
end

---------------------------------------------------------------------------
-- The Warlock who said yes: whom to summon
---------------------------------------------------------------------------

local function work(f)
	local p = CreateFrame("Frame", nil, f)
	p:SetAllPoints()
	p.list = K.List(p, 4, -84, 300, 400, 52, function(parent)
		local r = CreateFrame("Frame", nil, parent)
		r:SetSize(300, 46)
		K.Plate(r)
		r.name = K.Text(r, "GameFontNormal", nil, nil, 170)
		r.name:SetPoint("LEFT", 14, 0)
		r.act = K.Button(r, L["Summon"], 96, 32)
		r.act:SetPoint("RIGHT", -10, 0)
		UI.Secure.Arm(r.act, function() return call.SummonMacro(r.item) end, function() end)
		return r
	end, function(r, m)
		r.name:SetText(W.ShowName(m.name, "player", "as"))
		K.Class(r.name, m.class)
		local sent = call.Summoned(m)
		r.act:SetText(m.offline and L["Offline"] or sent and L["Summoned"] or L["Summon"])
		r.act:SetEnabled(not sent and not m.offline and not W.InCombat() and not call.Casting())
	end)
	function p:Fill(inIt)
		local off = call.Job().off
		self.list:Set(inIt and not off and call.Missing() or {}, off and L["The group cancelled"] or inIt and L["Everyone is here"] or L["Waiting for an invite"])
	end
	return p
end

-- The Warlock's job: the call, whether I am in the group, a line for it, paid, what it brings.
function UI.CallWork()
	local c, inIt = call.Job()
	if not c then return nil end
	if not inIt then return c, false, K.Money(c.price), false, c.price end
	local due, wait, here = call.JobDue(c)
	local got = c.got or 0
	local paid = got > 0 and got >= due
	return c, true, paid and L["Paid"] .. "  " .. K.Money(got) or wait == 0 and due > 0 and L["Not paid"] .. "  " .. K.Money(due - got) or wait == 0 and L["Everyone is here"]
		or W.Lf("%d missing", wait) .. "  " .. K.Money(due), paid, due
end
-- All here and paid: the job's id and what ends it, or nil.
function UI.CallPaid()
	local c, inIt, _, paid = UI.CallWork()
	if not (c and inIt and paid) or select(2, call.JobDue(c)) > 0 then return nil end
	return c.id or c, function() call.EndJob() UI.OpenCall(nil) end
end
-- The Summon button on the bar.
function UI.CallButton(parent, w, h)
	local b = K.Button(parent, "", w, h)
	UI.Secure.Arm(b, function(self) return self.m and call.SummonMacro(self.m) or false end, function() UI.Refresh() end)
	function b:Load(inIt)
		self.m = inIt and call.NextSummon() or nil
		self:SetShown(self.m ~= nil)
		if not self.m then return end
		self:SetText(W.Lf("Summon %s", W.ShowName(self.m.name, "player")))
		self:SetEnabled(not W.InCombat() and not call.Casting())
	end
	return b
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

function UI.CallPanel(f)
	local p = CreateFrame("Frame", nil, f)
	p:SetAllPoints()
	local icon = K.Round(p, 42)
	icon:SetPoint("TOPLEFT", 8, -14)
	icon.tex:SetTexture(UI.OfferIcon("summon"))
	p.title = K.Text(p, "GameFontNormalLarge", 62, -15, 140)
	p.sub = K.Text(p, "GameFontHighlight", 62, -37, 148)
	p.stop = K.Button(p, L["Cancel"], 84, 32, function()
		if call.State() then return UI.CancelCall() end
		if call.Job() then call.EndJob() end
		UI.OpenCall(nil)
	end)
	p.stop:SetPoint("TOPRIGHT", -4, -18)
	p.back = UI.BackHead(p, -35, function() UI.OpenCall(nil) end)
	-- the form has the arrow, the rest the place and Cancel
	local function form(on)
		p.back:SetShown(on)
		icon:SetShown(not on)
		p.title:SetShown(not on)
		p.sub:SetShown(not on)
		p.stop:SetShown(not on)
	end
	K.Divider(p, 4, -68, 300)
	local a, b, d = before(p), during(p), work(p)
	p.before, p.during = a, b
	function p:Set(on)
		self:SetShown(on)
		if not on then return end
		local s = call.State()
		local c, inIt, line = nil, nil, nil
		if not s then c, inIt, line = UI.CallWork() end
		form(not s and not c)
		K.Title(p.back.text, W.Lf("Summon to %s", W.PlaceLabel(call.Place() or "")))
		K.Title(self.title, W.PlaceLabel(s and s.place or c and c.place or call.Place() or ""))
		self.sub:SetText(s and names(call.Missing(), "%s missing", "%d missing") .. "  " .. K.Money(s.price) or line or "")
		self.stop:SetText(c and inIt and L["Done"] or L["Cancel"])
		a:SetShown(not s and not c)
		b:SetShown(s ~= nil)
		d:SetShown(c ~= nil);
		(s and b or c and d or a):Fill(inIt)
	end
	p:Hide()
	return p
end

---------------------------------------------------------------------------
-- Once a Warlock has joined
---------------------------------------------------------------------------

function UI.CallJourney()
	local s = call.State()
	local r = s and (call.Warlock() or call.Paid())
	if not r then return nil end
	local missing = call.Missing()
	local due, wait = call.Due()
	local left = due - (r.paid or 0)
	local none = due == 0 and s.price > 0 and not r.paid -- (nobody was summoned: nothing to pay)
	local j = { id = s.id, icon = UI.OfferIcon("summon"), place = s.place, who = r.name, key = r.key, class = "WARLOCK", price = due,
		steps = { L["In group"], L["Warlock here"], L["Summon"], L["Pay"] }, at = (wait == 0 or left <= 0) and 4 or r.near and 3 or 1,
		scene = { me = UI.Map.MeXY(), pins = {} } }
	local gone, away = {}, {}
	for _, m in ipairs(missing) do table.insert(m.offline and gone or away, m) end
	local asleep = #gone > 0 and names(gone, "%s offline", "%d offline") or nil
	if left > 0 then
		if wait > 0 then
			if j.at == 3 then j.detail = call.Portal() and W.LC("ritual", "Click the portal") or #away > 0 and names(away, "%s missing", "%d missing") or asleep end
			if j.detail == W.LC("ritual", "Click the portal") then j.colour = C.green end
		else
			UI.PayStep(j, r.key, left)
			if asleep and (not j.colour or j.colour == C.quiet) then j.detail = asleep end -- (the sum on the button is without them)
			j.need = true
		end
		j.cancel = UI.CancelCall
	elseif call.BackToParty() then
		j.act = { text = L["Convert to party"], on = not W.InCombat(), run = function() call.BackToParty(true) UI.Refresh(true) end }
	else
		j.act = { text = L["Done"], on = true, run = function() call.Stop() UI.Refresh(true) end }
		j.paid = wait == 0 and not none
	end
	if none then j.detail = L["Nothing to pay"]
	elseif left <= 0 then j.detail, j.colour, j.right = L["Paid"], C.green, "|A:common-icon-checkmark:16:16|a" end
	return j
end

---------------------------------------------------------------------------
-- What comes in
---------------------------------------------------------------------------

local function answered(what)
	local s = call.State()
	W.Sound("found")
	if UI.InView() and UI.state.tab == "Ride" then return end
	for _, r in ipairs(call.List()) do
		local now = r.yes and "yes" or r.said and not r.no and "said" .. (r.ask or "")
		if now and r.told ~= now then
			r.told = now
			UI.Card({ id = (r.yes and "yes" or "said") .. r.key, class = "WARLOCK", title = W.ShowName(r.name, "player", "as"), titleClass = "WARLOCK", sub = r.yes and L["Will summon"] or answer(r),
				alive = function() return call.State() == s and not call.Warlock() and not r.no and not r.invitedAt and (r.yes or r.said) and not (UI.InView() and UI.state.tab == "Ride") and true or false end, buttons = {
				{ inviteWord(), function() invite(r) end }, { L["Not now"] } } })
		end
	end
end
W.Listen("CALL", function(what)
	local s = call.State()
	if what == "yes" or what == "said" then return answered(what) end
	if what == "portal" and call.Portal() then
		W.Sound("found")
		UI.Toast(W.LC("ritual", "Click the portal"))
	elseif what == "over" and s then
		W.Sound("alert")
		if UI.InView() and UI.state.tab == "Ride" then return end
		UI.Card({ id = "nocall", title = W.PlaceLabel(s.place), sub = L["No Warlock came"], alive = function() return call.State() == s and s.over == true and not (UI.InView() and UI.state.tab == "Ride") end,
			buttons = { { L["Call again"], call.Again }, { L["Close"], call.Stop } } })
	end
end)
-- The Warlock who said yes and is not needed any more.
W.Listen("CALL_GONE", function(c, taken)
	if c.answer then
		W.Sound("alert")
		UI.Toast(taken and L["Another Warlock was first"] or L["The group cancelled"], "warn")
	end
	UI.Refresh()
end)

W.Listen("CALL_LATE", function()
	W.Sound("alert")
	UI.Toast(L["No invite came"], "warn")
	UI.Refresh()
end)

-- The Warlock's card: only while nothing else is going on for them.
W.Listen("CALL_HEARD", function(c)
	if not UI.MayOpen() then return end
	W.Sound("ping")
	UI.Card({ id = "call" .. tostring(c.key or c.name), icon = UI.OfferIcon("summon"), title = W.PlaceLabel(c.place), sub = W.Plural(c.n, "Summon %d player", "Summon %d players"), right = K.Money(c.price),
		untilAt = W.Now() + 60, alive = function() return not c.gone and not W.InGroup() end, buttons = {
		{ L["Accept"], function() call.Answer(c, true) end }, { L["Decline"], function() call.Answer(c, false) end } } })
end)
