-- Sizes: what the ball can pick up, how much it grows, and the readout. Pure maths, no vh calls.
local S = {}

-- From a real street: by the longest side 4 of 106 things there were under 0.9 m, by bulk 47 (signs, hydrants, bushes).
S.GATE = 0.75     -- an item sticks when its bulk is under this share of the ball's diameter (at 1 a car came too soon)
S.GROWTH = 0.5    -- the share of an item's box volume that is added to the ball

local function sides(d) return d.max.x - d.min.x, d.max.y - d.min.y, d.max.z - d.min.z end

function S.longest(d) return math.max(sides(d)) end
function S.volume(d)
  local x, y, z = sides(d)
  return x * y * z
end
-- The side of a cube with the same volume, so a thin sign counts as the small thing it is.
function S.bulk(d) return S.volume(d) ^ (1 / 3) end
-- Sizes that make sense for a thing in the world: every side over 0 and none over 150 m.
function S.sane(d)
  local x, y, z = sides(d)
  return x > 0 and y > 0 and z > 0 and x < 150 and y < 150 and z < 150
end
-- Half of it: a thing's radius.
function S.radius(d) return S.bulk(d) / 2 end
function S.sticks(d, radius) return S.bulk(d) <= radius * 2 * S.GATE end

-- Next to a big ball this is a speck: it counts, but nobody would see it on there.
S.SPECK, S.SPECKS_FROM, S.SPECKS_ALL = 0.2, 3, 12   -- its longest side as a share of the radius; and the radii from which there are any, and that many
S.SPECK_SLOW = 0.4   -- the share while the game is slow: more of it goes in without being shown
-- SLOW: 0 (all is well) to 1, see S.slow.
function S.speck(d, radius, slow)
  if radius < S.SPECKS_FROM then return false end
  local share = math.min(1, (radius - S.SPECKS_FROM + 1) / (S.SPECKS_ALL - S.SPECKS_FROM + 1))
  return S.longest(d) < radius * share * (S.SPECK + (S.SPECK_SLOW - S.SPECK) * (slow or 0))
end

S.GOOD, S.BAD = 24, 30   -- ms a frame
-- How slow the game is, from SLOW: up while frames take over BAD ms on average, down while under GOOD.
function S.slow(slow, frame, dt)
  if frame > S.BAD then return math.min(1, slow + dt) end
  if frame < S.GOOD then return math.max(0, slow - dt / 4) end
  return slow
end

-- The blue ball's own radius. With each goal it grows to AVERAGE, how far out the things on it sit on average, so they
-- show and don't leave a gap. In between it is never under LEAST of the whole pile's.
S.CORE_LEAST, S.CORE_GOAL = 0.75, 0.88
function S.core(radius, average) return math.max(radius * S.CORE_GOAL, math.min(radius, average or 0)) end

-- The radius after picking the item up: the ball's volume plus GROWTH of the item's box, at most MOST of the ball. And the
-- volume that was added (times 3/4 pi), which S.shrink takes off again.
S.MOST = 0.15
function S.grow(radius, d, growth)
  local more = math.min((growth or S.GROWTH) * S.volume(d) * 3 / (4 * math.pi), S.MOST * radius ^ 3)
  return (radius ^ 3 + more) ^ (1 / 3), more
end
function S.shrink(radius, more) return math.max(0, radius ^ 3 - more) ^ (1 / 3) end

-- The diameter as the readout shows it: "45cm 3mm", then "2m 15cm".
function S.text(radius)
  local mm = math.floor(radius * 2000 + 0.5)
  if mm < 1000 then return string.format("%dcm %dmm", mm // 10, mm % 10) end
  return string.format("%dm %02dcm", mm // 1000, mm % 1000 // 10)
end

return S
