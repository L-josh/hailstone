-- tests/lib/stub_ui.lua: the smallest UI the engine needs, for tests that run the engine alone.
--
-- The harness loads only the engine files of Hailstone.toc (nothing under UI/) and then this. It draws nothing: it
-- keeps whether the window is open and on which screen, and notes what the engine asked it to show:
--   client.toasts      { { text, kind, at } }   every W.UI.Toast
--   client.uiAsks      { { what, arg } }        every W.UI.ShowDrive / SelectTab / Show
-- W.Driver is only the "go online" switch the engine's commands call (UI/Driver/State.lua in Wuber).
return function(client, W)
	local now = function() return client.world.time end
	client.toasts, client.uiAsks = {}, {}
	local shown = false
	local UI = { state = { tab = "Ride", screens = {} } }
	W.UI = UI
	UI.stub = true

	local function note(what, arg) client.uiAsks[#client.uiAsks + 1] = { what = what, arg = arg } end
	function UI.IsShown() return shown end
	function UI.Toggle(show)
		if show == nil then show = not shown end
		show = show and true or false
		if show == shown then return end
		shown = show
		if W.FindLog and W.FindLog.Window then W.FindLog.Window(show) end
		W.Fire("PAGE")
	end
	function UI.Show(screen, arg)
		note("show", screen)
		UI.state.screen, UI.state.arg = screen or "home", arg
		UI.Toggle(true)
		return true
	end
	function UI.ShowDrive(screen) note("drive", screen) UI.state.tab = "Drive" UI.Toggle(true) return true end
	function UI.SelectTab(tab) note("tab", tab) UI.state.tab = tab return true end
	function UI.Toast(text, kind) client.toasts[#client.toasts + 1] = { text = text, kind = kind, at = now() } end
	function UI.ToastShowing() return false end
	function UI.Refresh() end
	function UI.RefreshNow() end

	local D = W.Driver or {}
	W.Driver = D
	function D.SetOnline(on, waitCrew)
		on = on and true or false
		local DR = W.Drive
		if not W.Char() or (on and DR.Lock and DR.Lock()) then return false end
		local ok, why = DR.SetOpen(on, on and waitCrew or nil)
		if on and not ok then UI.Toast(tostring(why), "warn") return false end
		return not (not on and ok == false and why == "member")
	end
	function D.SetPaused(on) W.Drive.SetPaused(on and true or false) return true end
	function D.Toggle() UI.Toggle() end

	-- the chat commands the engine answers itself (the UI owns the rest and the slash word)
	local env = client.env
	local function run(msg)
		local cmd, rest = tostring(msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
		cmd = cmd:lower()
		if cmd == "" then UI.Toggle()
		elseif cmd == "drive" then
			local a, b = rest:match("^(%S+)%s*(.*)$")
			if a and a:lower() == "ready" and W.SetReadyWord then W.SetReadyWord(b) else W.Safe("/hail drive", W.Drive.Command, rest) end
		elseif cmd == "eats" and W.Eats then W.Safe("eats", W.Eats.Command, rest)
		elseif cmd == "language" then W.Safe("language", W.Locale.Command, rest)
		elseif cmd == "perf" then W.Safe("perf", W.Perf.Command, rest)
		elseif cmd == "findlog" and rest:lower() == "clear" then W.FindLog.Clear()
		elseif cmd == "findlog" then W.FindLog.Print()
		else error("the stub UI has no command " .. cmd) end
	end
	local wuber = client.ns.Wuber == W
	rawset(env, wuber and "SLASH_WUBER1" or "SLASH_HAILSTONE1", wuber and "/wuber" or "/hail")
	env.SlashCmdList[wuber and "WUBER" or "HAILSTONE"] = run
	return UI
end
