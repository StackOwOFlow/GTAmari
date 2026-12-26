-- How fast does the ball grow? A made-up street, rolled up by a player who always walks to the nearest thing that sticks.
--   lua tools/street.lua            a table for several gates and growths (about a minute), from the repo root
-- It uses the mod's own size and goal rules. Nothing blocks the ball and nobody runs away, so the real game is slower.
-- The COUNTS are guesses, not measured in the game: compare rows with each other, don't trust a time by itself.
package.path = "./mod/?.lua;" .. package.path
local size = require("core.size")
local goal = require("core.goal")
local Street = {}

-- name, how many per 100 m of street (both sides), and the box in m
Street.THINGS = {
  {"can", 10, 0.07, 0.07, 0.12}, {"bottle", 8, 0.08, 0.08, 0.24}, {"food box", 6, 0.2, 0.2, 0.1},
  {"small box", 4, 0.3, 0.25, 0.2}, {"rubbish bag", 4, 0.5, 0.5, 0.45}, {"cone", 2, 0.36, 0.36, 0.7},
  {"chair", 3, 0.5, 0.5, 0.9}, {"bin", 3, 0.6, 0.6, 1.0}, {"news rack", 2, 0.5, 0.45, 1.25},
  {"person", 10, 0.6, 0.4, 1.8}, {"bicycle", 1, 1.8, 0.6, 1.1}, {"car", 12, 4.7, 1.9, 1.5}, {"truck", 1, 8, 2.5, 3.2},
}
Street.WIDTH, Street.SPEED, Street.TICK = 20, 3, 0.1   -- m, m/s (a jog), s (the mod's scan)

function Street.thing(name, x, y, a, b, c)
  return {name = name, x = x, y = y, z = c / 2, dims = {min = {x = -a / 2, y = -b / 2, z = -c / 2}, max = {x = a / 2, y = b / 2, z = c / 2}}}
end

-- LENGTH m of street, always the same for the same SEED. DENSITY multiplies every count.
function Street.make(length, seed, density)
  math.randomseed(seed)
  local out = {}
  for _, t in ipairs(Street.THINGS) do
    for _ = 1, math.floor(t[2] * length / 100 * (density or 1) + 0.5) do
      out[#out + 1] = Street.thing(t[1], (math.random() - 0.5) * Street.WIDTH, math.random() * length, t[3], t[4], t[5])
    end
  end
  return out
end

-- Rolls from 0, 0 until SECONDS are over or nothing left is small enough. {radius, count, time, reached = {s per goal}}
function Street.roll(things, radius, seconds)
  local left, x, y = {table.unpack(things)}, 0, 0
  local r = {radius = radius, count = 0, time = 0, reached = {}}
  while r.time < seconds do
    local near, best
    for i = #left, 1, -1 do
      local t = left[i]
      if size.sticks(t.dims, r.radius) then
        local d = math.sqrt((t.x - x) ^ 2 + (t.y - y) ^ 2)
        if math.sqrt(d * d + (t.z - r.radius) ^ 2) <= r.radius + size.longest(t.dims) / 2 then
          r.radius, r.count = size.grow(r.radius, t.dims), r.count + 1
          table.remove(left, i)
        elseif not best or d < best then near, best = t, d end
      end
    end
    for i = #r.reached + 1, #goal.LEVELS do
      if r.radius * 2 < goal.LEVELS[i].size then break end
      r.reached[i] = r.time
    end
    r.time = r.time + Street.TICK
    if near then
      local go = math.min(1, Street.SPEED * Street.TICK / math.max(best, 1e-9))
      x, y = x + (near.x - x) * go, y + (near.y - y) * go
    else
      local more = false   -- something may have come into reach by growing just now
      for _, t in ipairs(left) do more = more or size.sticks(t.dims, r.radius) end
      if not more then r.stuck = true break end
    end
  end
  return r
end

local function main()
  local gate, growth = size.GATE, size.GROWTH
  local allowed, marks = 0, {}
  for i, l in ipairs(goal.LEVELS) do allowed = allowed + l.time marks[i] = l.size .. "m by " .. goal.clock(allowed) end
  print("Goals: " .. table.concat(marks, ", ") .. ". '-' = not in 15:00. Street 1500 m, middle of 3 seeds.")
  print("density gate growth |   1m    2m    5m   10m | size at the end")
  for _, density in ipairs({0.5, 1}) do
    for _, g in ipairs({0.35, 0.5, 0.7, 1}) do
      for _, w in ipairs({0.55, 1}) do
        size.GATE, size.GROWTH = g, w
        local runs, cells = {}, {}
        for seed = 1, 3 do runs[seed] = Street.roll(Street.make(1500, seed, density), 0.35, allowed) end
        for i = 1, #goal.LEVELS do
          table.sort(runs, function(a, b) return (a.reached[i] or 1e9) < (b.reached[i] or 1e9) end)
          local t = runs[2].reached[i]
          cells[i] = string.format("%5s", t and goal.clock(t) or "-")
        end
        table.sort(runs, function(a, b) return a.radius < b.radius end)
        print(string.format("%7.1f %4.2f %6.2f | %s | %s%s", density, g, w, table.concat(cells, " "),
          size.text(runs[2].radius), runs[2].stuck and ", nothing left small enough" or ""))
      end
    end
  end
  size.GATE, size.GROWTH = gate, growth
end

if arg and arg[0] and arg[0]:find("street%.lua$") then main() end
return Street
