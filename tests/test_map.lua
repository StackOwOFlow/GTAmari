-- Buildings and walls: the plugin GTAmariMap.asi is played by plugin() here. Run offline: lua tools/test.lua
local W = dofile("tools/world.lua")
local V = require("core.vec")
local M = require("core.map")

local function on() fake.press("PAGEDOWN") if not fake.mod_vh.exports.is_active() then error(fake.last_note(), 2) end end
local function errors() for _, l in ipairs(fake.logs) do if l:find("error", 1, true) then return l end end end
local function sent(name)
  local n = 0
  for _, e in ipairs(fake.emitted) do if e.name == name then n = n + 1 end end
  return n
end
local function raw(e, at, half)
  return {key = "0x1234", e = e, i = 0, m = {1, 0, 0, at.x, 0, 1, 0, at.y, 0, 0, 1, at.z},
    lo = {-half.x, -half.y, -half.z}, hi = {half.x, half.y, half.z}}
end
-- A wall in the world and in the plugin's list. Its collision stays when it is taken, as in the game.
local function plugin(list)
  fake.models[0x1234] = {name = "wall", kind = "object"}
  fake.mod_vh.on("gtamap_near", function() fake.mod_vh.emit("gtamap_list", {list = list}) end)
  fake.mod_vh.on("gtamap_make", function(_, v)
    local e = fake.mod_vh.spawn_object(tonumber(v.key), V.new(v.x, v.y, v.z))
    local a, b = tostring(e):match("^entity 0?[xX]?(%x+):0?[xX]?(%x+)$")
    if e then
      fake.mod_vh.native("ENTITY::FREEZE_ENTITY_POSITION", e, true)
      fake.mod_vh.native("ENTITY::SET_ENTITY_COLLISION", e, false, false, false)
    end
    fake.mod_vh.emit("gtamap_made", {id = v.id, a = a or "0", b = b or "0"})
  end)
end
local function solid(at, half) W.wall(V.sub(at, half), V.add(at, half)) end

test("map: what is a building and what is the ground", function()
  local function fits(at, half, r) return M.fits(M.piece(raw("0x1", at, half)), r, 0) end
  ok(fits(V.new(0, 9, 1), V.new(3, 0.1, 1), 0.5), "a garden wall for a 1 m ball")
  ok(not fits(V.new(0, 9, 1), V.new(3, 0.1, 1), 0.2), "but not for a small one")
  ok(not fits(V.new(0, 9, 10), V.new(24, 15, 10), 5), "a block of flats for a 10 m ball")
  ok(fits(V.new(0, 9, 10), V.new(24, 15, 10), 11), "for a 22 m ball")
  ok(not fits(V.new(0, 0, -0.1), V.new(4, 4, 0.1), 4), "a pavement for an 8 m ball")
  ok(fits(V.new(0, 0, -0.1), V.new(4, 4, 0.1), 9) == "ground", "for an 18 m ball")
  ok(not fits(V.new(0, 0, -3), V.new(4, 4, 0.1), 9), "a cellar")
  ok(not fits(V.new(0, 0, 0.5), V.new(20, 20, 1), 5), "a hill")
  ok(fits(V.new(0, 0, 0.5), V.new(20, 20, 1), 30) == "ground", "a hill for a 60 m ball")
  ok(not fits(V.new(9, 0, 0.5), V.new(32, 32, 4.5), 8), "a real 64 m piece of ground, 9 m from low to high")
  ok(not fits(V.new(9, 0, 9), V.new(32, 32, 2), 8), "a street overhead")
  ok(fits(V.new(9, 0, 9), V.new(32, 32, 2), 14) == true, "for a 28 m ball")
  local coral = M.piece(raw("0x1", V.new(0, 9, -3), V.new(0.3, 0.3, 0.4)))
  ok(not M.fits(coral, 0.5, 0), "coral seen from the shore")
  ok(M.fits(coral, 0.5, 0, {top = 0, bed = -3.4}) == true, "coral, in the sea")
  ok(fits(V.new(0, 0, 5), V.new(4, 4, 0.1), 9), "a roof overhead")
end)

