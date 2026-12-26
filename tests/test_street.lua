-- tools/street.lua is only worth something if it grows the ball like the mod does: the same row of things, both ways.
local W = dofile("tools/world.lua")
local Street = dofile("tools/street.lua")

test("the street model picks up and grows like the real mod", function()
  W.load()
  local row = {}
  for i = 1, 40 do
    local s = i <= 25 and 0.2 or 0.26   -- the second kind only sticks once the ball has grown
    row[i] = Street.thing("box", 0, 1.5 + i * 0.4, s, s, s)
    W.thing("object", {x = 0, y = row[i].y, z = s / 2}, {x = s / 2, y = s / 2, z = s / 2})
  end
  fake.press("PAGEDOWN")
  W.walk(0, 3, 420)
  local model = Street.roll(row, 0.35, 60)
  local count = 0
  for _, e in ipairs(fake.entities) do if e.parent == W.ball then count = count + 1 end end
  eq(count, 40, "the mod's things")
  eq(model.count, 40, "the model's things")
  local size = require("core.size")
  local shown
  for _, c in ipairs(fake.draws or {}) do if c.text == size.text(model.radius) then shown = true end end
  ok(shown, "the HUD doesn't show the model's size, " .. size.text(model.radius))
end)

test("a street of things that are all too big ends at once", function()
  local r = Street.roll({Street.thing("car", 0, 5, 4.7, 1.9, 1.5)}, 0.35, 60)
  eq(r.count, 0, "things")
  eq(r.stuck, true, "stuck")
end)
