-- Module: UI.Settings
-- Purpose: The settings page behind the cog: travelling, earning, and how Hailstone looks.
-- API: UI.OpenOptions(), UI.SettingRows() -> the ticks, for the game's own Options (UI.Options)

local _, W = ...
W.Module("UI.Settings", { "UI.Kit", "UI.Window" })
local K = W.Mod("UI.Kit")
local UI, L = W.UI, W.L

local function own(key, default) -- a tick kept in the saved settings
	return function()
		local v = W.db[key]
		if v == nil then return default == true end
		return v == true
	end, function(v)
		W.db[key] = v
		W.Fire("SETTINGS", key)
	end
end
local function drive(key) return function() return W.Drive.Opt(key) ~= false end, function(v) W.Drive.SetOpt(key, v) end end
local function flip(get, set) return function() return not get() end, function(v) set(not v) end end

-- { id, words, get, set } a tick; { id, words, get, set, values, show } a choice
local function tick(id, words, get, set) return { id, words, get, set } end
local function choice(id, words, get, set, values, show) return { id, words, get, set, values = values, show = show } end

local function count(t)
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	return n
end

local function columns()
	local DR = W.Drive
	return {
		{ L["Travel"], {
			tick("join", L["Auto-join after booking"], own("autoAccept", true)),
			tick("leave", L["Leave group after paying"], own("autoLeave", true)),
			tick("thank", L["Whisper a thank-you"], own("thankWhisper", true)),
			tick("chat", L["Show offers from chat"], own("heardSellers", true)),
		} },
		{ L["Earn"], {
			tick("accept", L["Auto-accept riders"], function() return DR.Opt("autoAccept") ~= false end, function(v)
				DR.SetOpt("autoAccept", v)
				DR.SetOpt("autoInvite", v)
			end),
			tick("reply", L["Auto-reply to chat requests"], drive("autoReply")),
			tick("want", L["Show nearby requests"], drive("watchBounty")),
			tick("remind", L["Remind riders to pay"], drive("remindPay")),
			tick("remove", L["Remove riders once paid"], function() return DR.Opt("kickAfter") ~= false and DR.Opt("kickNow") == true end, function(v)
				DR.SetOpt("kickAfter", true) -- (off: only when a full group needs the room)
				DR.SetOpt("kickNow", v)
			end),
			tick("pause", L["Pause when AFK"], drive("autoPause")),
			choice("shards", W.Ports.IsMage() and L["Low Rune warning"] or L["Low Soul Shard warning"], function() return tonumber(DR.Opt("lowShards")) or 3 end, function(v) DR.SetOpt("lowShards", v) end,
				{ 0, 1, 2, 3, 5, 10 }, function(v) return v == 0 and L["Off"] or v end),
			choice("group", L["Max group size"], function() return tonumber(DR.Opt("maxGroup")) or 0 end, function(v) DR.SetOpt("maxGroup", v) end,
				{ 0, 5, 10, 20, 40 }, function(v) return v == 0 and L["Auto"] or v end),
		} },
		{ L["Display"], {
			tick("strip", L["Small bar when closed"], function() return W.db.rideStrip ~= false end, function(v)
				W.db.rideStrip = v
				UI.Strip()
			end),
			tick("popups", L["Pop-ups"], flip(own("onlyWhenOpened", false))),
			tick("sound", L["Sounds"], own("sound", true)),
			tick("minimap", L["Minimap button"], function() return W.db.minimapHidden ~= true end, function(v)
				W.db.minimapHidden = not v
				UI.PlaceMinimap()
			end),
			tick("names", L["Hide player names"], own("streamHide", false)),
			tick("fade", L["Fade when mouse leaves"], own("fadeWindow", true)),
			choice("size", L["Window size"], function() return W.Num(W.db.windowSize) or 100 end, function(v)
				W.db.windowSize = v
				UI.FitWindow()
			end, { 70, 80, 90, 100, 110, 120 }, function(v) return v .. "%" end),
		} },
	}
end

function UI.SettingRows()
	local out = {}
	for _, col in ipairs(columns()) do for _, r in ipairs(col[2]) do if not r.values then out[#out + 1] = r end end end
	return out
end

local rows, hidden = {}, {}
-- { how many, words, button, what it does }
local LISTS = {
	{ function() return W.db.hidden or {} end, "%d hidden player", "%d hidden players", L["Unhide"], function(key) W.HideDriver(key, false) end },
	{ function() return W.Drive.db and W.Drive.db.blocklist or {} end, "%d blocked player", "%d blocked players", L["Unblock"], function(key) W.Drive.Unblacklist(key) end },
}
local ICONS = { function() return UI.OfferIcon("summon") end, function() return "Interface\\Icons\\INV_Misc_Coin_01" end, function() return "Interface\\Icons\\INV_Misc_Spyglass_03" end }
UI.Screen("Options", {
	wide = true,
	build = function(f)
		local page = f
		for i, col in ipairs(columns()) do
			local box = CreateFrame("Frame", nil, f)
			box:SetPoint("TOPLEFT", 6 + (i - 1) * 346, -8)
			box:SetSize(336, 506)
			K.Plate(box):SetAlpha(1)
			box.icon = K.Round(box, 30)
			box.icon:SetPoint("TOPLEFT", 16, -14)
			box.icon.tex:SetTexture(ICONS[i]())
			K.Text(box, "GameFontNormalLarge", 56, -21, 260):SetText(col[1])
			K.Divider(box, 14, -54, 308)
			local x, y = 20, -70
			f = box
			for _, r in ipairs(col[2]) do
				local b = r.values and K.Choice(f, x, y, 290, r[2], r[3], r[4], r.values, r.show) or K.Check(f, x, y, r[2], r[3], r[4])
				b.id = r[1]
				rows[#rows + 1] = b
				y = y - 38
			end
			if i == 3 then
				hidden.top = y
				for j, l in ipairs(LISTS) do
					local h = CreateFrame("Frame", nil, box)
					h:SetSize(290, 30)
					h.text = K.Text(h, "GameFontHighlight", 2, -8, 180)
					h.act = K.Button(h, l[4], 92, 28, function()
						local all = {}
						for key in pairs(l[1]()) do all[#all + 1] = key end
						for _, key in ipairs(all) do l[5](key) end
						UI.Refresh(true)
					end)
					h.act:SetPoint("RIGHT")
					hidden[j] = h
				end
			end
			f = page
		end
	end,
	refresh = function()
		for _, b in ipairs(rows) do b:Load() end
		local y = hidden.top
		for i, l in ipairs(LISTS) do
			local n = count(l[1]())
			hidden[i]:SetShown(n > 0)
			hidden[i].text:SetText(W.Plural(n, l[2], l[3]))
			hidden[i]:SetPoint("TOPLEFT", 20, y)
			if n > 0 then y = y - 38 end
		end
	end,
})

function UI.OpenOptions() UI.Open("Options") end
