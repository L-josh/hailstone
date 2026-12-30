-- Module: Net.Who
-- Purpose: Asks the game's own /who for one class in one zone, only ever from the player's click, with the Who window kept shut.
-- API: W.Who(zone, class token, level, each(name, level, area), done(answered)) -> sent; done(false): refused, or no answer came;
--   W.WhoWait() -> seconds until the next may go; W.WhoOpen()
--   What somebody whispered back: W.SaysNo(text) -> a plain no; W.SaysPrice(text) -> copper named (nil: none), whether it is for each;
--   W.SaysWords(text) -> their words, short, in quotes, for a row

local _, W = ...
W.Module("Net.Who", {})
local WAIT, GAP = 8, 5
local ask, lastAt
local late -- when an earlier question was given up: its answer may still come

local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a = pcall(fn, ...)
	if ok then return a end
end

function W.WhoWait() return lastAt and math.max(0, lastAt + GAP - W.Now()) or 0 end
function W.WhoOpen() return ask ~= nil end

-- the game's own Who tab, when it is open, gets its answers again
local function whoTab()
	local tab = rawget(_G, "LFGWhoListFrame")
	return type(tab) == "table" and try(tab.IsShown, tab) == true
end

local function finish(a, answered)
	if not a or ask ~= a then return end
	ask = nil
	if not answered and not a.refused then late = W.Now() end
	try(C_FriendList.SetWhoToUi, whoTab())
	a.done(answered == true)
end

function W.Who(zone, class, level, each, done)
	local F = rawget(_G, "C_FriendList")
	if W.WhoWait() > 0 or type(F) ~= "table" or type(F.SendWho) ~= "function" then return false end
	local names, her = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE"), rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE")
	local word = type(names) == "table" and W.Str(names[class]) or class:sub(1, 1) .. class:sub(2):lower()
	finish(ask)
	local a = { class = class, level = level, each = each, done = done, words = { [word] = true, [type(her) == "table" and W.Str(her[class]) or word] = true } }
	ask, lastAt = a, W.Now()
	try(F.SetWhoToUi, true)
	local z, c = W.Str(rawget(_G, "WHO_TAG_ZONE")) or "z-", W.Str(rawget(_G, "WHO_TAG_CLASS")) or "c-"
	if W.Try("who", F.SendWho, ('%s"%s" %s"%s" %d-60'):format(z, zone, c, word, level)) == false then
		a.refused = true
		finish(a, false)
		return false
	end
	W.After(WAIT, function() finish(a, a.empty == true) end) -- (one empty answer in all that time: it was this one's)
	return true
end

-- A plain no: "no sorry, in a dungeon". Anything that asks, haggles or could be a yes is just a reply.
local NO = { "no", "nope", "nah", "sorry", "cant", "cannot", "wont", "busy", "afk", "oom" }
local MAYBE = { "sure", "ok", "okay", "kk", "yes", "yep", "yeah", "ya", "y", "inv", "invite", "where", "omw", "problem", "prob", "worries", "wait", "sec", "min",
	"but", "if", "need", "later", "coming", "still" }
function W.SaysNo(text)
	text = W.Str(text)
	if not text or text:find("[%d%?]") then return false end
	local words = " " .. text:lower():gsub("'", ""):gsub("\226\128\153", ""):gsub("%p", " "):gsub("%s+", " ") .. " "
	for _, w in ipairs(MAYBE) do if words:find(" " .. w .. " ", 1, true) then return false end end
	for _, w in ipairs(NO) do if words:find(" " .. w .. " ", 1, true) then return true end end
	return false
end

-- A price in a whispered answer: "3g", "ill do it for 2g 50s", "3 gold each", or just "3". Minutes, levels and counts are none.
function W.SaysPrice(text)
	text = W.Str(text)
	if not text then return nil end
	local low = " " .. text:lower():gsub(",", ".") .. " "
	local each = low:find("%f[%a]each%f[%A]") or low:find("%f[%a]per%f[%A]") or low:find("%f[%a]ea%f[%A]") or low:find("%f[%a]pp%f[%A]")
	local g = tonumber(low:match("(%d+%.?%d*)%s*g%f[%A]") or low:match("(%d+%.?%d*)%s*gold%f[%A]"))
	local s = tonumber(low:match("(%d+)%s*silver%f[%A]") or (g and low:match("g%a*%s*(%d+)%s*s?%f[^%w]")) or low:match("(%d+)%s*s%f[%A]"))
	if not g and s and not low:find("silver") and (s < 10 or low:find("wait") or low:find("back") or low:find("%f[%a]in%f[%A]")) then s = nil end -- ("30s" can be seconds)
	if not g and not s then g = tonumber(text:match("^%s*(%d+)%s*[%?%.!]*%s*$")) end
	local copper = math.floor((g or 0) * 10000 + (s or 0) * 100 + 0.5)
	if copper <= 0 or copper > 99999999 then return nil end
	return copper, each ~= nil
end

local WORDS = 24
function W.SaysWords(text)
	local s = W.Clean(W.Untag(W.Str(text) or "") or "", 200):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	if s == "" then return nil end
	if #s > WORDS then s = W.Clean(s, WORDS):gsub("%s+%S*$", "") .. "..." end
	return '"' .. s .. '"'
end

W.On("WHO_LIST_UPDATE", function()
	local a = ask
	if not a then return end
	local F, some = C_FriendList, false
	for i = 1, math.min(50, W.Num((try(F.GetNumWhoResults))) or 0) do
		local w = try(F.GetWhoInfo, i)
		local name = type(w) == "table" and W.Str(w.fullName)
		local class = name and W.Str(w.filename)
		if name and (class == a.class or class == nil and a.words[W.Str(w.classStr) or ""]) and (W.Num(w.level) or 0) >= a.level then
			some = true
			a.each(W.Clean(name, 48), W.Num(w.level), W.Str(w.area))
		end
	end
	if late and W.Now() - late < 2 * WAIT and not some then -- (that may be the answer to the earlier one)
		late, a.empty = nil, true
		return
	end
	late = nil
	finish(a, true)
end)
