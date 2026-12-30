-- The same game in other languages: a town goes by its local name, on screen, in the search box and where I stand.
local T = ...
local eq, ok = T.eq, T.ok
local P = require("stories.lib")(T)
local story, press, mustSee, never = P.story, P.press, P.mustSee, P.never
local KAE, NYX, BOB, CAM = "Kaelin Reed", "Nyx Hollow", "Bob Helper", "Cam Helper"

for _, l in ipairs({
	{ "deDE", "Ewige Warte", { "ewige", "WARTE", "everlook" } },
	{ "esES", "Vista Eterna", { "vista", "eterna" } },
	{ "ruRU", "Круговзор", { "круг", "КРУГОВЗОР", "everl" } },
	{ "koKR", "눈망루 마을", { "눈망루" } },
	{ "zhCN", "永望镇", { "永望" } },
	{ "zhTW", "永望鎮", { "永望" } },
	{ "frFR", "Long-guet", { "long-g", "guet" } },
}) do
	story("a rider finds Everlook by its own name, in seven languages: " .. l[1], function(w)
		local d = P.warlock(w, NYX, "Everlook", { BOB, CAM })
		w:setLocale(l[1])
		local r = P.join(w, KAE, "WARRIOR", "Orgrimmar")
		w:advance(20)
		r.W.UI.Open("Ride")
		w:advance(1)
		local M = r.W.UIMod("UI.Ride")
		for _, text in ipairs(l[3]) do
			press(r, M.search)
			r:type(M.search, text, false)
			w:advance(0.5)
			local rows = {}
			for _, row in ipairs(M.list.rows) do if row:IsVisible() then rows[#rows + 1] = row.place:GetText() end end
			eq(table.concat(rows, ", "), l[2], text .. ": the list")
		end
		P.type(r, M.search, "zzzz") -- (and Enter)
		never(r, "^" .. NYX .. "$")
		never(r, "^" .. l[2]:gsub("%-", "%%-") .. "$")
		eq(d.W.Drive.Dest(), "Everlook", "between players it stays the English name")
	end)
end

story("where I stand is read by the town's own name", function(w)
	w:setLocale("ruRU")
	local c = P.join(w, KAE, "WARRIOR", "Orgrimmar")
	w:advance(10)
	eq(c.W.ExactPlace("Кабестан").name, "Ratchet")
	eq(c.W.PlaceLabel("Bloodvenom Post"), "Bloodvenom Post", "no space at the end")
	eq(c.W.PlaceLabel("The Drowned City"), "The Drowned City", "a place the client has no name for keeps the English one")
end)
