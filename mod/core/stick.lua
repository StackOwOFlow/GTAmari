-- Where a picked-up item sits on the ball, in the ball's own frame, so it keeps its place as the ball rolls.
-- Pure maths, no vh calls.
local V = require("core.vec")
local K = {}

K.GAP = 0.05   -- m: this near counts as touching
K.SINK = 0.3   -- the share of an item's shortest side that goes under the surface

-- BALL: {pos =, rot = matrix, radius =}. ITEM: {pos =, rot = euler, dims = {min =, max =}}.
-- Gives the offset and euler rotation ATTACH_ENTITY_TO_ENTITY takes.
function K.place(ball, item)
  local back, irot = V.transpose(ball.rot), V.from_euler(item.rot)
  local mid = V.scale(V.add(item.dims.min, item.dims.max), 0.5)   -- the box's middle, from the item's origin
  local away = V.sub(V.add(item.pos, V.apply(irot, mid)), ball.pos)
  local l = V.len(away)
  if l < 1e-3 then away, l = V.new(0, 0, 1), 1 end
  local d = item.dims
  local thin = math.min(d.max.x - d.min.x, d.max.y - d.min.y, d.max.z - d.min.z)
  -- never further out than it was, so nothing jumps away from the ball
  local at = math.min(l, ball.radius + thin * (0.5 - K.SINK))
  local rel = V.mul(back, irot)
  local offset = V.sub(V.scale(V.apply(back, away), at / l), V.apply(rel, mid))
  return offset, V.to_euler(rel)
end

-- An item's OFFSET when the ball itself is drawn with radius CORE: what would be inside it sits on it, and what would
-- hover sits near it. Second: how far out its middle is.
K.LOOSE = 0.12   -- the share of CORE that things may be further out than that, or they would all be in one layer
function K.lift(offset, rot, d, core)
  local mid = V.add(offset, V.apply(V.from_euler(rot), V.scale(V.add(d.min, d.max), 0.5)))
  local thin = math.min(d.max.x - d.min.x, d.max.y - d.min.y, d.max.z - d.min.z)
  local l, least = V.len(mid), core + thin * (0.5 - K.SINK)
  if l < 1e-3 then return offset, l end
  local to = math.max(least, math.min(l, least + core * K.LOOSE))
  return V.add(offset, mid, to / l - 1), to
end

-- Is the ball at the item's box? BALL and ITEM as above.
function K.touches(ball, item)
  local d = item.dims
  local c = V.apply(V.transpose(V.from_euler(item.rot)), V.sub(ball.pos, item.pos))   -- the ball in the item's frame
  local near = V.new(math.max(d.min.x, math.min(d.max.x, c.x)), math.max(d.min.y, math.min(d.max.y, c.y)),
    math.max(d.min.z, math.min(d.max.z, c.z)))
  return V.dist(c, near) <= ball.radius + K.GAP
end

return K
