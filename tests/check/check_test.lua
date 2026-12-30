-- The files as text: the static check (tools/check.lua), words that must not come back, and what a player can read.
local T = ...
local H, test, eq, ok = T.H, T.test, T.eq, T.ok
local root = H.root or "."

local function read(p)
	local f = assert(io.open(root .. "/" .. p, "rb"), p)
	local s = f:read("*a")
	f:close()
	return (s:gsub("\r\n", "\n"))
end
local function toc()
	local out = {}
	for l in read("Hailstone/Hailstone.toc"):gmatch("[^\n]+") do
		if l:find("%.lua%s*$") and not l:find("^#") then out[#out + 1] = "Hailstone/" .. l:gsub("\\", "/"):gsub("%s+$", "") end
	end
	return out
end
-- the code of a file, its comments blanked (a "--" inside a string stays)
local function lines(src)
	local out = {}
	for l in (src .. "\n"):gmatch("([^\n]*)\n") do
		local i, n, q = 1, #l, nil
		while i <= n do
			local c = l:sub(i, i)
			if q then
				if c == "\\" then i = i + 1 elseif c == q then q = nil end
			elseif c == '"' or c == "'" then q = c
			elseif l:sub(i, i + 1) == "--" then l = l:sub(1, i - 1) break end
			i = i + 1
		end
		out[#out + 1] = l
	end
	return out
end

test("check: tools/check.lua finds nothing wrong in the engine", function()
	local C = assert(loadfile(root .. "/tools/check.lua"))("--lib")
	local res = C.run(root)
	eq(table.concat(res.fails, "\n"), "", "failures")
end)

test("check: no code puts a named player first", function()
	local bad = {}
	for _, p in ipairs(toc()) do
		for i, l in ipairs(lines(read(p))) do
			local low = l:lower()
			for _, w in ipairs({ "founder", "iscreator", "isvig", "vigproof", "pioneer", "w.seeds", "wuberhelperdata", "directory" }) do
				if low:find(w, 1, true) then bad[#bad + 1] = p .. ":" .. i .. " " .. w end
			end
		end
	end
	eq(table.concat(bad, "\n"), "", "names that must not come back")
end)

-- (UI/Toasts.lua and Core/Import.lua name Wuber where the other addon is meant: both are on)
test("check: a player reads Hailstone, and no dots between words", function()
	local bad = {}
	local inCode = {} -- (a translation nobody asks for is never read)
	for _, p in ipairs(toc()) do
		if not p:find("/Locales/", 1, true) then
			for word in read(p):gmatch('"([^"\n]*)"') do inCode[word] = true end
		end
	end
	for _, p in ipairs(toc()) do
		local locale = p:find("/Locales/", 1, true)
		for i, l in ipairs(lines(read(p))) do
			if l:find("\194\183", 1, true) then bad[#bad + 1] = p .. ":" .. i .. " a middle dot" end
			local other = locale and (l:find('["Wuber is also on.', 1, true) or l:find('["Copied from Wuber', 1, true)) -- (their translations)
			for key in l:gmatch('L[Cf]?[%[%(]"([^"]*)"') do
				if key:find("[Ww]uber") and not p:find("UI/Toasts", 1, true) and not p:find("Core/Import", 1, true) and not other and (not locale or inCode[key]) then bad[#bad + 1] = p .. ":" .. i .. " " .. key end
				if key:find("\\194\\183", 1, true) then bad[#bad + 1] = p .. ":" .. i .. " a middle dot" end
			end
			if locale then -- the translation too
				local key, value = l:match('^%s*L%["(.-)"%]%s*=%s*(".*")')
				if value and not other and inCode[key] and value:find("[Ww]uber") and not value:find("[Hh]ailstone") then bad[#bad + 1] = p .. ":" .. i .. " " .. value end
			end
		end
	end
	eq(table.concat(bad, "\n"), "", "words")
end)
