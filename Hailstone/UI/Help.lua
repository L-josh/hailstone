-- Module: UI.Help
-- Purpose: A few lines for each screen. Opens by itself once, then only from the i button.
-- API: UI.Help(asked)

local _, W = ...
W.Module("UI.Help", { "UI.Kit" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local dim, card

local COIN = "Interface\\Icons\\INV_Misc_Coin_01"
local HAND = "Interface\\Icons\\INV_Misc_GroupLooking"
local WINDOW = "Interface\\Icons\\INV_Misc_Bell_01"
local DICE = "Interface\\Icons\\INV_Misc_Dice_01"
local MAP = "Interface\\Icons\\INV_Misc_Map_01"

local function pages(tab)
	local summon, port = UI.OfferIcon("summon"), UI.OfferIcon("portal", W.Faction() == "H" and "Orgrimmar" or "Stormwind")
	if tab == "Food" then
		return L["Mages"], { { port, L["Go to the Mage for a portal."] }, { COIN, L["Pay by trade, before the portal."] },
			{ HAND, L["Nobody listed? Find a Mage and whisper."] } }
	elseif tab == "Ride" then
		return L["Travel"], { { MAP, L["Pick a place, then a Warlock."] }, { summon, L["Accept the summon when it comes."] }, { COIN, L["Pay by trade when you arrive."] },
			{ DICE, L["Cheapest first. No favourites."] } }
	elseif W.Ports.IsMage() then
		return L["Earn"], { { port, L["Pick your cities and a price, then start."] }, { WINDOW, L["Close the window. The small bar stays."] }, { COIN, L["Riders pay you by trade first."] } }
	elseif W.Drive.IsWarlock() then
		return L["Earn"], { { summon, L["Riders come to where you stand. Set a price, then start."] }, { HAND, L["Use two clickers from your group, or hire them."] }, { WINDOW, L["Close the window. The small bar stays."] },
			{ COIN, L["Riders pay you, you pay clickers, by trade."] } }
	end
	return L["Earn"], { { summon, L["A summon needs two players to click."] }, { WINDOW, L["Sign up. Offers pop up."] }, { COIN, L["The Warlock pays you by trade."] } }
end

local function build()
	local win = UI.state.win
	dim = CreateFrame("Button", nil, win)
	dim:Hide()
	dim:SetPoint("TOPLEFT", 6, -UI.SIZE.head - 3) -- (the tabs, the cog and the X stay in reach)
	dim:SetPoint("BOTTOMRIGHT", -6, 6)
	dim:SetFrameLevel(win:GetFrameLevel() + 300)
	local shade = dim:CreateTexture(nil, "BACKGROUND")
	shade:SetAllPoints()
	shade:SetColorTexture(0, 0, 0, 0.65)
	card = CreateFrame("Frame", nil, dim)
	card:SetPoint("CENTER", win, "CENTER", 0, 0)
	card:EnableMouse(true)
	K.Panel(card)
	card.title = K.Text(card, "GameFontNormalHuge", nil, nil, 400, "CENTER")
	card.title:SetPoint("TOP", 0, -24)
	card.rows = {}
	for i = 1, 4 do
		local y = -72 - (i - 1) * 52
		local r = { icon = K.Round(card, 38), text = K.Text(card, "GameFontHighlightLarge", 86, y - 11, 350) }
		r.icon:SetPoint("TOPLEFT", 32, y)
		card.rows[i] = r
	end
	card.ok = K.Button(card, L["Okay"], 140, 34, function() dim:Hide() end)
	card.ok:SetPoint("BOTTOM", 0, 18)
	dim:SetScript("OnClick", function() dim:Hide() end)
end

function UI.Help(asked)
	local tab = UI.state.tab
	if tab == "Trips" or tab == "Options" then
		if not asked then return dim and dim:Hide() end
		tab = "Ride"
	end
	local seen = W.db.helpSeen
	if type(seen) ~= "table" then
		seen = {}
		W.db.helpSeen = seen
	end
	if not asked and seen[tab] then
		if dim then dim:Hide() end
		return
	end
	seen[tab] = true
	if not dim then build() end
	if asked and dim:IsShown() then return dim:Hide() end
	local title, lines = pages(tab)
	card.title:SetText(title)
	local wide = 0
	for i, r in ipairs(card.rows) do
		local it = lines[i]
		r.icon:SetShown(it ~= nil)
		r.text:SetText(it and it[2] or "")
		if it then
			r.icon.tex:SetTexture(it[1])
			wide = math.max(wide, W.Num(r.text:GetUnboundedStringWidth()) or 300)
		end
	end
	card:SetSize(math.min(640, math.max(380, wide + 124)), 140 + 52 * #lines)
	for _, r in ipairs(card.rows) do r.text:SetWidth(card:GetWidth() - 112) end
	dim:Show()
end
