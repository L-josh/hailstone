-- tests/lib/play_eyes.lua: what a person sees on their screen, as text laid out where it stands, with a number on each
-- thing that can be clicked. For tests/lib/play.lua. Only what is drawn is read: no name or purpose from inside the addon.
return function(H)
	local S = H.state
	local E = {}
	local PX, ROW = 7, 7 -- screen pixels to a letter; how far apart two things on one line may stand

	---------------------------------------------------------------------------
	-- Words and pictures
	---------------------------------------------------------------------------

	local COIN = { ["UI-GoldIcon"] = "g", ["UI-SilverIcon"] = "s", ["UI-CopperIcon"] = "c" }
	local function short(name)
		name = tostring(name):gsub("\\", "/"):gsub("^.*/", ""):gsub("%.%a+$", "")
		return name
	end
	E.short = short
	-- the letters as they are drawn; second: written in red
	function E.words(t)
		local red = false
		t = tostring(t):gsub("|T(.-)|t", function(x)
			local n = short((x:match("^([^:]+)") or x))
			return COIN[n] or "<" .. n .. ">"
		end)
		t = t:gsub("|A:?([^:|]+).-|a", "<%1>")
		t = t:gsub("|c[fF][fF](%x%x)(%x%x)(%x%x)", function(r, g, b)
			if tonumber(r, 16) > 200 and tonumber(g, 16) < 90 and tonumber(b, 16) < 90 then red = true end
			return ""
		end)
		t = t:gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|n", "\n"):gsub("||", "|")
		return t, red
	end

	local function alpha(o) return o.GetEffectiveAlpha and o:GetEffectiveAlpha() or 1 end
	local function seen(c, o) return H.visible(o) and alpha(o) > 0.05 and H.rect(o) ~= nil and c:onScreen(o) end
	local function inScreen(c, r)
		local u = H.rect(c.env.UIParent)
		local x, y = r.l + r.w / 2, r.b + r.h / 2
		return x >= u.l and x <= u.l + u.w and y >= u.b and y <= u.b + u.h
	end
	local function rootOf(c, o)
		local up = c.env.UIParent
		while S[o].parent and S[o].parent ~= up do o = S[o].parent end
		return o
	end
	local function under(a, b) while a do if a == b then return true end a = S[a] and S[a].parent end return false end
	E.under = under

	-- the pictures of a frame itself, as names; what lights up under the mouse is left out
	local function pictures(f)
		local out, tick, box, faded = {}, nil, false, false
		for _, o in ipairs(S[f].children) do
			local s = S[o]
			if s.otype == "Texture" and s.layer ~= "HIGHLIGHT" and s.shown and alpha(o) > 0.05 then
				local n = s.atlas or s.texture
				if n then
					n = short(n)
					faded = faded or s.desaturated == true
					local cut = s.texCoord or s.coords or s.texcoord
					if n == "UI-MoneyIcons" and cut then n = "coin-" .. (cut[1] < 0.2 and "gold" or cut[1] < 0.45 and "silver" or "copper") end
					local low = n:lower()
					if low:find("checkmark") or low:find("checkbox%-check") then tick = n
					elseif low:find("checkbox") then box = true
					else out[#out + 1] = n end
				elseif s.color then out[#out + 1] = "" end
			elseif s.kind == "frame" and s.shown and s.otype == "Frame" and not s.mouse then
				for _, n in ipairs((pictures(o))) do out[#out + 1] = n end
			end
		end
		if tick and not box then out[#out + 1] = tick end -- (a mark by itself, not a tick in its box)
		return out, box and (tick and "on" or "off") or nil, faded
	end

	---------------------------------------------------------------------------
	-- Everything on the screen
	---------------------------------------------------------------------------

	local function clickable(s)
		if s.otype == "Button" or s.otype == "CheckButton" then return s.mouse ~= false end
		if s.otype == "EditBox" then return true end
		return s.mouse and s.scripts and (s.scripts.OnMouseUp or s.scripts.OnMouseDown) ~= nil
	end
	-- the words of a font string as they fit: cut with ... when the room is too small; lines when it wraps
	local function fitted(o, text)
		local cut = H.truncation(o)
		if cut and cut.need and cut.room and not text:find("\n") and not S[o].text:find("|A", 1, true) then
			text = text:sub(1, math.max(1, math.floor(#text * cut.room / cut.need) - 2)):gsub("%s+$", "") .. "..."
		end
		return text, cut ~= nil
	end

	-- { texts, things, bars, roots }: things = what takes a click, texts = words with their owner (a thing or nil)
	function E.scan(c)
		local env, out = c.env, { texts = {}, things = {}, bars = {}, roots = {}, by = {} }
		local skip = {}
		for _, n in ipairs({ "GameTooltip", "ItemRefTooltip", "TradeFrame", "WorldMapFrame", "DEFAULT_CHAT_FRAME", "UIErrorsFrame", "MinimapCluster" }) do
			if env[n] then skip[env[n]] = true end
		end
		local function root(o)
			local r = rootOf(c, o)
			if skip[r] or r == env.UIParent then return nil end
			if not out.roots[r] then out.roots[r] = true out.roots[#out.roots + 1] = r end
			return r
		end
		for _, f in ipairs(c.frames) do
			local s = S[f]
			if (clickable(s) or s.otype == "Slider") and seen(c, f) and inScreen(c, H.rect(f)) then
				local r = root(f)
				local box = H.rect(f)
				local whole = r and H.rect(r)
				-- (a sheet over most of a window is ground, not a thing to point at)
				if r and box.w >= 4 and box.h >= 4 and not (f ~= r and s.otype ~= "EditBox" and box.w * box.h > 0.3 * whole.w * whole.h and whole.w > 400) then
					if s.otype == "Slider" then out.bars[#out.bars + 1] = { f = f, root = r, r = box }
					else
						local it = { f = f, root = r, r = box, s = s, texts = {}, enabled = s.enabled ~= false }
						out.things[#out.things + 1] = it
						out.by[f] = it
					end
				end
			end
		end
		for _, o in ipairs(c.widgets) do
			local s = S[o]
			if s.otype == "FontString" and s.layer ~= "HIGHLIGHT" and type(s.text) == "string" and s.text:find("%S") and seen(c, o) and inScreen(c, H.rect(o)) then
				local r = root(o)
				if r then
					local t, red = E.words(s.text)
					local col = s.textColor
					local ink = red and "red"
					if col and not ink and not t:find("|c", 1, true) then
						local r1, g1, b1 = col[1], col[2], col[3]
						ink = r1 > 0.8 and g1 < 0.35 and b1 < 0.35 and "red" or g1 > 0.6 and r1 < 0.4 and b1 < 0.4 and "green" or math.max(r1, g1, b1) <= 0.62 and "dim" or nil
					end
					local own = S[o].parent
					while own and not out.by[own] do own = S[own] and S[own].parent end
					local it = { o = o, root = r, r = H.rect(o), full = t, ink = ink or nil, own = own and out.by[own] or nil }
					it.text, it.cut = fitted(o, t)
					if it.own then it.own.texts[#it.own.texts + 1] = it end
					out.texts[#out.texts + 1] = it
				end
			end
		end
		-- top to bottom, left to right
		local function order(a, b)
			local ya, yb = a.r.b + a.r.h / 2, b.r.b + b.r.h / 2
			if math.abs(ya - yb) > ROW then return ya > yb end
			if a.r.l ~= b.r.l then return a.r.l < b.r.l end
			return a.r.w < b.r.w
		end
		local function sorted(list) -- (the order above is no strict one: lines first, then along the line)
			table.sort(list, function(a, b) return a.r.b + a.r.h / 2 > b.r.b + b.r.h / 2 end)
			local line, last = 0, nil
			for _, x in ipairs(list) do
				local y = x.r.b + x.r.h / 2
				if not last or last - y > ROW then line, last = line + 1, y end
				x.line = line
			end
			for i, x in ipairs(list) do x.at = i end
			table.sort(list, function(a, b)
				if a.line ~= b.line then return a.line < b.line end
				if a.r.l ~= b.r.l then return a.r.l < b.r.l end
				return a.at < b.at
			end)
		end
		sorted(out.texts)
		sorted(out.things)
		for _, it in ipairs(out.things) do
			if #it.texts > 1 then table.sort(it.texts, function(a, b) return order(a, b) end) end
			local art, tick, faded = pictures(it.f)
			it.art, it.tick, it.faded = art, tick, faded
			if it.s.otype == "CheckButton" then it.tick = it.s.checked and "on" or "off" end
			it.box = it.s.otype == "EditBox"
			it.lit = rawget(it.f, "selected") == true or rawget(it.f, "on") == true and rawget(it.f, "line") ~= nil
				or type(rawget(it.f, "gold")) == "table" and S[rawget(it.f, "gold")] ~= nil and S[rawget(it.f, "gold")].shown
			local words = {}
			for _, t in ipairs(it.texts) do words[#words + 1] = t.full end
			it.label = table.concat(words, "  ")
		end
		-- a frame with neither words nor pictures is not seen
		for i = #out.things, 1, -1 do
			local it = out.things[i]
			if not it.box and #it.texts == 0 and #it.art == 0 then table.remove(out.things, i) out.by[it.f] = nil end
		end
		return out
	end

	-- What another window hides: the middle of this lies under something drawn over it.
	local GLASS = { "frame", "border", "edge", "shade", "shadow", "glow", "ring", "highlight", "vignette", "divider" }
	function E.covers(c)
		local list = {}
		for _, o in ipairs(c.widgets) do
			local s = S[o]
			if s.otype == "Texture" and s.layer ~= "HIGHLIGHT" and s.blend ~= "ADD" and (s.color or s.atlas or s.texture) and H.visible(o) and alpha(o) > 0.7 then
				local r = H.rect(o)
				local clear = s.color and (s.color[4] or 1) < 0.7 or s.vertex and (s.vertex[4] or 1) < 0.7
				local n = tostring(s.atlas or s.texture or ""):lower()
				if n:find("background") then n = "" end
				for _, g in ipairs(GLASS) do if n:find(g, 1, true) then clear = true end end
				if r and r.w >= 60 and r.h >= 18 and not clear then list[#list + 1] = { o = o, f = s.parent, r = r } end
			end
		end
		return list
	end
	local function key(f) return H.STRATA_RANK(f:GetFrameStrata()) * 1e5 + f:GetFrameLevel() end
	function E.hidden(covers, o)
		local r = H.rect(o)
		local f = S[o].kind == "frame" and o or S[o].parent
		local x, y, k = r.l + r.w / 2, r.b + r.h / 2, key(f)
		for _, v in ipairs(covers) do
			local q = v.r
			if x > q.l and x < q.l + q.w and y > q.b and y < q.b + q.h and key(v.f) > k and not under(v.f, f) then return v end
		end
	end

	---------------------------------------------------------------------------
	-- The picture in letters
	---------------------------------------------------------------------------

	local function where(r, box)
		local x, y = (r.l + r.w / 2 - box.l) / box.w, (r.b + r.h / 2 - box.b) / box.h
		local v, h = y > 0.67 and "top" or y < 0.33 and "bottom" or "middle", x < 0.33 and "left" or x > 0.67 and "right" or "middle"
		return v == h and "middle" or v .. " " .. h
	end
	E.where = where
	local function face(it)
		local a = {}
		for _, n in ipairs(it.art) do if n ~= "" and n:find("%a") and #a < 2 then a[#a + 1] = n end end
		return "<" .. (#a > 0 and table.concat(a, "+") or "plain picture") .. (it.tip and ', tooltip "' .. it.tip .. '"' or "") .. ">"
	end
	E.face = face

	function E.boxText(it)
		local v = it.s.text or ""
		local coin = ""
		for _, n in ipairs(it.art) do if n:lower():find("coin") then coin = " <" .. n .. ">" end end
		local numb = it.s.numeric and "number box" or "box"
		return ('%s "%s"%s%s%s'):format(numb, v, it.s.focus and "_ (cursor)" or "", coin, v == "" and it.label ~= "" and ", it says: " .. it.label or "")
	end

	-- one window's things as lines
	local function canvas(c, sc, root, covers, box)
		local cells, dots, bars = {}, {}, {}
		local function put(x, y, text) cells[#cells + 1] = { x = x, y = y, text = text } end
		for _, it in ipairs(sc.things) do
			if it.root == root and not E.hidden(covers, it.f) then
				local r = it.r
				local mark = (it.lit and "*" or "") .. (it.enabled and (it.faded and " (its picture is grey)" or "") or " (grey)")
				if it.box then put(r.l, r.b + r.h / 2, ("[%d %s]%s"):format(it.id, E.boxText(it), mark))
				elseif it.tick then put(r.l, r.b + r.h / 2, ("[%d (%s) %s]%s"):format(it.id, it.tick == "on" and "x" or " ", it.label, mark))
				elseif #it.texts == 1 then
					local t = it.texts[1]
					put(math.min(r.l + 40, t.x or r.l), t.r.b + t.r.h / 2, ("[%d %s]%s%s"):format(it.id, t.text, mark, t.ink and it.enabled and " (" .. (t.ink == "dim" and "grey" or t.ink) .. ")" or ""))
				elseif #it.texts == 0 then
					if r.w <= 16 and #it.art == 1 then dots[#dots + 1] = it
					else put(r.l, r.b + r.h / 2, ("[%d %s]%s"):format(it.id, face(it), mark)) end
				else it.first = true end
			end
		end
		for _, t in ipairs(sc.texts) do
			if t.root == root and not E.hidden(covers, t.o) and not (t.own and (t.own.tick or t.own.box or #t.own.texts == 1)) then
				local s, r = S[t.o], t.r
				local e = t.o:GetEffectiveScale()
				local w = math.min(r.w, (tonumber(t.o:GetStringWidth()) or r.w) * e)
				local x = s.justifyH == "RIGHT" and r.l + r.w - w or s.justifyH == "LEFT" and r.l or r.l + (r.w - w) / 2
				local head = ""
				if t.own and t.own.first then
					t.own.first = nil
					head = ("[%d]%s%s "):format(t.own.id, t.own.lit and "*" or "", t.own.enabled and "" or " (grey)")
					x = x - #head * PX
				end
				local lines = {}
				local room = s.wrap ~= false and H.textRoom(t.o)
				local most = room and math.max(12, math.floor(room * e / 6)) or 500
				for para in (t.text .. "\n"):gmatch("(.-)\n") do
					local cur = ""
					for word in para:gmatch("%S+") do
						if cur ~= "" and #cur + #word + 1 > most then lines[#lines + 1], cur = cur, word else cur = cur == "" and word or cur .. " " .. word end
					end
					lines[#lines + 1] = room and cur or para
				end
				local tall = (s.font and s.font.size or 12) * 1.25 * e
				local y0 = r.b + r.h / 2 + (#lines - 1) * tall / 2
				for i, l in ipairs(lines) do put(x, y0 - (i - 1) * tall, (i == 1 and head or "") .. l .. (t.ink and i == #lines and " (" .. t.ink .. ")" or "")) end
			end
		end
		for i, b in ipairs(sc.bars) do
			if b.root == root then
				local lo, hi = b.f:GetMinMaxValues()
				local v = b.f:GetValue()
				if hi > lo then bars[#bars + 1] = ("Scrollbar in the %s: %s"):format(where(b.r, box), v <= lo and ("at the top, %d more below"):format(hi - lo) or v >= hi and "at the bottom" or ("%d more above, %d more below"):format(v - lo, hi - v)) end
			end
		end
		table.sort(cells, function(a, b) if a.y ~= b.y then return a.y > b.y end return a.x < b.x end)
		local out, line, last = {}, nil, nil
		local lines = {}
		for i, x in ipairs(cells) do
			x.i = i
			if not last or last - x.y > ROW then line, last = {}, x.y lines[#lines + 1] = line end
			line[#line + 1] = x
		end
		for _, l in ipairs(lines) do
			table.sort(l, function(a, b) if a.x ~= b.x then return a.x < b.x end return a.i < b.i end)
			local s = ""
			for _, x in ipairs(l) do
				local at = math.max(0, math.floor((x.x - box.l) / PX))
				if #s > 0 then at = math.max(at, #s + 2) end
				s = s .. (" "):rep(at - #s) .. x.text
			end
			out[#out + 1] = "  " .. s
		end
		if #dots > 0 then
			local n = {}
			for _, d in ipairs(dots) do n[#n + 1] = d.id end
			table.sort(n)
			local runs, a, b = {}, nil, nil
			for i = 1, #n + 1 do
				if b and n[i] == b + 1 then b = n[i] else
					if a then runs[#runs + 1] = a == b and tostring(a) or a .. "-" .. b end
					a, b = n[i], n[i]
				end
			end
			out[#out + 1] = ("  (and %d small dots without a name, to hover or click: [%s])"):format(#dots, table.concat(runs, ", "))
		end
		for _, b in ipairs(bars) do out[#out + 1] = "  (" .. b .. ")" end
		return out
	end

	function E.windows(c, sc)
		local covers, up = E.covers(c), H.rect(c.env.UIParent)
		local list = {}
		for _, r in ipairs(sc.roots) do
			local box = H.rect(r)
			if box then list[#list + 1] = { f = r, r = box } end
		end
		table.sort(list, function(a, b)
			local ka, kb = key(a.f), key(b.f)
			if ka ~= kb then return ka > kb end
			return a.r.b > b.r.b
		end)
		-- a bar that lies inside the window is a part of it to the eye
		local big
		for _, x in ipairs(list) do if x.r.w > 700 then big = x end end
		for _, x in ipairs(list) do
			local a, b = x.r, big and big.r
			if big and x ~= big and a.h < 100 and a.l >= b.l and a.b >= b.b and a.l + a.w <= b.l + b.w and a.b + a.h <= b.b + b.h then
				for _, l in ipairs({ sc.texts, sc.things }) do for _, it in ipairs(l) do if it.root == x.f then it.root = big.f end end end
			end
		end
		local out = {}
		for _, x in ipairs(list) do
			local lines = canvas(c, sc, x.f, covers, x.r)
			if #lines > 0 then
				local kind = x.r.w > 700 and "WINDOW" or x.r.w < 60 and "ICON" or x.r.h < 100 and "BAR" or "POP-UP"
				out[#out + 1] = ("-- %s, %s of the screen --"):format(kind, where(x.r, up))
				for _, l in ipairs(lines) do out[#out + 1] = l end
			end
		end
		return out
	end
	return E
end
