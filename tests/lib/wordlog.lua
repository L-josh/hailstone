-- HAIL_WORDS=<file>: the tests of the window also note every word the addon asks a translation for ("K"), and every text seen on
-- screen that did not come from one ("T"), and every text with the room it has ("F": font size, width, lines). tools/words.py heard and
-- tools/fit.py read them.
return function(T)
	local H, path = T.H, os.getenv("HAIL_WORDS")
	if not path or H.wordLog then return end
	H.wordLog = true
	local keys, given, texts = {}, {}, {}
	local file = assert(io.open(path .. "." .. tostring({}):gsub("%W", ""), "w"))
	local function key(k) if type(k) == "string" and not keys[k] then keys[k] = true file:write("K\t", (k:gsub("\n", "\\n")), "\n") file:flush() end end
	local function out(s) if type(s) == "string" then given[s] = true end return s end
	H.onClient = function(c)
		local W = c.W
		local mt = W and W.L and getmetatable(W.L)
		if not mt then return end
		mt.__index = function(_, k) key(k) return out(k) end
		local lf, plural, lc = W.Lf, W.Plural, W.LC
		W.Lf = function(k, ...) key(k) return out(lf(k, ...)) end
		W.Plural = function(n, one, many, ...) key(one) key(many) return out(plural(n, one, many, ...)) end
		W.LC = function(ctx, k) key(ctx .. ": " .. k) return out(lc(ctx, k)) end
	end
	local S, rooms = H.state, {}
	H.onLook = function(c)
		for _, o in ipairs(c.widgets) do
			local s = S[o]
			if s.otype == "FontString" and s.text and s.text ~= "" and (s.w or #s.points > 1) and H.visible(o) then
				local r, k = H.rect(o), o:GetEffectiveScale()
				local size = s.font and s.font.size or 12
				local lines = s.wrap == false and 1 or math.max(1, math.floor((s.h or 0) / (size * 1.2) + 0.2))
				if s.wrap ~= false and not s.h then lines = 0 end -- (as many as it takes)
				local button = S[s.parent] and S[s.parent].otype == "Button" and s.parent.Set and 1 or 0
				local line = ("F\t%g\t%d\t%d\t%d\t%s"):format(size, r and r.w / k or 0, lines, button, (s.text:gsub("\n", "\\n")))
				if r and not rooms[line] then rooms[line] = true file:write(line, "\n") end
			end
		end
		for _, t in ipairs(c:visibleTexts()) do
			local bare = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "$")
			if not given[t] and not given[bare] and not texts[bare] then
				texts[bare] = true
				file:write("T\t", (bare:gsub("\n", "\\n")), "\n")
				file:flush()
			end
		end
	end
end
