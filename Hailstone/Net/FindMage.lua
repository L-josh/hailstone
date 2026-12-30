-- Module: Net.FindMage
-- Purpose: A portal from a Mage without the addon: /who finds the Mages here, the player's click whispers one, their answer
--   brings up Invite. The rest (the trade, the portal) is done by hand.
-- API: W.FindMage.Cities, City, SetCity, Price, SetPrice, Next, Search, Searched, Failed, List, WhisperMacro, Whispered, Replied,
--   Invite, Owed, Clear
-- Events: fires PORTS "find"
-- Limits: one click, one whisper, to one Mage; the same question never twice in half an hour, and at most three questions. The
--   /who runs in the click.
-- Saved (W.db.mageAsked): [Mage's key] = { at, city, price, q = { [city:price] = time } }; W.Char().mageCity

local _, W = ...
W.Module("Net.FindMage", { "Net.Ports", "Net.Who", "Net.Transport" })
local F, P = {}, W.Ports
W.FindMage = F
local AGAIN, MAX, QUESTIONS = 1800, 120, 3
local LEAST, LEARNED = 40, { D = 50, T = 50 } -- the level of the portal spells
local CAPITAL = { A = { 1453, "Stormwind City" }, H = { 1454, "Orgrimmar" } } -- map, English name
local found, count, last, step, searched, failed = {}, 0, 0, 0, nil, false
local city

local function fire() W.Fire("PORTS", "find") end

-- where a portal can take me, apart from where I am
function F.Cities()
	local out, here = {}, W.DestHere()
	for _, c in ipairs(P.CITIES) do
		if c[4] == W.Faction() and not W.SamePlace(here, c[2]) then out[#out + 1] = c end
	end
	return out
end
function F.City()
	local all, saved = F.Cities(), W.Char().mageCity
	for _, c in ipairs(all) do if c == city or not city and c[1] == saved then return c end end
	return all[1]
end
function F.SetCity(c)
	city = c
	W.Char().mageCity = c and c[1] or nil
	fire()
end
function F.Price() return math.max(W.MIN_PRICE, W.Int(W.Char().magePrice) or W.DEFAULT_PRICE) end
function F.SetPrice(v)
	local was = F.Price()
	W.Char().magePrice = math.max(W.MIN_PRICE, math.min(99999999, math.floor(tonumber(v) or 0)))
	if F.Price() == was then return end
	for _, r in pairs(found) do if r.said or r.here then r.want = F.Price() end end -- (a price agreed on in words)
end

-- The zone the next click asks about: mine first, then the capital.
function F.Next()
	local zones = {}
	local mine = type(GetRealZoneText) == "function" and W.Str(GetRealZoneText()) or ""
	if mine ~= "" then zones[1] = mine end
	local cap = CAPITAL[W.Faction() or ""]
	if cap then
		local info = type(C_Map) == "table" and C_Map.GetMapInfo and C_Map.GetMapInfo(cap[1])
		local name = type(info) == "table" and W.Str(info.name) or cap[2]
		if name ~= mine then zones[#zones + 1] = name end
	end
	return zones[step % math.max(1, #zones) + 1]
end
function F.Searched() return searched end
function F.Failed() return failed end -- the last /who was refused, or nothing came back

local function asked()
	local t = W.db.mageAsked
	if type(t) ~= "table" then
		t = {}
		W.db.mageAsked = t
	end
	for key, a in pairs(t) do
		if type(a) ~= "table" or type(a.q) ~= "table" or type(a.at) ~= "number" or time() - a.at > AGAIN or a.at > time() then t[key] = nil end
	end
	return t
end
-- the question the screen would send now
local function question()
	local c = F.City()
	return c and c[2] .. ":" .. F.Price() or ""
end
local function mayAsk(a, q)
	if not a then return true end
	local n = 0
	for _ in pairs(a.q) do n = n + 1 end
	return a.q[q] == nil and n < QUESTIONS
end

local function add(key, name)
	local r = found[key]
	if r or count >= MAX then return r end
	count, last = count + 1, last + 1
	r = { key = key, name = name, n = last }
	found[key] = r
	return r
end

function F.Search()
	local zone, c = F.Next(), F.City()
	if not zone or not c then return false end
	local seen = {}
	failed = false
	local ok = W.Who(zone, "MAGE", LEARNED[c[1]] or LEAST, function(name, level, area)
		local key = W.Key(name)
		if not key or key == W.myKey or W.IsHidden(key) then return end
		local r = add(key, name)
		if r then r.level, r.area, r.zone, seen[key] = level, area, zone, true end
	end, function(answered)
		failed = not answered
		if answered then -- (who was here and is not any more)
			step, searched = step + 1, zone
			for key, r in pairs(found) do
				if r.zone == zone and not seen[key] and not r.said and not W.InGroupWith(key) then found[key], count = nil, count - 1 end
			end
		end
		fire()
	end)
	fire()
	return ok
end

-- in my group, then who answered, then as /who gave them
function F.List()
	local out, t, q = {}, asked(), question()
	local least, group = LEARNED[(F.City() or {})[1]] or LEAST, W.Mod("Net.Transport").groupKeys()
	for _, r in pairs(found) do
		local a = t[r.key]
		r.here, r.asked = group[r.key] == true, not mayAsk(a, q)
		if not r.here and not a then r.replies, r.gave, r.paid, r.city, r.price, r.want, r.invitedAt = nil, nil, nil, nil, nil, nil, nil end
		local last = a and a.city .. ":" .. a.price
		local reply = a and r.replies and r.replies[last]
		r.said, r.no = reply ~= nil and not reply.no, reply ~= nil and reply.no and last == q -- (a yes counts for what was asked, whatever the screen says now)
		r.words, r.asks = r.said and reply.words or nil, r.said and (r.want or reply.price or a.price ~= F.Price() and a.price) or nil
		r.deal = r.said and a.city ~= (F.City() or {})[2] and { a.city, r.asks or a.price } or nil
		r.rank = r.here and 1 or r.said and 2 or 3
		if r.here or r.said or (r.level or 0) >= least then out[#out + 1] = r end
	end
	table.sort(out, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.n < b.n
	end)
	return out
end

-- "/w Selwyn-Frost [Hailstone] WTB portal to Undercity for 50s"
function F.WhisperMacro(r)
	local c = F.City()
	if not c or not mayAsk(asked()[r.key], question()) then return nil end
	return W.WhisperMacro(W.MacroName(r.name), "WTB portal to " .. c[2] .. " for " .. W.Money(F.Price()))
end
function F.Whispered(r)
	local all, c = asked(), F.City()
	local a = all[r.key] or { q = {} }
	all[r.key] = a
	a.at, a.city, a.price, r.want = time(), c[2], F.Price(), nil
	a.q[question()] = time()
	r.grouped = W.InGroup()
	fire()
end

-- A plain no; a price of their own (it holds until they name another); anything else is just their words.
function F.Replied(r, text)
	local a = asked()[r.key]
	if not a then return end
	r.replies = r.replies or {}
	local q = a.city .. ":" .. a.price
	local price = W.SaysPrice(text)
	if price then r.want = nil end
	r.replies[q] = { no = W.SaysNo(text), price = price or r.replies[q] and r.replies[q].price, words = W.SaysWords(text) }
	fire()
end

-- The price we agreed on: theirs, or mine when I changed it since; else what I asked for.
local function agreed(r, a)
	local reply = a and r.replies and r.replies[a.city .. ":" .. a.price]
	return r.want or reply and reply.price or a and a.price or F.Price()
end
-- What this Mage still gets for the portal we agreed on.
function F.Owed(r) return math.max(0, (r.gave and r.price or agreed(r, asked()[r.key])) - (r.gave or 0)) end
function F.Invite(r)
	if W.InGroup() and not (W.Plain(UnitIsGroupLeader("player")) == true) then return false, "lead" end
	r.invitedAt, r.grouped = W.Now(), W.InGroup()
	W.Invite(r.name)
	fire()
	return true
end
function F.Clear()
	found, count, last, step, searched, failed = {}, 0, 0, 0, nil, false
	fire()
end

W.On("CHAT_MSG_WHISPER", function(text, sender)
	local name = W.Str(sender)
	local key = name and W.Key(name)
	if not key or not asked()[key] then return end
	local r = add(key, W.Clean(name, 48)) -- (asked before a /reload: not found again yet)
	if r then F.Replied(r, text) end
end)

-- what was paid goes into Trips
W.Listen("TRADE_GOLD", function(key, name, gave, got)
	local r, trip, a = found[key or ""], P.Trip(), asked()[key or ""]
	if trip and trip.key == key then return end -- (booked from the list: written down there)
	local net = (tonumber(gave) or 0) - (tonumber(got) or 0) -- (less the change)
	if not r or not (r.city or a) or net == 0 or net < 0 and not r.gave then return end
	if not r.gave and a then r.city, r.price = a.city, agreed(r, a) end
	net = math.max(net, -(r.gave or 0))
	P.Log(r.city, name, -net)
	r.gave = (r.gave or 0) + net
	r.paid = r.gave >= r.price
	fire()
end)

-- Their portal is up: a minute to click it. The game may hide which spell another player casts: then it is the long cast (ten
-- seconds; water and food take three) of the Mage I paid.
local began = {} -- [Mage's key] = when such a cast began
local function castBy(unit, spell)
	if W.Plain(unit) == nil or W.Plain(unit) == "player" then return nil end
	local name = W.UnitName(unit)
	local r = name and found[W.Key(name) or ""]
	if not r or not r.city then return nil end
	return r, P.CityOfSpell(spell), W.Num(spell) == nil
end
W.On("UNIT_SPELLCAST_START", function(unit, _, spell)
	local r = castBy(unit, spell)
	if r then began[r.key] = W.Now() end
end)
W.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
	local r, c, hidden = castBy(unit, spell)
	if not r then return end
	local long = W.Now() - (began[r.key] or W.Now())
	began[r.key] = nil
	if c and r.city == c[2] or hidden and r.paid and long >= 6 then
		r.upTill = W.Now() + 60
		W.Sound("found")
		fire()
	end
end)

-- Through it: out of their group, as after a booked trip (Settings: Leave group after paying).
local function leave(r)
	if W.db.autoLeave == false or P.Active() or W.RideActive() or not W.InGroupWith(r.key) then return end
	if W.InCombat() then return W.AfterCombat(function() leave(r) end) end
	W.LeaveGroup()
end
W.OnLogin(function()
	W.Every(1, function()
		local here
		for _, r in pairs(found) do
			if r.paid and r.city and W.InGroupWith(r.key) then
				here = here or W.DestHere() or ""
				if W.SamePlace(here, r.city) then
					local out = not r.grouped
					r.city, r.price, r.want, r.gave, r.paid, r.upTill, r.grouped = nil, nil, nil, nil, nil, nil, true
					if out then W.After(3, function() W.Safe("leave", leave, r) end) end
					fire()
				end
			end
		end
	end)
end)
