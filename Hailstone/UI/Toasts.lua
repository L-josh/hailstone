-- Module: UI.Toasts
-- Purpose: Short words from the addon. A plain one is the game's own line in the middle of the screen; one that asks
--   something is a card with its buttons, up to four below each other.
--   note = true: no buttons and no clock, a click puts it away
-- API: UI.Toast(text, kind, onClick, sticky, buttons), UI.Card(card), UI.ToastShowing, UI.MayOpen, UI.WhenMayOpen
--   card: { id, class or icon, title, titleClass, sub, subClass, right, untilAt (W.Now time), buttons = { { text, fn }, { text, fn } }, alive() }

local _, W = ...
W.Module("UI.Toasts", { "UI.Kit" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local MOST = 4
local boxes, waiting = {}, {}
local nextOne

local function close(box)
	box.card = nil
	box:Hide()
	nextOne()
end

-- Cards come down from the top of the screen; over the open window they lie on its map, clear of its tabs and buttons.
local function place(i, box)
	local area = UI.IsShown and UI.IsShown() and UI.Map and UI.Map.area
	box:ClearAllPoints()
	if area then box:SetPoint("TOP", area, 0, -14 - (i - 1) * 126) else box:SetPoint("TOP", UIParent, 0, -160 - (i - 1) * 130) end
end
function UI.PlaceCards()
	for i, box in pairs(boxes) do place(i, box) end
	if W.db and W.db.onlyWhenOpened and not UI.IsShown() then -- (the window was shut: its cards wait for the next time)
		for _, box in pairs(boxes) do
			local t = box.card
			if t and not t.always then
				box.card = nil
				box:Hide()
				table.insert(waiting, 1, t)
			end
		end
	end
	nextOne()
end

local function build(i)
	local box = CreateFrame("Frame", "HailstoneAsk" .. (i > 1 and i or ""), UIParent)
	box:SetSize(360, 122)
	box:SetFrameStrata("DIALOG")
	box:EnableMouse(true)
	K.Panel(box)
	box.icon = K.Round(box, 42)
	box.icon:SetPoint("TOPLEFT", 16, -16)
	box.title = K.Text(box, "GameFontNormalLarge", 72, -18)
	box.sub = K.Text(box, "GameFontHighlight", 72, -40, 200)
	box.right = K.Text(box, "GameFontHighlightLarge", nil, nil, nil, "RIGHT")
	box.right:SetPoint("TOPRIGHT", -18, -18)
	box.clock = K.Text(box, "GameFontHighlightSmall", nil, nil, 60, "RIGHT", C.quiet)
	box.clock:SetPoint("TOPRIGHT", -18, -42)
	box.text = K.Text(box, "GameFontNormal", nil, nil, 320, "CENTER")
	box.text:SetPoint("TOP", 0, -20)
	box.text:SetWordWrap(true)
	box.buttons = {}
	for n = 1, 2 do
		box.buttons[n] = K.Button(box, "", 160, 34, function(self)
			local fn = self.fn
			close(box)
			if fn then W.Safe("toast", fn) end
		end)
	end
	box.buttons[1]:SetPoint("BOTTOMLEFT", 16, 14)
	-- the first button again, for one whose click also whispers or reloads
	box.secure = K.Button(box, "", 160, 34)
	box.secure:SetPoint("BOTTOMLEFT", 16, 14)
	UI.Secure.Arm(box.secure, function(self) return self.macro() end, function(self, sent)
		local fn = self.fn
		close(box)
		if fn then W.Safe("toast", fn, sent) end
	end)
	box.buttons[2]:SetPoint("BOTTOMRIGHT", -16, 14)
	local wait = 0
	box:SetScript("OnUpdate", function(self, dt)
		wait = wait + dt
		if wait < 0.25 then return end
		wait = 0
		local t = self.card
		if not t then return end
		local left = t.untilAt and t.untilAt - W.Now()
		if left and left <= 0 or t.alive and not t.alive() then return close(self) end
		self.clock:SetText(left and not t.note and UI.Clock(left) or "")
	end)
	box:SetScript("OnMouseUp", function(self) if self.card and self.card.note then close(self) end end)
	box:Hide()
	boxes[i] = box
	place(i, box)
	return box
end

local function show(box, t)
	box.card = t
	local card = t.title ~= nil
	box.icon:SetShown(card)
	box.title:SetText(card and t.title or "")
	box.sub:SetText(card and t.sub or "")
	box.right:SetText(card and t.right or "")
	box.clock:SetText("")
	box.text:SetText(card and "" or t.text)
	if card then
		if t.class then
			K.ClassIcon(box.icon, t.class)
		else
			box.icon.tex:SetTexture(t.icon or UI.OfferIcon("summon"))
			box.icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		end
		box.title:SetWidth(270 - math.max(20, W.Num(box.right:GetStringWidth()) or 60))
		if t.subClass then K.Class(box.sub, t.subClass) else box.sub:SetTextColor(1, 1, 1) end
		if t.titleClass then K.Class(box.title, t.titleClass) else box.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
	end
	box.sub:SetWidth(t.note and 270 or 200)
	box:SetHeight(t.note and 74 or card and 122 or 80 + math.max(12, W.Num(box.text:GetStringHeight()) or 12))
	for i, b in ipairs(box.buttons) do
		local it = t.buttons[i]
		b:SetShown(it ~= nil)
		if it then
			b:SetText(it[1] or it.label or "")
			b.fn = it[2] or it.run
		end
	end
	local macro = t.buttons[1] and t.buttons[1][3]
	box.secure:SetShown(macro ~= nil)
	if macro then
		box.buttons[1]:Hide()
		box.secure:SetText(t.buttons[1][1])
		box.secure.macro, box.secure.fn = macro, t.buttons[1][2]
	end
	box:Show()
end

-- A box keeps its place while it is up: nothing moves under the mouse.
-- Pop-ups off: nothing comes up while the window is shut; what still holds is there when it opens.
local function quiet(t) return W.db and W.db.onlyWhenOpened == true and not (UI.IsShown and UI.IsShown()) and not t.always end
nextOne = function()
	for i = #waiting, 1, -1 do
		local t = waiting[i]
		if t.untilAt and t.untilAt <= W.Now() or t.alive and not t.alive() then table.remove(waiting, i) end
	end
	for i = 1, MOST do
		local box = boxes[i]
		if not (box and box.card) then
			local at
			for n, t in ipairs(waiting) do if not quiet(t) then at = n break end end
			if not at then return end
			show(box or build(i), table.remove(waiting, at))
		end
	end
end

local function add(card, same)
	for _, box in pairs(boxes) do if box.card and same(box.card) then return end end
	for _, t in ipairs(waiting) do if same(t) then return end end
	if #waiting >= 6 then return end
	waiting[#waiting + 1] = card
	nextOne()
end

-- A request with a face. The same id is never asked twice at once.
function UI.Card(card) add(card, function(t) return t.id ~= nil and t.id == card.id end) end

function UI.Toast(text, kind, onClick, sticky, buttons)
	if type(text) ~= "string" or text == "" then return end
	if type(buttons) == "table" and #buttons > 0 or type(onClick) == "function" and sticky then
		buttons = type(buttons) == "table" and #buttons > 0 and buttons or { { L["Open"], onClick }, { L["Close"] } }
		return add({ text = text, buttons = buttons, always = true }, function(t) return t.text == text end)
	end
	local c = kind == "warn" and C.red or C.gold
	if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, c[1], c[2], c[3]) else W.Print(text) end
end

-- the mouse is on a card
function UI.OverCard()
	for _, box in pairs(boxes) do if box:IsShown() and box:IsMouseOver() == true then return true end end
	return false
end

function UI.ToastShowing()
	for _, box in pairs(boxes) do if box:IsShown() then return true end end
	return false
end

-- Whether a box may come up by itself now; and one that waits until it may.
function UI.MayOpen() return W.QuietWhy() == nil and not (W.db and W.db.onlyWhenOpened) end
function UI.WhenMayOpen(_, fn)
	local function try() if UI.MayOpen() then W.Safe("may open", fn) else W.After(5, try) end end
	try()
end

-- The reload runs from the click itself; should the game refuse that too, the player types it.
function UI.AfterReload() W.After(1, function() UI.Toast(L["Type /reload"], "warn") end) end

-- Hailstone and Wuber speak the same messages: with both on, every rider is answered twice.
W.OnLogin(function()
	local A = rawget(_G, "C_AddOns")
	if type(A) ~= "table" or not A.IsAddOnLoaded or not K.call(A.IsAddOnLoaded, "Wuber") then return end
	UI.Toast(L["Wuber is also on. Turn it off and reload?"], "ask", nil, true, {
		{ L["Turn off"], UI.AfterReload, function()
			K.call(A.DisableAddOn, "Wuber")
			return "/reload"
		end },
		{ L["Not now"] },
	})
end)
