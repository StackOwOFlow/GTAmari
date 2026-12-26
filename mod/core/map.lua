-- The fixed parts of the map (buildings, walls, fences): which of them the ball can take, and the space one leaves
-- behind, where the game still has an invisible wall. Pure maths, no vh calls.
local V = require("core.vec")
local size = require("core.size")
local M = {}

M.GATE = 1.5        -- as size.GATE, but a building is mostly air, and the ball should get to one in this life
M.GROWTH = 0.1      -- as size.GROWTH, for the same reason
M.FLAT = 0.15       -- rises less than this share of its shorter side over your feet: ground, unless it is overhead
M.SLAB = 0.22       -- and lower than this share of it is ground wherever you are
M.ROOF = 12         -- m: a slab overhead with a shorter side under this is a roof or an awning, not a street
M.LONGEST = 400     -- m
M.STREETS = true    -- false: ground never sticks, however big the ball (the streets setting)
M.GROUND = 5        -- m, the radius from which streets, ground and bridge decks stick too
M.GROUND_SIDE = 3.5 -- when they aren't longer than this many times the ball
M.SIDE = 7          -- nor longer than this many times the ball: a fence may stick out, but not a whole street of it
M.ROW = 30          -- a longer row of the same piece is left alone: every one of them needs a copy
M.LEAST = 0.15      -- pieces shorter than this share of the radius aren't worth asking for
M.PAD = 0.25        -- m round a taken piece's box that count as its space
M.STEP = 0.6        -- m up or down from the feet: ground to stand on, also in a taken piece's space

-- A piece from GTAmariMap.asi's list ({key =, e =, i =, m = 12 numbers, lo =, hi =}) as an item for stick.lua.
function M.piece(n)
  local m = n.m
  local cols = {}
  for j = 1, 3 do cols[j] = math.sqrt(m[j] ^ 2 + m[j + 4] ^ 2 + m[j + 8] ^ 2) end
  if math.min(cols[1], cols[2], cols[3]) < 0.5 then return nil end
  local r = {}
  for i = 0, 2 do r[i + 1] = {m[i * 4 + 1] / cols[1], m[i * 4 + 2] / cols[2], m[i * 4 + 3] / cols[3]} end
  return {id = n.e .. ":" .. math.tointeger(n.i), e = n.e, i = math.tointeger(n.i), n = math.tointeger(n.n or 1), key = n.key,
    pos = V.new(m[4], m[8], m[12]), rot = V.to_euler(r), back = V.transpose(r),
    dims = {min = V.new(n.lo[1], n.lo[2], n.lo[3]), max = V.new(n.hi[1], n.hi[2], n.hi[3])}}
end

-- Small enough for a ball of RADIUS? "ground" for what you stand on: that sticks to a big ball only, and stays solid.
-- FEET: the height you stand at (a growing ball sinks in for a moment, so its own lowest point won't do).
-- SEA: {top =, bed =} when the ball is in water: for what is all under water the sea bed is the ground.
function M.fits(p, radius, feet, sea)
  if p.n > M.ROW then return false end
  local d = p.dims
  local x, y, z = d.max.x - d.min.x, d.max.y - d.min.y, d.max.z - d.min.z
  if x <= 0 or y <= 0 or z <= 0 or math.max(x, y, z) > M.LONGEST then return false end
  if size.bulk(d) > radius * 2 * M.GATE or math.max(x, y, z) > radius * 2 * M.SIDE then return false end
  local mid = V.add(p.pos, V.apply(V.transpose(p.back), V.scale(V.add(d.min, d.max), 0.5)))
  local up = V.apply(p.back, V.new(0, 0, 1))
  local half = (math.abs(up.x) * x + math.abs(up.y) * y + math.abs(up.z) * z) / 2
  if sea and mid.z + half < sea.top then feet = sea.bed end
  local rise = mid.z + half - feet
  local ground = M.STREETS and radius >= M.GROUND and rise > -1 and math.max(x, y, z) <= radius * 2 * M.GROUND_SIDE
  if rise < 0.3 then return ground and "ground" end
  local slab = half * 2 < math.min(x, y) * M.SLAB
  if mid.z - half > feet + 0.5 then return not slab or math.min(x, y) < M.ROOF or ground end
  return rise >= math.min(x, y) * M.FLAT and not slab or ground and "ground"
end

-- P upside down in its place, as {pos =, rot =, dims =}: ground on the ball shows its street to the outside. From below
-- the game draws nothing of it.
function M.flip(p)
  local r = V.from_euler(p.rot)
  local mid = V.scale(V.add(p.dims.min, p.dims.max), 0.5)
  local over = V.mul(V.axis_angle(V.new(1, 0, 0), math.pi), r)
  return {pos = V.sub(V.add(p.pos, V.apply(r, mid)), V.apply(over, mid)), rot = V.to_euler(over), dims = p.dims}
end

-- How far from the ball's middle a piece reaches that sits at OFFSET, turned by ROT (euler).
function M.reach(p, offset, rot)
  local r, far = V.from_euler(rot), 0
  for i = 0, 7 do
    local d = p.dims
    local corner = V.new(i & 1 == 0 and d.min.x or d.max.x, i & 2 == 0 and d.min.y or d.max.y, i & 4 == 0 and d.min.z or d.max.z)
    far = math.max(far, V.len(V.add(offset, V.apply(r, corner))))
  end
  return far
end

-- Is AT in the box of a piece on BALL, at OFFSET and ROT in the ball's frame?
function M.around(ball, item, at)
  local c = V.apply(V.transpose(ball.rot), V.sub(at, ball.pos))
  c = V.apply(V.transpose(V.from_euler(item.offset_rot)), V.sub(c, item.offset))
  local d = item.dims
  return c.x > d.min.x - 1 and c.x < d.max.x + 1 and c.y > d.min.y - 1 and c.y < d.max.y + 1 and c.z > d.min.z - 1 and c.z < d.max.z + 1
end

-- Is AT in the space of P?
function M.holds(p, at)
  local c, d = V.apply(p.back, V.sub(at, p.pos)), p.dims
  return c.x > d.min.x - M.PAD and c.x < d.max.x + M.PAD and c.y > d.min.y - M.PAD and c.y < d.max.y + M.PAD
    and c.z > d.min.z - M.PAD and c.z < d.max.z + M.PAD
end

return M
