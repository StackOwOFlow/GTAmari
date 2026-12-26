-- Hard hits: how hard the ball ran into something, how many items that costs, and where they fly. Pure maths, no vh.
local V = require("core.vec")
local N = {}

N.SPEED = 5.0     -- m/s into the wall: slower than this (walking, jogging) loses nothing
N.IN_A_ROW = 3    -- this many hard hits cost something, fewer are only heard
N.WINDOW = 6000   -- ms: a hit later than this after the one before starts a new row
N.SHARE = 0.05    -- the share of the items lost for each m/s over that
N.MOST = 0.15     -- never more than this share in one hit
N.THROW = 2.0     -- m/s, outwards and up

-- The speed VEL has against something that pushed the ball in the direction AWAY (any length).
function N.impact(vel, away)
  local l = V.len(away)
  if l < 1e-6 then return 0 end
  return math.max(0, -V.dot(vel, away) / l)
end

-- One more hard hit at NOW (ms). HITS: {n =, last =}. True when it is one too many; then a new row starts.
function N.row(hits, now)
  hits.n = now - hits.last <= N.WINDOW and hits.n + 1 or 1
  hits.last = now
  if hits.n < N.IN_A_ROW then return false end
  hits.n = 0
  return true
end

-- How many of HAVE items a hit at SPEED knocks off.
function N.count(speed, have)
  if speed <= N.SPEED or have == 0 then return 0 end
  return math.max(1, math.floor(have * math.min(N.MOST, (speed - N.SPEED) * N.SHARE) + 0.5))
end

-- The I-th item's direction: to the left and right of the way back, so not into the wall and not onto the player.
function N.way(away, i)
  local turn = 0.8 + 0.2 * ((i - 1) // 2 % 3)
  return V.forward(math.atan(-away.x, away.y) + (i % 2 == 0 and -turn or turn))
end

return N
