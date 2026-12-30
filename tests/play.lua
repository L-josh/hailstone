-- lua5.1 tests/play.lua <session file> [--all]: plays a session of typed commands in the small game, for a player who
-- only sees what the screen shows. The guide is tests/PLAY.md, the work is done in tests/lib/play.lua.
local dir = (arg and arg[0] or "tests/play.lua"):gsub("\\", "/"):match("^(.*)/[^/]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local path, all
for _, a in ipairs(arg) do
	if a == "--all" then all = true elseif a:find("^%-%-") then io.write("?? unknown flag " .. a .. " (there is only --all)\n") os.exit(2) else path = path or a end
end
local f = path and io.open(path, "r")
if not f then
	io.write(path and "?? cannot read " .. path .. "\n" or "lua5.1 tests/play.lua <session file> [--all]   (commands: tests/PLAY.md)\n")
	os.exit(2)
end
local lines = {}
for line in f:lines() do lines[#lines + 1] = (line:gsub("\r", ""):gsub("^\239\187\191", "")) end
f:close()
require("lib.play")(lines, all, dir)