test("map: the camera inside a building on the ball is noticed", function()
  local p = M.piece(raw("0x1", V.new(0, 0, 0), V.new(5, 5, 5)))
  local item = {dims = p.dims, offset = V.new(0, 8, 0), offset_rot = V.new(0, 0, 0)}
  local ball = {pos = V.new(100, 0, 3), rot = V.identity()}
  ok(M.around(ball, item, V.new(100, 9, 3)), "inside")
  ok(not M.around(ball, item, V.new(100, -9, 3)), "on the other side")
  ok(math.abs(M.reach(p, item.offset, item.offset_rot) - math.sqrt(13 ^ 2 + 50)) < 1e-6, "its furthest corner")
end)

test("map: a turned piece holds the right points", function()
  local p = M.piece({key = "0x1", e = "0x1", i = 0, m = {0, -1, 0, 10, 1, 0, 0, 20, 0, 0, 1, 0}, lo = {-5, -1, 0}, hi = {5, 1, 3}})
  ok(M.holds(p, V.new(10, 24, 1)), "along it")
  ok(not M.holds(p, V.new(14, 20, 1)), "across it")
  local ahead = V.apply(V.from_euler(p.rot), V.new(1, 0, 0))
  ok(math.abs(ahead.y - 1) < 1e-6, "its rotation")
end)

test("a wall sticks, you and the ball go through where it was, and it comes back", function()
  W.load()
  local at, half = V.new(0, 4, 0.5), V.new(1, 0.05, 0.5)   -- bulk 0.58, the ball is 0.7
  solid(at, half)
  plugin({raw("0xAB", at, half)})
  on()
  local ball = W.ball
  W.walk(0, 2, 300)
  eq(errors(), nil, "errors")
  eq(sent("gtamap_take"), 1, "hidden once")
  local _, n = fake.mod_vh.exports.size()
  eq(n, 1, "on the ball")
  local copy = W.ball
  ok(copy ~= ball and copy.parent == ball and copy.ghost, "a copy on the ball")
  ok(ball.pos.y > 7, "the ball went on: " .. ball.pos.y)
  eq(sent("gtamap_back"), 0, "not yet")
  fake.press("PAGEDOWN")
  eq(sent("gtamap_back"), 1, "back")
  ok(copy.deleted and ball.deleted, "copy and ball deleted")
end)

test("the game stops you at the invisible wall, and you are put behind it once", function()
  W.load()
  local at, half = V.new(0, 4, 1), V.new(1, 0.05, 1)
  solid(at, half)
  plugin({raw("0xAB", at, half)})
  on()
  W.walk(0, 2, 20)
  fake.player.pos = V.new(0, 1.8, 1)
  fake.frame(150)
  if sent("gtamap_take") == 0 then W.walk(0, 2, 40) end
  eq(sent("gtamap_take"), 1, "taken")
  fake.player.pos = V.new(0, 3.5, 1)
  fake.frame()
  local y = fake.player.pos.y
  ok(y > 4.5 and y < 5.2, "behind it: " .. y)
  fake.frame(5)
  ok(math.abs(fake.player.pos.y - y) < 0.01, "and stays there")
  eq(errors(), nil, "errors")
end)

test("a wall too big for the ball still stops it, and no plugin means no buildings", function()
  W.load()
  local at, half = V.new(0, 4, 2), V.new(4, 1, 2)
  solid(at, half)
  plugin({raw("0xAB", at, half)})
  on()
  W.walk(0, 2, 100)
  eq(sent("gtamap_take"), 0, "taken")
  ok(W.ball.pos.y < 3, "stopped")
  fake.press("PAGEDOWN")
  eq(sent("gtamap_back"), 0, "nothing to bring back")
end)

test("a piece the game won't copy is left alone", function()
  W.load()
  local at, half = V.new(0, 4, 0.5), V.new(1, 0.05, 0.5)
  solid(at, half)
  plugin({raw("0xAB", at, half)})
  on()
  fake.mod_vh.spawn_object = function() return nil end
  W.walk(0, 2, 150)
  eq(errors(), nil, "errors")
  eq(sent("gtamap_take"), 0, "not hidden")
end)

