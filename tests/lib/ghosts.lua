-- tests/lib/ghosts.lua: players who play without a window of their own.
--   local V = dofile(T.dir .. "/lib/ghosts.lua")
--   V.online(w, "Bob Stone")   that name plays: a whisper to it arrives and is never answered. (Without it the game says
--                              "No player named", and the row of a driver whose whispers bounce goes, rightly.)
--   V.beacon(o)                the text of a driver's D; o: dest, price, service, state, team, seats, ver, ahead, queue, count,
--                              f = { [field number] = value } for any other
--   V.say(w, r, name, o)       r hears that D from name, by whisper (o.chat = "CHANNEL": everybody on the channel does)
local V = {}

function V.online(w, name)
	local function plain(s) return tostring(s):lower():gsub("[%s%-]+", " ") end
	if not w.ghosts then
		w.ghosts = {}
		local real = w.sendAddon
		w.sendAddon = function(self, c, prefix, text, chat, target, ...)
			if chat == "WHISPER" and w.ghosts[plain(target)] then
				self.addonLog[#self.addonLog + 1] = { prefix = prefix, text = text, chatType = chat, target = target, from = c.player.name, result = 0 }
				return 0
			end
			return real(self, c, prefix, text, chat, target, ...)
		end
	end
	w.ghosts[plain(name)] = true
end

local CODES = { ["EU-PvE"] = "A", ["EU-PvP"] = "B", ["EU-RP"] = "C", ["EU-RPPvP"] = "D", ["EU-HC"] = "E",
	["US-PvE"] = "F", ["US-PvP"] = "G", ["US-RP"] = "H", ["US-RPPvP"] = "I", ["US-HC"] = "J" }

function V.beacon(o)
	o = o or {}
	local f = {}
	for i = 1, 34 do f[i] = "" end
	f[1], f[2], f[3], f[4] = o.dest or "Ratchet", "1413", "500", "500"
	f[5], f[6], f[7], f[8] = tostring(o.price or 5000), o.service or "", o.state or "open", tostring(o.team or 1)
	f[9], f[11], f[13], f[14], f[16] = tostring(o.seats or 4), o.ver or "2.9.33", tostring(o.queue or 0), "1", "1"
	f[22] = tostring(o.count or "")
	for i, v in pairs(o.f or {}) do f[i] = tostring(v) end
	return "D~1~" .. table.concat(f, "~")
end

function V.say(w, r, name, o)
	o = o or {}
	if not w:player(name) then V.online(w, name) end
	local chat = o.chat or "WHISPER"
	w:inject(name, V.beacon(o), chat, chat == "WHISPER" and r or nil)
end

-- a D as the old channel tests write it
function V.hear(w, r, name, o)
	o = o or {}
	local f = { [29] = o.rs == nil and CODES[r.W.Ruleset() or ""] or o.rs or "", [26] = o.order }
	V.say(w, r, name, { price = o.price, service = "Svc", ver = o.ver or "2.9.6", count = o.count, chat = o.chat or "CHANNEL", f = f })
	w:advance(0.5)
end

return V
