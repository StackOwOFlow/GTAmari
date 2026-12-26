-- What goes in the zip: tools/package.ps1 takes every file in mod/, the plugin, the README, the changelog and the licences.
-- Run offline: lua tools/test.lua
local settings = dofile("mod/core/settings.lua")
local goal = dofile("mod/core/goal.lua")
local size = dofile("mod/core/size.lua")

local function read(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local text = f:read("a")
  f:close()
  return text
end

local function files()
  local windows = package.config:sub(1, 1) == "\\"
  local list = io.popen(windows and "cd mod && dir /b /s /a-d" or "cd mod && find . -type f")
  local out = {}
  for line in list:lines() do
    local name = line:gsub("\r$", ""):gsub("\\", "/"):gsub("^%./", ""):gsub("^.*/mod/", "")
    out[#out + 1] = name
  end
  list:close()
  return out
end

test("package: mod/ has only the mod's own kinds of files, so no settings file or log goes in the zip", function()
  local n = 0
  for _, name in ipairs(files()) do
    n = n + 1
    ok(name:find("%.lua$") or name:find("%.wav$") or name == "manifest.ini", "not for the zip: " .. name)
  end
  ok(n > 10, "found only " .. n .. " files")
end)

test("package: every module and sound the mod uses is in mod/", function()
  local modules = 0
  for _, name in ipairs(files()) do
    if name:find("%.lua$") then
      for wanted in read("mod/" .. name):gmatch('require%("([%w_%.]+)"%)') do
        modules = modules + 1
        ok(read("mod/" .. wanted:gsub("%.", "/") .. ".lua"), name .. " needs " .. wanted)
      end
    end
  end
  ok(modules > 8, "found only " .. modules .. " requires")
  for _, s in ipairs({"pop1", "pop2", "pop3", "pop4", "pop5", "pop6", "thud1", "thud2", "thud3", "thud4", "thud5", "thud6",
      "crash", "goal", "over"}) do
    ok(read("mod/" .. s .. ".wav"), s .. ".wav is missing")
  end
end)

test("package: the README and the changelog say what the mod does", function()
  local readme, manifest = read("README.md"), read("mod/manifest.ini")
  for k, v in pairs(settings.DEFAULTS) do
    if type(v) == "boolean" then v = v and "on" or "off" end
    ok(readme:find("| `" .. k .. "` | `" .. v .. "` |", 1, true), "README: " .. k .. " = " .. v)
  end
  for _, l in ipairs(goal.LEVELS) do ok(readme:find(l.size .. " m", 1, true), "README: the goal of " .. l.size .. " m") end
  ok(readme:find("2 m in " .. goal.clock(goal.LEVELS[1].time), 1, true), "README: the first clock")
  ok(readme:find(string.format("(%d%%)", math.floor(size.GATE * 100 + 0.5)), 1, true), "README: the size gate")
  ok(readme:find("ViceHook](https://github.com/0x000NULL/vicehook) " .. manifest:match("min_vicehook = (%S+)"), 1, true),
    "README: the ViceHook it needs")
  ok(read("CHANGELOG.md"):find("\n## " .. manifest:match("\nversion = (%S+)"), 1, true), "CHANGELOG: this version")
end)
