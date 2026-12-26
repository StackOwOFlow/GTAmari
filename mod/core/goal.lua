-- The goals: a size to reach before the clock runs out, then the next one with more time. Pure maths, no vh calls.
local G = {}

-- The ball's diameter to reach (m), and the seconds that are added to the clock for it.
-- Provisional: tools/street.lua reaches them in time, 1 to 3 m also with half as many things on the street.
G.LEVELS = {{size = 2, time = 240}, {size = 4, time = 240}, {size = 7, time = 300}, {size = 12, time = 600},
  {size = 20, time = 900}, {size = 40, time = 1200}}
G.HURRY = 30   -- s left: the clock turns red

-- {level =, left = seconds}. After the last goal the level is one past the end, and there is no clock any more.
function G.new() return {level = 1, left = G.LEVELS[1].time} end

-- The radius to reach now, nil after the last goal.
function G.target(g)
  local l = G.LEVELS[g.level]
  return l and l.size / 2
end

-- DT seconds later, with the ball at RADIUS: "reached" (on to the next goal), "over" (out of time), or nil.
-- Reaching it in the very last moment counts. A goal once reached stays reached, also when the ball shrinks.
function G.step(g, radius, dt)
  local target = G.target(g)
  if not target then return nil end
  g.left = math.max(0, g.left - dt)
  if radius >= target then
    g.level = g.level + 1
    local l = G.LEVELS[g.level]
    if l then g.left = g.left + l.time end
    return "reached"
  end
  if g.left == 0 then return "over" end
end

-- "2:05", rounded up, so 0:00 is really the end.
function G.clock(left)
  local s = math.ceil(left)
  return string.format("%d:%02d", s // 60, s % 60)
end

return G
