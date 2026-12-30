-- Module: UI.Trips
-- Purpose: Every trip taken and driven, newest first, with what was earned and spent.

local _, W = ...
W.Module("UI.Trips", { "UI.Kit" })
local K = W.Mod("UI.Kit")
local UI, C, L = W.UI, W.UI.C, W.L
local KEEP = 500
local list, earned, spent, mine
local cache, stamp

local function trips()
	local rides = type(W.db.rides) == "table" and W.db.rides or {}
	local log = type(W.db.drive) == "table" and type(W.db.drive.log) == "table" and W.db.drive.log.rides or {}
	local ports = type(W.db.portalLog) == "table" and W.db.portalLog or {}
	local sign = #rides .. ":" .. tostring(rides[#rides] and rides[#rides].at) .. ":" .. #log .. ":" .. tostring(log[#log]) .. ":" .. #ports .. ":" .. (W.Call.logged or 0) .. ":" .. (W.Ports.noted or 0)
	for _, t in ipairs(rides) do sign = sign .. (t.unpaid and "u" or ".") .. tostring(t.paid) end -- (a trade after the trip changes it)
	if sign == stamp then return cache end
	stamp = sign
	local out = {}
	for _, t in ipairs(rides) do
		-- what was really paid; a trip from before that was kept: its price
		local price = tonumber(t.price) or 0
		local paid = tonumber(t.paid) or t.unpaid and 0 or price
		out[#out + 1] = { at = t.at or 0, place = t.dest, with = t.driver, class = t.service == "portal" and "MAGE" or "WARLOCK",
			kind = t.service == "portal" and "portal" or "summon", copper = -paid, ended = t.ended,
			unpaid = t.unpaid and price or nil, hand = paid == 0 and price > 0 and not t.gift }
	end
	-- the driver's log: "at,copper,name,place,how,price"
	for i = math.max(1, #log - KEEP), #log do
		local at, copper, name, place, how = tostring(log[i]):match("^(%d+),(%d+),([^,]*),?([^,]*),?([^,]*)")
		if at then out[#out + 1] = { at = tonumber(at), place = place ~= "" and place or nil, with = name, class = "", kind = "summon", copper = tonumber(copper), hand = how == "m" and copper == "0" } end
	end
	-- (t.unpaid: the price when it was not all paid; t.ended: paid, but it never came)
	for _, t in ipairs(ports) do out[#out + 1] = { at = t[1], place = t[2], with = t[3], class = (t[5] == "summon" and t[4] < 0 or t[5] == "click" and t[4] > 0) and "WARLOCK" or "", kind = t[5] or t[2] and "portal" or "food", copper = t[4], unpaid = t.unpaid, ended = t.ended } end
	table.sort(out, function(x, y) return x.at > y.at end)
	for i = #out, KEEP + 1, -1 do out[i] = nil end
	cache = out
	return out
end

-- How often I bought a trip or food from this player.
local with, withOf
function UI.TripsWith(key)
	local all = trips()
	if withOf ~= all then
		with, withOf = {}, all
		for _, t in ipairs(all) do
			local k = t.copper <= 0 and not t.ended and not (t.copper == 0 and t.unpaid) and type(t.with) == "string" and W.Key(t.with)
			if k then with[k] = (with[k] or 0) + 1 end
		end
	end
	return with[key] or 0
end

-- food, bought or sold: kept with the portals' log. A trade after the end puts it right.
local noted = {}
W.Listen("EATS", function(what, id)
	local o = (what == "delivered" or what == "ended" or what == "late") and W.Eats.Order(id)
	if not o then return end
	local fee, given = tonumber(o.fee) or 0, o.state == "delivered" or (o.water or 0) + (o.food or 0) > 0
	local paid = o.paid or o.state == "delivered" and fee or 0
	local sold = o.role == "mage"
	noted[id] = noted[id] or {}
	local e = W.Ports.Note(noted[id], nil, sold and o.buyerName or o.mageName, (sold and 1 or -1) * paid, nil, given)
	if e then e.ended, e.unpaid = not given or nil, given and paid < fee and fee or nil end
end)

local function row(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(1006, 34)
	r.stripe = r:CreateTexture(nil, "BACKGROUND")
	r.stripe:SetAllPoints()
	r.stripe:SetColorTexture(1, 1, 1, 0.04)
	r.icon = K.Round(r, 24)
	r.icon:SetPoint("LEFT", 14, 0)
	local function col(x, w, just)
		local t = K.Text(r, "GameFontHighlight", nil, nil, w, just)
		t:SetPoint("LEFT", x, 0)
		return t
	end
	r.date, r.trip, r.with, r.gold = col(56, 130), col(206, 330), col(560, 250), col(820, 170, "RIGHT")
	return r
end

UI.Screen("Trips", {
	wide = true,
	build = function(f)
		for _, h in ipairs({ { "Date", 60, 130 }, { "Trip", 210, 330 }, { "Player", 564, 250 }, { "Gold", 824, 170, "RIGHT" } }) do
			K.Text(f, "GameFontNormal", h[2], -12, h[3], h[4]):SetText(L[h[1]])
		end
		list = K.List(f, 4, -36, 1006, 442, 34, row, function(r, t, i)
			r.stripe:SetShown(i % 2 == 0)
			r.icon.tex:SetTexture(t.kind == "food" and K.ItemIcon(8079, "Interface\\Icons\\INV_Drink_18") or UI.OfferIcon(t.kind, t.place) or UI.OfferIcon("summon"))
			r.date:SetText(t.at > 0 and date("%d %b %H:%M", t.at) or "")
			r.trip:SetText((t.place and W.PlaceLabel(t.place) or t.kind == "food" and L["Food and water"] or "") .. (t.ended and "   |cff9d9d9d" .. L["Cancelled"] .. "|r" or ""))
			r.with:SetText(t.with and W.ShowName(t.with, "driver", "as") or "")
			K.Class(r.with, t.class)
			local sum = (t.copper > 0 and "+" or t.copper < 0 and "-" or "") .. K.Money(math.abs(t.copper))
			r.gold:SetText(t.unpaid and (t.copper == 0 and L["Not paid"] or W.Lf("%s of %s", sum, K.Money(t.unpaid))) or t.hand and L["Paid"] or sum)
			local c = t.unpaid and C.red or t.copper > 0 and C.green or C.white
			r.gold:SetTextColor(c[1], c[2], c[3])
		end)
		local foot = f:CreateTexture(nil, "ARTWORK")
		foot:SetPoint("BOTTOMLEFT", 6, 40)
		foot:SetPoint("BOTTOMRIGHT", -6, 40)
		foot:SetHeight(2)
		foot:SetColorTexture(0.42, 0.29, 0.16, 1)
		mine = K.Text(f, "GameFontHighlight", nil, nil, 400)
		mine:SetPoint("BOTTOMLEFT", 18, 14)
		earned = K.Text(f, "GameFontNormal", nil, nil, 220, "RIGHT")
		spent = K.Text(f, "GameFontNormal", nil, nil, nil, "RIGHT")
		spent:SetPoint("BOTTOMRIGHT", -46, 14)
		earned:SetPoint("RIGHT", spent, "LEFT", -24, 0)
	end,
	refresh = function()
		local items = trips()
		list:Set(items, L["No trips yet"])
		local pct, votes = W.Votes.Of(W.myKey)
		mine:SetText(pct and (votes or 0) > 0 and W.Lf("%d%% liked (%d)", pct, votes) or "")
		local got, gave = 0, 0
		for _, t in ipairs(items) do if t.copper >= 0 then got = got + t.copper else gave = gave - t.copper end end
		earned:SetText(L["Earned"] .. "  |cffffffff" .. K.Money(got) .. "|r")
		spent:SetText(L["Spent"] .. "  |cffffffff" .. K.Money(gave) .. "|r")
	end,
})
