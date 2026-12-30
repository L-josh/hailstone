-- Module: UI.Secure
-- Purpose: One unseen secure button that lies over whichever drawn button the mouse is on, so that a click can also
--   send the whisper or cast the spell. The game lets an addon do either only from such a click.
-- API: UI.Secure.Arm(button, macro, done)
--   macro(button) -> one macro line for this click, or nil (the click then only runs done); false: this click does nothing
--   done(button, macroSent)
-- Rules: the macro is set inside the click and emptied right after. In combat the overlay is hidden and nothing is sent.

local _, W = ...
local Mod = W.Module("UI.Secure", { "UI.Kit" })
local K = W.Mod("UI.Kit")
local UI = W.UI
local S = {}
UI.Secure = S

local over, target, at

local function rect(b)
	local l, bt, w, h = b:GetRect()
	l, bt, w, h = W.Num(l), W.Num(bt), W.Num(w), W.Num(h)
	local s = W.Num(b:GetEffectiveScale())
	if not (l and bt and w and h and s) or w <= 0 or h <= 0 then return nil end
	return l, bt, w, h, s
end

-- "/w Name text", "/cast Spell", "/target Name", "/reload" (an addon may not reload by itself): one line, no escapes, short enough for a macro.
local function clean(macro)
	if type(macro) ~= "string" or #macro > 255 then return nil end
	if macro:match("^/target %[@%a+%d+%]\n/cast [^%c|]+$") then return macro end -- (a summon: who, then the spell)
	if macro:find("[%c|]") then return nil end
	if macro:match("^/w %S+ %S") or macro:match("^/cast %S") or macro:match("^/target %S") or macro == "/reload" then return macro end
end
Mod.clean = clean

local rested -- the button the overlay last lay on
local function hide()
	rested, target = target or rested, nil
	if over and over:IsShown() and not W.InCombat() then over:Hide() end
end

local function place()
	if W.InCombat() or not over then return end
	local l, bt, w, h, s = rect(target)
	if not l then return hide() end
	local sig = ("%.1f:%.1f:%.1f:%.1f:%.3f"):format(l, bt, w, h, s)
	if at == sig and over:IsShown() then return end
	at = sig
	local ox, oy = K.ScreenOrigin()
	local win = rawget(_G, "HailstoneFrame")
	over:SetFrameStrata("FULLSCREEN_DIALOG")
	over:SetFrameLevel(math.min(10000, (win and win:GetFrameLevel() or 0) + 200))
	over:SetScale(s / UIParent:GetEffectiveScale())
	over:ClearAllPoints()
	over:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l - ox / s, bt - oy / s)
	over:SetSize(w, h)
	over:Show()
end

local function forward(what, ...)
	local fn = target and target:GetScript(what)
	if fn then W.Safe("secure " .. what, fn, target, ...) end
end

local function build()
	if over then return end
	if W.InCombat() then return W.AfterCombat(build) end
	over = CreateFrame("Button", "HailstoneSecureButton", UIParent, "SecureActionButtonTemplate")
	over:RegisterForClicks("LeftButtonUp")
	over:SetAttribute("useOnKeyDown", false)
	over:SetAttribute("type", "macro")
	over:SetAttribute("macrotext", "")
	over:Hide()
	over:SetScript("PreClick", function(self, _, down)
		self.go = nil
		if down or W.InCombat() or not target then return end
		K.Commit()
		local ok, macro = pcall(target.armMacro, target)
		if not ok then W.Error("secure macro", macro) end
		if not ok or macro == false then return end
		local sent
		macro, sent = Mod.clean(macro)
		self.go = { b = target, sent = sent or macro ~= nil }
		self:SetAttribute("macrotext", macro or "")
	end)
	over:SetScript("PostClick", function(self, _, down)
		if down then return end
		if not W.InCombat() then self:SetAttribute("macrotext", "") end
		local go = self.go
		self.go = nil
		if go then W.Safe("secure click", go.b.armDone, go.b, go.sent) end
	end)
	over:SetScript("OnMouseDown", function() forward("OnMouseDown", "LeftButton") if target and target.SetButtonState then target:SetButtonState("PUSHED") end end)
	over:SetScript("OnMouseUp", function() forward("OnMouseUp", "LeftButton") if target and target.SetButtonState then target:SetButtonState("NORMAL") end end)
	over:SetScript("OnEnter", function() if target then target:LockHighlight() forward("OnEnter") end end)
	over:SetScript("OnLeave", function()
		local b = target
		if b then b:UnlockHighlight() end
		forward("OnLeave")
		hide()
	end)
	-- the drawn button may move, close or be switched off under the mouse
	local wait = 0
	over:SetScript("OnUpdate", function(_, dt)
		wait = wait + dt
		if wait < 0.1 then return end
		wait = 0
		if W.InCombat() then return end
		if not target or not target:IsVisible() or not target:IsEnabled() then
			if target then target:UnlockHighlight() end
			return hide()
		end
		place()
	end)
end
W.OnLogin(build)

W.On("PLAYER_REGEN_DISABLED", function()
	if not over or W.InCombat() then return end
	over:SetAttribute("macrotext", "")
	if target then target:UnlockHighlight() end
	hide()
end)

function S.Arm(b, macro, done)
	b.armMacro, b.armDone = macro, done
	local function enter(self)
		if not over or W.InCombat() or not self:IsEnabled() or (target == self and over:IsShown()) then return end
		target = self
		place()
	end
	b:HookScript("OnEnter", enter)
	-- switched on again under a resting mouse: no OnEnter comes for that
	b:HookScript("OnEnable", function(self)
		local foci = type(GetMouseFoci) == "function" and K.call(GetMouseFoci)
		if type(foci) == "table" and (foci[1] == self or foci[1] == over and rested == self) then enter(self) end -- (over: the overlay, hidden this moment)
	end)
	-- a click that beat the overlay (or came in combat): what it does without the macro
	b:SetScript("OnClick", function(self)
		if W.InCombat() then return UI.Toast(W.L["In combat"], "warn") end
		if self:armMacro() ~= false then self:armDone(false) end
	end)
end