test("you are never put on another floor behind a wall", function()
  W.load()
  W.walls = {{min = V.new(-1000, -1000, -10), max = V.new(1000, 4, 0)}, {min = V.new(-1000, 4, -10), max = V.new(1000, 1000, -2)}}
  local at, half = V.new(0, 4, 1), V.new(1, 0.05, 1)
  solid(at, half)
  plugin({raw("0xAB", at, half)})
  on()
  fake.player.pos = V.new(0, 1.8, 1)
  fake.frame(150)
  W.walk(0, 2, 40)
  eq(sent("gtamap_take"), 1, "taken")
  fake.player.pos = V.new(0, 3.5, 1)
  fake.frame(3)
  ok(fake.player.pos.z > 0.9, "still up here")
end)

test("a fall doesn't turn the street into something to pick up", function()
  W.load()
  local at, half = V.new(0, 0, -0.5), V.new(30, 30, 1)
  plugin({raw("0xAB", at, half)})
  require("core.map").GATE = 99
  on()
  fake.frame(100)
  for i = 1, 60 do fake.player.pos = V.new(0, 0, 1 - i * 0.2) fake.frame() end   -- 12 m in a second
  require("core.map").GATE = 1.5
  eq(sent("gtamap_take"), 0, "taken")
end)

test("no floor right behind the wall: you come out where there is one again", function()
  W.load()
  W.walls = {{min = V.new(-1000, -1000, -10), max = V.new(1000, 4, 0)}, {min = V.new(-1000, 9, -10), max = V.new(1000, 1000, 0)}}
  local at, half = V.new(0, 4, 1), V.new(1, 0.05, 1)
  solid(at, half)
  plugin({raw("0xAB", at, half)})
  on()
  fake.player.pos = V.new(0, 1.8, 1)
  fake.frame(150)
  W.walk(0, 2, 40)
  eq(sent("gtamap_take"), 1, "taken")
  fake.player.pos = V.new(0, 3.5, 1)
  fake.frame(3)
  local p = fake.player.pos
  ok(p.y > 9 and p.y < 10.5 and math.abs(p.z - 1) < 0.1, "on the far side: " .. p.y .. " " .. p.z)
end)

