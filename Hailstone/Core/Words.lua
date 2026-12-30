-- Module: Core.Words
-- Purpose: the one editable data file of blocked words: what a driver's service name or sentence may not
--   contain, and the place nicknames a sentence may use although a service name may not.
-- API: W.DriverTag, W.FoodTag, W.NamesNetwork, W.Words (BLOCKED, ANYWHERE, ALLOWED_PLACES, ALLOWED_OWN), W.SPAM_WORDS (the same table as W.Words.BLOCKED)
-- Internals: (none)
-- Uses: (none)
-- Later: (none)
-- Events: listens (none); fires (none)
-- Standalone: no
-- Test: tests/p242/i_words_test.lua
-- From: Core/Places.lua (anti-spam lists, 2.4.2)
--
-- HOW TO EDIT (for the dev team): these are plain lists of lowercase words; Core.Places reads them on every
-- check, so a word added here (or at run time) takes effect at once. Nothing else needs to change.
--
--   ALLOWED_OWN     words refused in a service name and in lines Wuber builds, but let through in a driver's OWN advert
--                   line and own messages ("WTS summons to Ratchet" is their sales line in trade chat). WTB, gold
--                   amounts and links stay refused. Add a word only if it is also in BLOCKED.
--   BLOCKED         whole words a driver's service name may not contain (any case; a plural "s" is ignored;
--                   "g o l d" is caught by joining short pieces). Add a word to block it.
--   ANYWHERE        pieces refused anywhere in the text, even inside another word ("www", "http").
--   ALLOWED_PLACES  place nicknames let through in a driver's own SENTENCE (advert line, messages) although
--                   BLOCKED holds them for service names ("org" is also the web suffix). Not let through when
--                   written as a web address (".org"). Add a nickname only if it is also in BLOCKED.

local _, W = ...
local Mod = W.Module("Core.Words", {})

-- The tags in front of the public lines of Hailstone and of Wuber (the two share one network): any case.
-- W.DriverTag: a driver's advert. W.FoodTag: a Mage's food line. W.NamesNetwork: the line names either addon.
function W.DriverTag(text)
	if type(text) ~= "string" then return false end
	local low = text:lower()
	return low:find("[hailstone]", 1, true) ~= nil or low:find("[wuber]", 1, true) ~= nil
end
-- Every whisper Hailstone writes starts with its name. W.Tag adds it, W.Untag takes it off again (Core.Runtime does that for
-- every whisper heard, so a request with the tag reads like one without). W.WhisperMacro: the whole "/w name line".
W.WHISPER_TAG = "[Hailstone]"
function W.Tag(line)
	if type(line) ~= "string" or line:find(W.WHISPER_TAG, 1, true) == 1 or #line + #W.WHISPER_TAG + 1 > 255 then return line end
	return W.WHISPER_TAG .. " " .. line
end
function W.Untag(line)
	local s = W.Str(line)
	local rest = s and s:match("^%[[Hh]ailstone%]%s*(.+)$")
	return rest or line
end
function W.WhisperMacro(to, line) return "/w " .. to .. " " .. W.Tag(line) end

function W.FoodTag(text)
	if type(text) ~= "string" then return false end
	local low = text:lower()
	return low:find("[hailstone food]", 1, true) ~= nil or low:find("[wuber eats]", 1, true) ~= nil
end
function W.NamesNetwork(text)
	if type(text) ~= "string" then return false end
	local low = text:lower()
	return low:find("hailstone", 1, true) ~= nil or low:find("wuber", 1, true) ~= nil
end

W.Words = {
	BLOCKED = {
		"gold", "g0ld", "wts", "wtb", "www", "http", "https", "com", "net", "org", "cheap",
		"cheapest", "sell", "selling", "seller", "buy", "buying", "discount", "boost", "boosting",
		"usd", "eur", "dot", "paypal", "powerlevel", "powerleveling",
	},
	ANYWHERE = { "www", "http" },
	ALLOWED_PLACES = { "org" },
	ALLOWED_OWN = { "wts" },
}

-- public name kept: the same table as the blocked list
W.SPAM_WORDS = W.Words.BLOCKED
