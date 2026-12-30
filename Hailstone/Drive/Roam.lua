-- Module: Drive.Roam
-- Purpose: a Warlock who runs about and has no crew: open anyway, the place follows them, nobody is invited until enough
--   clickers are in the group (Net.Jobs calls them).
-- API: DR.Roam()          whether it is on
--      DR.SetRoam(bool)   kept for this character; while on, DR.SetOpen(true) needs no clickers. Takes a typed place away
--      DR.RoamHold()      on, and the crew is short: no rider is invited or summoned
--      DR.RoamWaiting()   open, and a rider I said yes to waits for clickers (time for W.Jobs.Call)
--      While the crew is short every request waits as a lead for the Warlock's yes. DR.Invite(c) is the yes: it takes the ride
--      and calls clickers by itself. DR.Remove(c, "drop") is the no.
-- The rider sees: the driver's row has wait = true (and state "busy") while there is no crew; W.ride.ritual.phase == "w"
--   while the ride waits for clickers. When the Warlock moved: W.ride.dest is the new place and W.ride.movedFrom the old one
--   (event RIDE_MOVED ride); a rider who does not want that cancels. Only a rider with Hailstone keeps the ride; any other is
--   told and let go, as when a driver leaves.
-- Wire: HJ (Net.Jobs' kind) by whisper to the rider: j1~M~<ride id>~<place>, j1~W~<ride id> (asked, I answer by hand)
-- Events: fires SETTINGS "drive.roam", RIDE_MOVED (ride)

local _, W = ...
local Mod = W.Module("Drive.Roam", { "Drive.Service" })
W.Drive = W.Drive or {}
local DR = W.Drive

local SETTLE = 15 -- seconds the new place must hold before a rider is told (a zone line, a road through a town)

function DR.Roam() return DR.db ~= nil and DR.char().roam == true end

function DR.SetRoam(on)
	local ch = DR.char()
	on = on and true or nil
	if ch.roam == on then return end
	ch.roam = on
	if on then ch.dest = "" end
	if DR.on then DR.AutoPauseCheck() end
	DR.SendConfig()
	W.Fire("SETTINGS", "drive.roam")
	DR.Changed()
end

function DR.RoamHold() return DR.Roam() and DR.IsCaptain() and DR.CrewShort() end

-- A request while there is no crew waits as a lead for my yes: DR.Invite(c), the row's own click. That takes the ride and calls
-- clickers (W.Jobs.Call). DR.Remove(c, "drop"), or no answer for DR.ROAM_ASK seconds, is a no.
DR.ROAM_ASK = 80 -- (the rider gives up after 90)
local asks = {} -- [rider's key] = { ride, c }

-- Drive.Net: this request is kept for my yes
--   So does one from a player who did not pay last time (DR.MustAsk), and from any rider with Hailstone while I answer each by hand:
--   their screen says "Asked" until then.
function DR.RoamAsks(key, buyer, ride, price, here)
	if DR.CrewRideKey(key) or not (DR.RoamHold() or DR.MustAsk(key) or ride.hail and not DR.opts().autoInvite) then return false end
	local c = DR.customers[key]
	if c and c.state == "queued" and not c.wuberRide and not DR.opts().autoInvite then DR.SetState(c, "lead") end -- (their whisper was here first)
	if c and c.state ~= "lead" and c.state ~= "done" then return false end
	if not (c and c.roamAsk and asks[key]) then
		c = DR.Lead(buyer, "WTB summon to " .. here .. " (Wuber)", "wuber")
		if not c then return false end
	end
	c.price, c.roamAsk = price, ride.id
	if ride.hail and not (asks[key] and asks[key].ride.id == ride.id) then W.SendTo(buyer, "HJ", "j1", "W", ride.id) end -- (they wait longer)
	asks[key] = { ride = ride, c = c }
	DR.Changed()
	return true
end

function DR.RoamCancel(key, id)
	local a = key and asks[key]
	if not a or a.ride.id ~= id then return false end
	asks[key] = nil
	if DR.customers[key] == a.c and a.c.state == "lead" then DR.Remove(a.c, "drop") end
	return true
end

-- My click on the row: yes.
function DR.RoamYes(c)
	local a = asks[c.key]
	asks[c.key], c.roamAsk, c.saidYes = nil, nil, true
	if a and a.c == c then DR.NetRequest(a.ride, true) else DR.Request(c.name, "manual", c.msg) end
	local now = DR.customers[c.key]
	if now and now.state == "queued" and DR.Roam() then W.Jobs.Call() end
	return now
end

W.Listen("DRIVE_REMOVED", function(c, why)
	local a = type(c) == "table" and asks[c.key]
	if not a or a.c ~= c then return end
	asks[c.key] = nil
	W.DeclineRequest(a.ride.id, why == "drop" and "declined" or why == "expired" and "noanswer" or "busy", a.ride.buyer)
end)

function DR.RoamWaiting()
	if not DR.IsOpen() or not DR.RoamHold() then return false end
	for _, c in pairs(DR.customers) do if c.state == "queued" then return true end end
	return false
end

local function hail(c) return c.wuberRide and c.wuberBuyer and c.hailRider == true end

-- Drive.Queue (DR.PlaceSweep): this rider booked the place I left. true: kept.
function DR.RoamKeeps(c) return DR.Roam() and c.state == "queued" and hail(c) end

-- told once the new place held (also from a town into the zone around it: that can be a long walk)
local function follow(c, here)
	if not here or not c.forPlace or W.SamePlace(c.forPlace, here) then
		c.placeOffAt = nil
		return
	end
	c.placeOffAt = c.placeOffAt or GetTime()
	if GetTime() - c.placeOffAt < SETTLE then return end
	if W.SendTo(c.wuberBuyer, "HJ", "j1", "M", c.wuberRide, here) then c.forPlace, c.station, c.askFor, c.placeOffAt = here, here, nil, nil end
end

-- the rider: my driver was asked and answers by hand
function Mod.asked(key, id)
	local r = W.ride
	if r and r.state == "requesting" and r.driverKey == key and r.id == id then r.slowYes = true end
end

-- the rider: my driver goes on from another place
function Mod.moved(key, id, place)
	local r = W.ride
	place = W.CleanDest(place or "")
	if not r or not W.RideActive() or r.driverKey ~= key or r.id ~= id or place == "" or W.SamePlace(place, r.dest)
		or (W.RIDE_RANK[r.state] or 0) < W.RIDE_RANK.accepted or (W.RIDE_RANK[r.state] or 0) >= W.RIDE_RANK.summoning then return end
	r.movedFrom, r.dest, r.destWire = r.movedFrom or r.dest, place, place
	W.Fire("RIDE", r)
	W.Fire("RIDE_MOVED", r)
end

-- riders waiting in the queue see why: "w" while there is no crew, "q" after
W.OnLogin(function()
	W.Every(2, function()
		if not DR.on or not DR.Roam() then return end
		local here = (DR.ServedPlaces() or {})[1]
		local want = DR.IsOpen() and DR.RoamHold() and "w" or "q"
		for _, c in pairs(DR.customers) do
			if c.state == "queued" and hail(c) then
				follow(c, here)
				if want == "w" or c.saidWait then
					c.saidWait = want == "w" or nil
					DR.KitchenSend(c, want)
				end
			end
		end
	end)
end)
