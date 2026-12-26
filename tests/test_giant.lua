-- You grow with the ball and get your own size back. Run offline: lua tools/test.lua
local W = dofile("tools/world.lua")
local V, roll = require("core.vec"), require("core.roll")

local function round(plugin, f)
  W.load()
  W.model(0x3825F6DC8F9E6116, {min = V.new(-8, -8, -8), max = V.new(8, 8, 8)})   -- a 16 m ball
  local asked = 1
  if plugin then fake.mod_vh.on("gtamap_size", function(_, v) asked = v.size fake.mod_vh.emit("gtamap_sized", {size = v.size}) end) end
  for i = -1, 1 do W.thing("object", V.new(i * 4, 11, 3), V.new(3, 3, 3)) end   -- 3 m in radius
  fake.press("PAGEDOWN")
  W.walk(0, 1.5, 3000)
  f(function() return asked end, function()
    local t = fake.bone_xform[fake.player.id or fake.player] or select(2, next(fake.bone_xform))
    local _, first = next(t or {})
    return first and first[3] or 0
  end)
end

test("giant: with a big ball you are big, on your feet, with room, and your own size after", function()
  round(true, function(asked, up)
    ok(fake.mod_vh.exports.size() > 15, "a big ball")
    ok(math.abs(asked() - 6) < 0.2, "size " .. asked())
    ok(math.abs(up() - 5 / 6) < 0.01, "lifted " .. up())
    ok(W.ball.pos.y - fake.player.pos.y > 8 + roll.GAP * 1.5, "room for you")
    fake.press("PAGEDOWN")
    fake.frame()
    eq(asked(), 1, "your own size")
    eq(up(), 0, "on the ground")
  end)
end)

test("giant: without the plugin nobody is lifted", function()
  round(false, function(_, up) eq(up(), 0, "on the ground") end)
end)

test("under the map you are put back where you stood", function()
  W.load()
  fake.press("PAGEDOWN")
  W.walk(0, 1, 60)
  local y = fake.player.pos.y
  fake.player.pos = V.new(0, y, -40)
  W.walls = {}
  W.walk(0, 0, 20)
  ok(math.abs(fake.player.pos.z - 1) < 0.1, "at " .. fake.player.pos.z)
end)

test("the blue ball grows with the pile, touches the ground, and the things on it sit on it", function()
  W.load()
  local scale = 1
  fake.mod_vh.on("gtamap_ball", function(_, v) scale = v.size fake.mod_vh.emit("gtamap_balled", {size = v.size}) end)
  for i = 1, 60 do W.thing("object", V.new((i % 3 - 1) * 0.4, 1.5 + i * 0.35, 0.25), V.new(0.2, 0.2, 0.2)) end
  fake.press("PAGEDOWN")
  local own = fake.mod_vh.exports.size() / 2   -- its own radius
  W.walk(0, 2, 700)
  local across, count = fake.mod_vh.exports.size()
  local core = own * scale
  ok(count > 20 and across > 1.4, count .. " things, " .. across .. " m")
  ok(core >= across / 2 * 0.74 and core <= across / 2 * 1.001, "its radius " .. core .. " of " .. across / 2)
  ok(math.abs(W.ball.pos.z - core) < 0.05, "on the ground: " .. W.ball.pos.z - core)
  local _, _, items = fake.mod_vh.exports.where()
  for _, item in ipairs(items) do
    ok(item.far >= core - 1e-6, "inside it: " .. item.far)
    ok(math.abs(V.len(item.entity.offset) * scale - V.len(item.offset)) < 1e-6, "where it is drawn")
  end
  fake.press("PAGEDOWN")
  fake.frame()
  eq(scale, 1, "let go")
end)
