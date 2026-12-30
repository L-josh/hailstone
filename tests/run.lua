-- Hailstone's tests. Run from anywhere:  lua5.1 tests/run.lua [filter] [flags]   (or tests/run.sh: all of them, six processes)
--
--   filter          only the tests whose name holds this text (no case)
--   --files=a,b     only these test files, named without tests/ and .lua (drive/queue_test); a folder name takes all in it
--   --all           also the slow files (tests/slow.txt); a file or folder named in --files is always played
--   --shard K/N     only every N-th test, from the K-th (tests/run.sh)
--   --list          names the tests and runs none: "<file><tab><name>"
--   --times         each PASS and FAIL line starts with the seconds it took
--
-- Every scenario plays in the small game of harness.lua: game windows (clients) for drivers and riders, each with the
-- addon loaded from its TOC into an environment of its own, one shared world (channels, whispers, groups, summons,
-- trades) and a clock. The engine runs alone: tests/lib/stub_ui.lua stands in for the UI (HAIL_UI=1 loads the real one).
-- Every tests/<folder>/*_test.lua is found by itself; it gets the helpers below as one table (...).
-- Most of it comes from Wuber's own suite (GPL-3.0).

local dir = (arg and arg[0] or "tests/run.lua"):gsub("\\", "/"):match("^(.*)/[^/]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local S = H.state

local filter, only, shardK, shardN, listing, timing, all
do
	local i = 1
	while arg and arg[i] do
		local a = arg[i]
		if a:match("^%-%-files=") then
			only = {}
			for part in a:sub(9):gmatch("[^,]+") do only[(part:gsub("\\", "/"):gsub("%.lua$", ""):gsub("/$", ""))] = true end
		elseif a:match("^%-%-shard") then
			local v = a:match("^%-%-shard=(.+)$")
			if not v then i = i + 1 v = arg[i] end
			shardK, shardN = tostring(v):match("^(%d+)/(%d+)$")
			shardK, shardN = assert(tonumber(shardK), "--shard K/N"), tonumber(shardN)
		elseif a == "--all" then all = true
		elseif a == "--list" then listing = true
		elseif a == "--times" then timing = true
		elseif a:match("^%-%-") then error("unknown flag " .. a)
		elseif a ~= "" then filter = a:lower() end
		i = i + 1
	end
end

local passed, failed, seen, part = 0, 0, 0, "?"
local BASE_TEXT = { metrics = H.textMetrics, pixels = H.TEXT_PIXELS, hold = H.ALPHA_HOLD }

-- A text that could not be filled (a format key with the wrong arguments, a translation that does not fit its English)
-- fails the test: Core/Locale.lua notes each in W.Locale.fallbacks. A test that breaks a line on purpose empties it.
local function localeFallbacks()
	local out = {}
	for _, client in ipairs(H.made or {}) do
		local Lc = client.W and client.W.Locale
		if type(Lc) == "table" and type(Lc.fallbacks) == "table" then
			for _, key in ipairs(Lc.fallbacks) do out[#out + 1] = tostring(client.player and client.player.name) .. ": " .. key end
		end
	end
	return out
end

-- One test's body: ok, or false and why. Anything on tools/forbidden.lua that addon code touched fails it too, even when
-- the addon swallowed the error.
local function runOne(fn)
	local ok, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end)
	local left = H.forbiddenLeft()
	if ok and #left > 0 then
		ok, err = false, "forbidden in this client (tools/forbidden.lua), raised during the test:\n" .. table.concat(left, "\n")
	end
	local fell = localeFallbacks()
	if ok and #fell > 0 then
		ok, err = false, "W.Lf or W.Plural fell back (Core/Locale.lua: the text could not be filled):\n" .. table.concat(fell, "\n")
	end
	return ok, err
end

local function test(name, fn)
	if filter and not name:lower():find(filter, 1, true) then return end
	seen = seen + 1
	if shardN and (seen - 1) % shardN ~= shardK - 1 then return end
	if listing then io.write(part, "\t", name, "\n") return end
	H.textMetrics, H.TEXT_PIXELS, H.ALPHA_HOLD = BASE_TEXT.metrics, BASE_TEXT.pixels, BASE_TEXT.hold
	H.testName = name
	local t0 = os.clock()
	local ok, err = runOne(fn)
	H.textMetrics, H.TEXT_PIXELS, H.ALPHA_HOLD = BASE_TEXT.metrics, BASE_TEXT.pixels, BASE_TEXT.hold
	H.release()
	if seen % 8 == 0 then collectgarbage("collect") end
	local secs = timing and ("%6.2f  "):format(os.clock() - t0) or ""
	if ok then passed = passed + 1 print(secs .. "PASS  " .. name)
	else
		failed = failed + 1
		print(secs .. "FAIL  " .. name .. "   (" .. part .. ")\n      " .. tostring(err):gsub("\n", "\n      "))
	end
	io.stdout:flush()
end

local function eq(got, want, what)
	if got ~= want then error((what or "value") .. ": expected " .. tostring(want) .. ", got " .. tostring(got), 2) end
end

local function ok(cond, what)
	if not cond then error(what or "condition is false", 2) end
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

local function list(t, sep)
	local out = {}
	for _, v in ipairs(t) do out[#out + 1] = tostring(v) end
	return table.concat(out, sep or "; ")
end

---------------------------------------------------------------------------
-- The cast
---------------------------------------------------------------------------

local ANITA, TESTCHAR, BOB = "Anita Lift", "Wuber TestCharacter", "Bob Stone"
local ANA, BEA, CAL = "Ana Smith", "Bea Jones", "Cal Brown"

-- The rider UI (old UI.lua; UI/*.lua after the restructure): its files are in Wuber's TOC
-- and exist (tests/lib/files.lua). Wuber always ships it, so the test "HAVE_UI is true"
-- below FAILS the suite when it is missing or does not load: the tests that check
-- `if HAVE_UI` must never skip silently (REFACTOR-MAP fact 3).
local F = H.F
local HAVE_UI = F.has("UI")
local HAVE_RR = H.exists(H.ADDONS.RitualRides .. "/RitualRides.toc") -- the stand-in in tests/fixtures/addons/OldDriver

local function newWorld(opts) return H.NewWorld(opts) end

local netOnly -- (below)

-- A Warlock driving with the addon's own driver mode (Driver.lua), at Ratchet.
local function driver(w, name, opts)
	opts = opts or {}
	local c = w:addClient(name or ANITA, { spot = opts.spot or "Ratchet", class = "WARLOCK", channels = opts.channels,
		secrets = opts.secrets, openMap = opts.openMap, allowMissing = not HAVE_UI or opts.addonDirs ~= nil, addonDirs = opts.addonDirs,
		roundOne = opts.roundOne, mooLoaded = opts.mooLoaded, saved = opts.saved, faction = opts.faction, prepare = opts.prepare,
		lockEngine = opts.netOnly or opts.lockEngine, loadRR = opts.loadRR, shards = opts.shards, simple = opts.simple,
		locale = opts.locale, languageOn = opts.languageOn, realm = opts.realm, version = opts.version })
	if c.W and c.W.Char and opts.frontDoor ~= false then c.W.Char().frontDoor = true end
	if opts.netOnly then netOnly(c) end
	return c
end

local function rider(w, name, opts)
	opts = opts or {}
	local c = w:addClient(name or TESTCHAR, { spot = opts.spot or "Orgrimmar", class = opts.class or "MAGE", channels = opts.channels,
		money = opts.money or 100000, secrets = opts.secrets, openMap = opts.openMap, screenW = opts.screenW, screenH = opts.screenH,
		physH = opts.physH, allowMissing = not HAVE_UI or opts.addonDirs ~= nil, addonDirs = opts.addonDirs, roundOne = opts.roundOne,
		mooLoaded = opts.mooLoaded, saved = opts.saved, faction = opts.faction, prepare = opts.prepare, version = opts.version, simple = opts.simple,
		locale = opts.locale, languageOn = opts.languageOn, realm = opts.realm, noPopups = opts.noPopups })
	if c.W and c.W.Char and opts.frontDoor ~= false then c.W.Char().frontDoor = true end
	return c
end

-- the network comes up (channel joins wait for the game's own channels)
local function settle(w, s) w:advance(s or 15) end

-- A driver run by Net alone (Wuber 1.x's driver mode): requests wait in W.incoming for
-- W.AcceptRequest. Wuber 2.0's engine takes riders by itself (SPEC3 decision 2), so the tests
-- of Net's own request / accept / whisper protocol lock the engine off (client option
-- lockEngine) and give Net a plain beacon, as Driver.lua 1.x did.
netOnly = function(c)
	c.netOnly = true
	local W, env = c.W, c.env
	ok(c.lockEngine, "netOnly needs the client made with lockEngine = true")
	W.SetLocalDriver(function()
		if W.Char().drive ~= true then return nil end
		local m = env.C_Map.GetBestMapForUnit("player")
		local pos = m and env.C_Map.GetPlayerMapPosition(m, "player")
		local sub = env.GetSubZoneText()
		return { dest = (sub ~= "" and sub) or env.GetZoneText(), mapID = m, x = pos and pos.x, y = pos and pos.y,
			price = W.Char().price or W.MIN_PRICE, service = W.Char().service or W.Me(), state = "open", team = 1, seats = 4 }
	end)
	return c
end

local function goOffline(c)
	if c.netOnly then c.W.SetDriving(false) else c.W.Driver.SetOnline(false) end
end

local function goOnline(c, opts)
	opts = opts or {}
	local W = c.W
	if opts.price then W.Char().price = opts.price end
	if opts.service then W.Char().service = opts.service end
	if c.netOnly then
		ok(W.SetDriving(true) ~= false, "the Net-only driver could not go online")
		c.world:advance(opts.wait or 3)
		return
	end
	local okc = W.Driver.SetOnline(true)
	ok(okc ~= false, "the driver could not go online")
	c.world:advance(opts.wait or 3)
end

-- Nothing the game forbids happened, no Lua error was raised or swallowed.
local function clean(w, opts)
	opts = opts or {}
	if H.taint then for _, c in ipairs(w.clients) do H.taint.scan(c) end end -- the taint guard (tests/fakegame/taint-allow.lua)
	-- (decisions K) a blocked action handed to the game's error handler (at most once in 30 s) is not a Lua error
	local errs = {}
	for _, e in ipairs(w.errors) do
		if not tostring(e):find("errorhandler: Hailstone: the game blocked ", 1, true) then errs[#errs + 1] = e end
	end
	eq(#errs, 0, "Lua errors (" .. list(errs, "\n") .. ")")
	if not opts.violations then eq(#w.violations, 0, "violations (" .. list(w.violations, "\n") .. ")") end
	for path, kind in pairs(w.missingFiles) do error("a " .. kind .. " file that doesn't exist: " .. path) end
	for _, c in ipairs(w.clients) do
		if c.W then
			eq(c.W.lastError, nil, c.player.name .. " W.lastError")
		end
		if c.RR then eq(c.RR.lastError, nil, c.player.name .. " RR.lastError") end
		if not opts.throttled then eq(c.throttled or 0, 0, c.player.name .. " addon messages throttled by the game") end
	end
	for _, e in ipairs(w.addonLog) do
		ok(#e.text <= 255, "addon message over 255 bytes")
	end
end

-- every message of a kind (Wuber's) from a player
local function msgs(w, kind, from, chat) return w:messages(kind, from, chat) end

local function fields(e)
	local out = {}
	for f in (e.text .. "~"):gmatch("(.-)~") do out[#out + 1] = f end
	return out
end

---------------------------------------------------------------------------
-- UI helpers (agent UI's window; tests that need it fail with a clear message without it)
---------------------------------------------------------------------------

local function needUI(c)
	ok(HAVE_UI, "Wuber's UI files (UI.lua or UI/*.lua) are not in the TOC")
	ok(c.W.UI and type(c.W.UI.Show) == "function", "W.UI.Show is missing")
end

-- the visible secure buttons of a client and their macro texts
local function secureShown(c)
	local out = {}
	for _, f in ipairs(c:secureButtons()) do
		if H.visible(f) then out[#out + 1] = f end
	end
	return out
end

-- Rider: open Confirm for the driver and click Request where it is drawn.
local function openConfirm(r, key)
	needUI(r)
	r.W.UI.Show("confirm", key)
	r.world:advance(2.5) -- the first open plays a splash (about 1.8 s) over the window
end

-- Clicks the Request pill where it is drawn. If its label is wrong (see the label test),
-- clicks where the pill is anyway, so the rest of the flow is still tested.
local function clickRequest(r)
	if #r:findText("^Request") > 0 then return r:clickText("^Request", { pattern = true }) end
	r.requestLabelWrong = true
	local b = r.env.WuberRequestButton
	ok(b and H.visible(b), "no Request pill and no WuberRequestButton (" .. list(r:visibleTexts()) .. ")")
	return r:clickOn(b)
end

local function requestVia(r, key)
	openConfirm(r, key)
	return clickRequest(r)
end

-- Driver (Driver.lua): the request card's Accept, clicked; falls back to nothing.
-- (SPEC3 2.1: a Warlock who never set up driving sees a welcome; the 1.x tests want the
-- console, so the wizard counts as done)
local function openDrive(d)
	local D = d.W.Driver
	if d.W.Char and d.W.Drive then d.W.Char().wizard = true end
	if d.W.UI and type(d.W.UI.Toggle) == "function" and HAVE_UI then
		d.W.UI.Toggle(true)
		d.world:advance(2.5)
		-- the tab's label is W.L["Drive"] (UI/Window.lua tabButton): "Fahren" on a German client
		d:clickText(d.W.L and d.W.L["Drive"] or "Drive")
	else
		if not (D.window and D.window:IsShown()) then D.Toggle() end
	end
	d.world:advance(1)
end

-- GO ONLINE is the console's Open / Close pill; a click where it is drawn (the
-- secure WuberGoButton lies over it while going online also posts the advert)
local function clickGo(d)
	local ui = d.W.Driver and d.W.Driver.ui
	local pill = ui and ui.console and ui.console.open
	ok(pill and H.visible(pill), "the console's Open pill (" .. list(d:visibleTexts()) .. ")")
	return d:clickOn(pill)
end

local function driverAccept(d)
	openDrive(d)
	d:clickText("Accept")
	d.world:advance(1)
end

-- The driver takes the first (or i-th) request. Wuber 2.0's engine takes riders by itself
-- (SPEC3 decision 2: no Accept card); before it is active, Driver.Accept (1.x) or Net's own
-- W.AcceptRequest plus an invite do it.
local function take(d, i)
	local W = d.W
	local inc = W.incoming and W.incoming[i or 1]
	if type(i) == "string" then
		inc = nil
		for _, x in ipairs(W.incoming or {}) do if x.buyerKey == i then inc = x end end
	end
	if W.engine then d.world:advance(2) return inc end
	if not inc then return nil end
	if W.Driver and type(W.Driver.Accept) == "function" then
		W.Driver.Accept(inc.id)
	else
		W.AcceptRequest(inc.id, 5, W.Str(inc.buyer))
		d.world:invite(d, W.Str(inc.buyer))
	end
	return inc
end

local function rideState(r) return r.W.ride and r.W.ride.state end

local function whispersTo(w, name, how)
	return w:whispersTo(name, how)
end


local function readFile(path)
	local f = io.open(path, "rb")
	if not f then return nil end
	local t = f:read("*a")
	f:close()
	return t
end

local function assertLocked(c)
	local W = c.W
	local DR = W.Drive
	ok(DR, c.player.name .. ": W.Drive missing")
	if type(DR.Lock) == "function" then eq(DR.Lock(), "rr", c.player.name .. " DR.Lock()") end
	if type(DR.Active) == "function" then eq(DR.Active() and true or false, false, c.player.name .. " DR.Active() while RR 1.4.1 is loaded") end
	eq(W.engine, nil, c.player.name .. ": W.engine set while RR 1.4.1 drives")
	local b = rawget(c.env, "WuberDriveButton")
	ok(not (b and H.visible(b)), c.player.name .. ": WuberDriveButton shown while locked")
	for _, e in ipairs(c.world.addonLog) do
		ok(not (e.prefix == "WUBERT" and e.from == c.player.name), c.player.name .. " sent a WUBERT message while locked: " .. e.text)
	end
end

local function rrTeam(w, opts)
	opts = opts or {}
	local cs = {}
	for i, n in ipairs({ ANA, BEA, CAL }) do
		cs[i] = w:addClient(n, { spot = opts.spot or "Ratchet", class = "WARLOCK", loadRR = "1.4.1", allowMissing = not HAVE_UI })
	end
	for _, c in ipairs(cs) do assertLocked(c) end
	if opts.grouped ~= false then w:group({ ANA, BEA, CAL }) end
	w:advance(1)
	if opts.named ~= false then for _, c in ipairs(cs) do c:slash("/rr team") end end
	w:advance(1)
	if opts.open ~= false then cs[1]:slash("/rr on") end
	return cs
end

local function rrNeeded() ok(HAVE_RR, "Ritual Rides 1.4.0 (RitualRides/Wuber.lua) not found") end

local function checkSecure(c)
	for _, f in ipairs(c:secureButtons()) do
		local s = S[f]
		local parent = s.parent
		ok(parent == c.env.UIParent, "a secure button must be parented to UIParent (" .. tostring(f) .. ")")
		ok(s.clicks and not s.clicks.AnyDown and not s.clicks.LeftButtonDown, "a secure button registered for down clicks fires twice")
		eq(s.attrs.useOnKeyDown, false, "useOnKeyDown attribute on " .. tostring(f))
		for _, p in ipairs(s.points) do
			local rel = p.rel
			while rel do
				ok(rel == c.env.UIParent or S[rel].parent == nil or S[rel].isUIParent or not (S[rel].name == "WuberFrame"),
					"a secure button anchored to the Wuber window")
				rel = nil
			end
		end
	end
end

local function pins(c)
	local out = {}
	local canvas = c.mapCanvas
	for _, f in ipairs(c.frames) do
		if S[f].parent == canvas and rawget(f, "key") and H.visible(f) then out[#out + 1] = f end
	end
	return out
end

local function pinAt(c, pin)
	local canvas = c.mapCanvas
	local cr, pr = H.rect(canvas), H.rect(pin)
	return (pr.l + pr.w / 2 - cr.l) / cr.w, (cr.b + cr.h - (pr.b + pr.h / 2)) / cr.h
end

local CHECK = assert(loadfile(dir .. "/../tools/check.lua"))("--lib")
local contract = dofile(dir .. "/lib/contract.lua")({ newWorld = newWorld, rider = rider, eq = eq, ok = ok, list = list,
	readFile = readFile, H = H, S = S, dir = dir })

local T = { H = H, S = S, test = test, testOutside = test, runOne = runOne, eq = eq, ok = ok, count = count, list = list,
	newWorld = newWorld, driver = driver, rider = rider, settle = settle, clean = clean, netOnly = netOnly,
	goOnline = goOnline, goOffline = goOffline, msgs = msgs, fields = fields, needUI = needUI, secureShown = secureShown,
	openConfirm = openConfirm, clickRequest = clickRequest, requestVia = requestVia, openDrive = openDrive, clickGo = clickGo,
	driverAccept = driverAccept, take = take, rideState = rideState, whispersTo = whispersTo, readFile = readFile,
	assertLocked = assertLocked, rrTeam = rrTeam, rrNeeded = rrNeeded, checkSecure = checkSecure, pins = pins, pinAt = pinAt,
	CHECK = CHECK, HAVE_UI = HAVE_UI, HAVE_RR = HAVE_RR, dir = dir, root = H.root, contract = contract,
	TESTCHAR = TESTCHAR, ANITA = ANITA, BOB = BOB, ANA = ANA, BEA = BEA, CAL = CAL }

local slow = {}
if not all then for name in readFile(dir .. "/slow.txt"):gmatch("[^\r\n]+") do slow[name] = true end end

for _, path in ipairs(H.listFiles(dir)) do
	local folder = path:match("([^/\\]+)$")
	if not folder:find("%.") and folder ~= "lib" and folder ~= "fixtures" and folder ~= "out" and folder ~= "fakegame" then
		for _, file in ipairs(H.listFiles(dir .. "/" .. folder, "lua")) do
			local name = file:gsub("\\", "/"):match("([^/]+)%.lua$")
			part = folder .. "/" .. name
			if name:find("_test$") and (only and (only[part] or only[folder]) or not only and not slow[part]) then assert(loadfile(file))(T) end
		end
	end
end

if not listing then print(("\n%d passed, %d failed"):format(passed, failed)) end
os.exit(failed == 0 and 0 or 1)
