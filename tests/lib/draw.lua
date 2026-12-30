-- tests/lib/draw.lua: writes what a client's screen shows to a file that tools/draw.py makes into a picture.
return function(H, client, path)
	local S = H.state
	local out = assert(io.open(path, "wb"))
	local STR = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
	local LAY = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
	local function esc(v)
		if type(v) == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return ("\\u%04x"):format(c:byte()) end) .. '"' end
		if type(v) == "table" then
			local t = {}
			for i = 1, #v do t[i] = esc(v[i]) end
			return "[" .. table.concat(t, ",") .. "]"
		end
		return v == nil and "null" or tostring(v)
	end
	do
		local r = H.rect(client.env.UIParent)
		out:write('{"screen":"[', r.w, ",", r.h, ']"}\n')
	end
	local function clip(o)
		local p = S[o].parent
		while p do
			if S[p].clips then return H.rect(p) end
			p = S[p].parent
		end
	end
	for i, o in ipairs(client.widgets) do
		local s = S[o]
		local r = o.GetEffectiveAlpha and H.visible(o) and o:GetEffectiveAlpha() > 0.01 and H.rect(o)
		if r or s.otype == "Line" and H.visible(o) then -- (animations have no place)
			local f = s.kind == "frame" and o or s.parent
			local line
			if s.otype == "Line" and s.startPoint and s.endPoint then
				line = {}
				for _, p in ipairs({ s.startPoint, s.endPoint }) do
					local q = H.rect(p[2])
					local pt = p[1]
					local e = o:GetEffectiveScale()
					line[#line + 1] = q.l + (pt:find("LEFT") and 0 or pt:find("RIGHT") and 1 or 0.5) * q.w + (p[3] or 0) * e
					line[#line + 1] = q.b + (pt:find("BOTTOM") and 0 or pt:find("TOP") and 1 or 0.5) * q.h + (p[4] or 0) * e
				end
			end
			local c = clip(o)
			local fields = { i = i, kind = s.otype, strata = STR[f:GetFrameStrata()] or 3, level = f:GetFrameLevel(), layer = LAY[s.layer] or 0, sub = s.sublevel or 0,
				r = r and { r.l, r.b, r.w, r.h } or nil, tex = s.texture and tostring(s.texture), atlas = s.atlas, color = s.color, vertex = s.vertex, blend = s.blend, htile = s.htile or s.wrapH == "REPEAT" or nil, vtile = s.vtile or s.wrapV == "REPEAT" or nil, masked = s.masked, slice = s.slice, insets = s.insets, flags = s.font and s.font.flags, shadow = s.fontShadow,
				valign = s.justifyV, point = s.points and s.points[1] and s.points[1][1], top = S[o].parent == client.env.UIParent and o.GetFrameStrata and (o:GetName() or ""):find("^Hailstone") and o:GetName() ~= "HailstoneMinimapButton" and true or nil,
				coord = s.texCoord or s.coords or s.texcoord, text = s.text, size = s.font and s.font.size, font = s.font and s.font.path, ink = s.textColor or s.fontInk,
				just = s.justifyH, wrap = s.wrap ~= false, alpha = o:GetEffectiveAlpha(), templates = s.templates, line = line, thick = s.thickness,
				grey = s.desaturated, auto = s.otype == "FontString" and not s.w and #s.points < 2, disabled = s.enabled == false, clip = c and { c.l, c.b, c.w, c.h } or nil, selected = rawget(o, "selected"), scale = o:GetEffectiveScale() }
			local t = {}
			for k, v in pairs(fields) do t[#t + 1] = '"' .. k .. '":' .. esc(v) end
			out:write("{", table.concat(t, ","), "}\n")
		end
	end
	out:close()
end
