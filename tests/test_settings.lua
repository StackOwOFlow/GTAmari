-- Tests for the settings file, run offline: lua tools/test.lua
local W = dofile("tools/world.lua")
local V = require("core.vec")
local S = require("core.settings")
local KEY = require("core.hash")("csw_rivet_10")

local function active() return fake.mod_vh.exports.is_active() end
local function logged(text)
  local n = 0
  for _, l in ipairs(fake.logs) do if l:find(text, 1, true) then n = n + 1 end end
  return n
end
local function shown(text)
  for _, d in ipairs(fake.draws) do if d.kind == "text" and d.text == text then return true end end
  return false
end
local function called(name)
  for _, c in ipairs(fake.calls) do if c.name:find(name, 1, true) then return true end end
  return false
end

test("settings: the file the mod makes gives exactly the defaults", function()
  local got, problems = S.parse(S.TEXT)
  eq(#problems, 0, "problems")
  for k, v in pairs(S.DEFAULTS) do
    eq(got[k], v, k)
    ok(S.TEXT:find("\n" .. k .. " = ", 1, true), k .. " is in the file")
  end
end)

test("settings: read as people write them; what is wrong keeps its default and is reported", function()
  local got, problems = S.parse("\xEF\xBB\xBFKey=f13\r\n  volume = 40 ; quiet\r\ncamera = No\r\n# timer = off\r\n")
  eq(#problems, 0, "problems")
  eq(got.key, "F13", "key") eq(got.volume, 40, "volume") eq(got.camera, false, "camera") eq(got.timer, true, "timer")
  got, problems = S.parse("volume = 101\nvolume = loud\ntimer = maybe\nkey =\ncolour = red\nhello")
  eq(#problems, 6, "problems")
  for k, v in pairs(S.DEFAULTS) do eq(got[k], v, k) end
  eq(S.parse("volume = nan").volume, 100, "nan")
end)

test("settings: the file is made once, and yours is never written over", function()
  W.load()
  eq(fake.files[S.FILE], S.TEXT, "made")
  local mine = "timer = maybe\n"
  fake.files[S.FILE] = mine
  fake.reload()
  fake.press("PAGEDOWN")
  eq(fake.files[S.FILE], mine, "kept")
  ok(logged("timer = maybe") >= 1, "the wrong line is logged")
end)

test("settings: another key; one ViceHook doesn't know falls back to Page Down", function()
  fake.files[S.FILE] = "key = F13"
  W.load()
  eq(fake.press("PAGEDOWN"), false, "Page Down is free")
  fake.press("F13")
  eq(active(), true, "F13")
  fake.reset()
  fake.files[S.FILE] = "key = BANANA"
  W.load()
  eq(logged("BANANA"), 1, "logged")
  fake.press("PAGEDOWN")
  eq(active(), true, "Page Down")
end)

test("settings: the character keeps its case, and empty means yourself", function()
  local got, problems = S.parse("character = csw_rivet_10\n")
  eq(#problems, 0, "problems")
  eq(got.character, "csw_rivet_10", "a model name keeps its case")
  got, problems = S.parse("character =\n")
  eq(#problems, 0, "problems")
  eq(got.character, "", "empty is a setting, not a mistake")
end)

test("settings: the character is the player for the round, and your own character after", function()
  fake.files[S.FILE] = "character = test_robot"
  W.load()
  fake.models[0x501] = {name = "test_robot", kind = "ped"}
  local own = fake.player
  fake.press("PAGEDOWN")
  eq(active(), true, "on")
  ok(own.frozen, "your own character is parked")
  eq(fake.player.model, 0x501, "you are the character")
  fake.press("PAGEDOWN")
  eq(active(), false, "off")
  eq(fake.player, own, "your own character again")
  eq(own.frozen, false, "let go")
  eq(logged("error"), 0, "errors")
end)

test("settings: a character the game refuses leaves you yourself; one who dies gives you back later", function()
  fake.files[S.FILE] = "character = csw_rivet_10"
  W.load()
  local own = fake.player
  fake.press("PAGEDOWN")
  eq(active(), true, "on")
  eq(fake.player, own, "no such model: you are yourself")
  eq(own.frozen, false, "and free")
  fake.press("PAGEDOWN")
  fake.models[KEY] = {name = "", kind = "ped"}
  fake.press("PAGEDOWN")
  local robot = fake.player
  eq(robot.model, KEY, "the robot, by the key of its name")
  local dead = true
  fake.natives["ENTITY::IS_ENTITY_DEAD"] = function(e) return e == robot and dead end
  fake.frame()
  eq(active(), false, "over")
  eq(fake.player, robot, "not while dead")
  dead = false
  fake.frame(130)
  eq(fake.player, own, "your own character again")
  eq(own.frozen, false, "free")
  eq(logged("error"), 0, "errors")
end)

test("settings: volume, camera and timer count from the next time it is turned on", function()
  W.load()
  local volumes, play = {}, fake.mod_vh.audio.play
  fake.mod_vh.audio.play = function(name, o) if not o.loop then volumes[#volumes + 1] = o.volume end return play(name, o) end
  local function round()
    fake.calls = {}
    fake.player.pos = V.new(0, 0, 1)
    W.thing("object", V.new(0, 1.5, 0.1), V.new(0.05, 0.05, 0.1))
    fake.press("PAGEDOWN")
    W.walk(0, 2, 70)
    eq(active(), true, "on")
  end
  round()
  eq(volumes[1], 0.35, "full volume")
  ok(called("CREATE_CAMERA"), "our camera")
  ok(shown("3:59"), "clock")
  fake.files[S.FILE] = "volume = 50\ncamera = off\ntimer = off"
  fake.frame()
  ok(shown("3:59"), "not in the middle of a round")
  fake.press("PAGEDOWN")
  volumes = {}
  round()
  eq(volumes[1], 0.175, "half volume")
  ok(not called("CREATE_CAMERA"), "the game's camera")
  ok(shown("Goal 2m 00cm") and not shown("3:00") and not shown("3:59"), "a goal without a clock")
  ok(not fake.last_note():find("3:00", 1, true), fake.last_note())
  fake.frame(math.ceil(200 / 0.016))
  eq(active(), true, "never out of time")
  fake.press("PAGEDOWN")
  fake.files[S.FILE] = "volume = 0"
  volumes = {}
  round()
  eq(#volumes, 0, "silent")
  eq(logged("error"), 0, "errors")
end)

test("settings: a model name gives the game's key", function()
  local key = require("core.hash")
  eq(key("prop_am_swissball_01a"), 0x3825F6DC8F9E6116, "over 16 letters")
  eq(key("PROP_AM_swissball_01a"), 0x3825F6DC8F9E6116, "capitals don't count")
end)

test("settings: another ball, and the usual one when the game refuses it", function()
  fake.files[S.FILE] = "ball = test_ball"
  W.load()
  fake.models[0x502] = {name = "test_ball", kind = "object"}
  fake.press("PAGEDOWN")
  eq(active(), true, "on")
  eq(logged("refused the ball"), 0, "taken")
  fake.press("PAGEDOWN")
  fake.files[S.FILE] = "ball = no_such_ball"
  fake.press("PAGEDOWN")
  eq(active(), true, "on all the same")
  eq(logged("refused the ball no_such_ball"), 1, "logged")
end)

test("settings: your own music and sounds, and ours for what isn't there", function()
  fake.files[S.FILE] = "music_file = song.mp3\nsounds = mine"
  fake.files["song.mp3"], fake.files["mine-over.wav"] = "x", "x"
  W.load()
  fake.press("PAGEDOWN")
  local heard = {}
  local sound = require("sound")
  local function names() heard = {} for _, s in pairs(fake.sounds) do heard[s.file] = true end return heard end
  ok(names()["song.mp3"], "your music")
  ok(not names()["music.wav"], "not ours")
  fake.press("PAGEDOWN")
  fake.files["song.mp3"] = nil
  fake.press("PAGEDOWN")
  ok(names()["music.wav"], "ours instead")
end)
