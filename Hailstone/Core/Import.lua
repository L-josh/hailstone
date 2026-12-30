-- Module: Core.Import
-- Purpose: with Wuber on too, its trips and favourites are copied over at login. The game loads Wuber's saved file only
--   while Wuber is on. Nothing of it is ever sent, and no lifetime count is taken: those anyone can write into the file.
-- API: Mod.Copy(from, db) -> trips, favourites
-- Saved: db.importedFavs (favourites are taken once, so one removed here stays removed)

local _, W = ...
local Mod = W.Module("Core.Import", { "Drive.Log" })
local KEEP_RIDES = 100

local function tbl(v) return type(v) == "table" and v or {} end
local function when(line) return tonumber(tostring(line):match("^(%d+),")) or 0 end

local function rides(from, to)
	local have, n = {}, 0
	local function id(t) return t.id or tostring(t.at) .. tostring(t.driver) end
	for _, t in ipairs(to) do have[id(t)] = true end
	for _, t in ipairs(tbl(from)) do
		if type(t) == "table" and type(t.at) == "number" and type(t.driver) == "string" and type(t.dest) == "string" and not have[id(t)] then
			local one = {}
			for k, v in pairs(t) do if type(v) ~= "table" then one[k] = v end end
			have[id(t)], n = true, n + 1
			to[#to + 1] = one
		end
	end
	if n > 0 then table.sort(to, function(a, b) return (tonumber(a.at) or 0) < (tonumber(b.at) or 0) end) end
	while #to > KEEP_RIDES do table.remove(to, 1) end
	return n
end

local function log(from, to)
	local have, n = {}, 0
	for _, line in ipairs(to) do have[line] = true end
	for _, line in ipairs(tbl(from)) do
		if type(line) == "string" and #line < 200 and line:match("^%d+,%d+,") and not have[line] then
			have[line], n = true, n + 1
			to[#to + 1] = line
		end
	end
	if n > 0 then table.sort(to, function(a, b) return when(a) < when(b) end) end
	while #to > W.Drive.LOG_MAX_LINES.rides do table.remove(to, 1) end
	return n
end

function Mod.Copy(from, db)
	local trips, favs = 0, 0
	if type(db.rides) == "table" then trips = rides(from.rides, db.rides) end
	local mine = tbl(tbl(db.drive).log).rides
	if type(mine) == "table" then trips = trips + log(tbl(tbl(from.drive).log).rides, mine) end
	if not db.importedFavs and type(db.favs) == "table" then
		local set = tbl(from.favRuleset)
		for key, on in pairs(tbl(from.favs)) do
			if on == true and type(key) == "string" and W.Key(key) == key and not db.favs[key] then
				db.favs[key], favs = true, favs + 1
				if type(set[key]) == "string" then
					if type(db.favRuleset) ~= "table" then db.favRuleset = {} end
					db.favRuleset[key] = set[key]
				end
			end
		end
		db.importedFavs = true
	end
	return trips, favs
end

W.OnLogin(function()
	local from = rawget(_G, "WuberDB")
	if type(from) ~= "table" or type(W.db) ~= "table" then return end
	local trips, favs = Mod.Copy(from, W.db)
	if trips + favs > 0 then W.Print(W.Lf("Copied from Wuber: %d trips, %d favourites", trips, favs)) end
end)