test("a row: every piece gets a copy, the row is hidden once, only what the ball touches sticks", function()
  W.load()
  local half, list = V.new(0.4, 0.2, 0.5), {}
  for i = 0, 3 do
    local n = raw("0xCD", V.new(i * 6, 4, 0.5), half)
    n.i, n.n = i, 4
    list[i + 1] = n
  end
  solid(V.new(0, 4, 0.5), half)
  plugin(list)
  local asked = 0
  fake.mod_vh.on("gtamap_row", function() asked = asked + 1 fake.mod_vh.emit("gtamap_whole", {list = list}) end)
  local made = {}
  local spawn = fake.mod_vh.spawn_object
  fake.mod_vh.spawn_object = function(m, at) local e = spawn(m, at) if m == 0x1234 then made[#made + 1] = e end return e end
  on()
  local ball = W.ball
  W.walk(0, 2, 300)
  eq(errors(), nil, "errors")
  eq(asked, 1, "asked once")
  eq(#made, 4, "copies")
  eq(sent("gtamap_take"), 1, "hidden once")
  eq(select(2, fake.mod_vh.exports.size()), 1, "on the ball")
  eq(made[1].parent, ball, "the near one")
  eq(made[2].parent, nil, "not the next one")
  fake.press("PAGEDOWN")
  for i, e in ipairs(made) do ok(e.deleted, "copy " .. i .. " deleted") end
  eq(sent("gtamap_back"), 1, "the row is back")
end)

test("a long row is left alone", function()
  local n = raw("0x1", V.new(0, 9, 0.5), V.new(0.4, 0.2, 0.5))
  n.n = 200
  ok(not M.fits(M.piece(n), 5, 0), "200 of them")
end)

test("a ball that grows a lot at once comes up out of the ground and rolls on", function()
  W.load()
  for _ = 1, 40 do W.thing("object", V.new(0, 1.4, 0.25), V.new(0.25, 0.25, 0.25)) end
  on()
  W.walk(0, 1, 600)
  local p = fake.mod_vh.exports.where()
  local across, count = fake.mod_vh.exports.size()
  local r = across / 2
  ok(count == 40 and r > 0.75, "all of them, now " .. r)
  ok(math.abs(p.z - r) < 0.05, "on the ground, at " .. p.z)
  ok(p.y > fake.player.pos.y + r, "in front")
end)

test("map: ground on the ball has its street outside", function()
  local p = M.piece(raw("0x1", V.new(3, 4, -1), V.new(8, 8, 1)))
  p.dims.max.z = 2
  local f = M.flip(p)
  local r = V.from_euler(f.rot)
  ok(V.apply(r, V.new(0, 0, 1)).z < -0.999, "upside down")
  ok(V.dist(V.add(f.pos, V.apply(r, V.new(0, 0, 0.5))), V.new(3, 4, -0.5)) < 1e-6, "its middle stays")
end)

test("a street sticks to a big ball and you go on standing where it was", function()
  W.load()
    fake.files["gtamari.ini"] = "streets = on\n"
  W.model(0x3825F6DC8F9E6116, {min = V.new(-6, -6, -6), max = V.new(6, 6, 6)})   -- a 12 m ball
  plugin({raw("0xAC", V.new(0, 12, -0.1), V.new(8, 8, 0.1))})
  on()
  W.walk(0, 2, 300)
  ok(sent("gtamap_take") == 1, "taken")
  ok(math.abs(fake.player.pos.z - 1) < 0.01, "you")
  local p = fake.mod_vh.exports.where()
  ok(math.abs(p.z - 6) < 0.3, "the ball, at " .. p.z)
  fake.press("PAGEDOWN")
  ok(sent("gtamap_back") == 1, "it comes back")
end)

test("a big ball takes specks without putting them on, and all of it comes back", function()
  W.load()
  W.model(0x3825F6DC8F9E6116, {min = V.new(-12, -12, -12), max = V.new(12, 12, 12)})   -- a 24 m ball
  local at = V.new(0, 15, 0.5)
  solid(at, V.new(0.5, 0.05, 0.5))
  plugin({raw("0xAD", at, V.new(0.5, 0.05, 0.5))})
  local can = W.thing("object", V.new(0.5, 14, 0.2), V.new(0.2, 0.2, 0.2))
  local car = W.thing("vehicle", V.new(-3, 15, 0.7), V.new(1, 2.4, 0.7))
  local cat = W.thing("ped", V.new(1, 14, 0.2), V.new(0.2, 0.3, 0.2), {fish = true})
  on()
  W.walk(0, 2, 120)
  local _, _, items = fake.mod_vh.exports.where()
  local _, count = fake.mod_vh.exports.size()
  ok(count == 4 and #items == 1, count .. " things, on the ball " .. #items)
  ok(car.parent == W.ball and can.hidden and cat.hidden and can.parent == nil, "the car is on it, the rest is hidden")
  ok(sent("gtamap_take") == 1, "the wall")
  fake.press("PAGEDOWN")
  ok(not can.hidden and not cat.hidden and not car.parent and W.pins == 0, "back")
  ok(errors() == nil, errors())
end)

test("near the game's limit of spawned things no copy is made", function()
  for _, c in ipairs({{380, 0}, {300, 1}}) do
    local used, takes = c[1], c[2]
    W.load()
    fake.files["gtamari.ini"] = "streets = on\n"
    local before = sent("gtamap_take")
    fake.memory[fake.game_base + 0x7BC4FD8] = string.pack("<I8", 0x5000)
    fake.memory[0x5000] = string.pack("<I8I4I4I4", 0, 120, 400, used)
    W.model(0x3825F6DC8F9E6116, {min = V.new(-6, -6, -6), max = V.new(6, 6, 6)})   -- a 12 m ball
    plugin({raw("0xAC", V.new(0, 12, -0.1), V.new(8, 8, 0.1))})
    on()
    W.walk(0, 2, 300)
    eq(sent("gtamap_take") - before, takes, "with " .. used)
    ok(errors() == nil, errors())
    fake.press("PAGEDOWN")
  end
end)
