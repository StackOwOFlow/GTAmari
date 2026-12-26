-- Tests for mod/core/*.lua: the pure maths.
package.path = "./mod/?.lua;" .. package.path
local V, R = require("core.vec"), require("core.roll")
local S, K = require("core.size"), require("core.stick")

local function near(a, b, what, by)
  if math.abs(a - b) > (by or 1e-6) then error((what or "value") .. ": got " .. a .. ", want " .. b, 2) end
end
local function same(a, b, what, by) for _, k in ipairs({"x", "y", "z"}) do near(a[k], b[k], (what or "") .. "." .. k, by) end end

test("euler angles and matrices agree, also straight up", function()
  for _, r in ipairs({{0.3, -1.1, 2.5}, {-1.2, 3.0, -2.9}, {0, 0, 1}, {math.pi / 2, 0, 0.7}, {-math.pi / 2, 0, -2}}) do
    local m = V.from_euler(V.new(table.unpack(r)))
    local n = V.from_euler(V.to_euler(m))
    for i = 1, 3 do for j = 1, 3 do near(n[i][j], m[i][j], "m" .. i .. j, 1e-4) end end
  end
end)

test("a turn about z is the game's heading", function()
  same(V.apply(V.from_euler(V.new(0, 0, 0.8)), V.new(0, 1, 0)), V.forward(0.8), "forward")
end)

test("rolling forward carries the top forward, and a full circumference turns once", function()
  local r = 0.5
  local top = V.apply(R.spin(V.identity(), V.new(0, 0.1, 0), r), V.new(0, 0, 1))
  ok(top.y > 0 and math.abs(top.x) < 1e-9, "the top goes the way the ball goes")
  local rot, n = V.identity(), 360
  for _ = 1, n do rot = R.spin(rot, V.new(2 * math.pi * r / n, 0, 0), r) end
  same(V.apply(rot, V.new(1, 0, 0)), V.new(1, 0, 0), "after one turn", 1e-6)
end)

test("the ball swings round the player at a limited speed, the short way", function()
  local a = R.swing(3.0, -3.0, 0.45, 0.016)
  near(V.wrap(a - 3.0), R.TURN_SPEED * 0.016 / (0.45 + R.GAP), "over pi, not back through 0")
  near(R.swing(0, 1, 0.45, 0.016), R.TURN_SPEED * 0.016 / (0.45 + R.GAP), "step")
  near(R.swing(0, 0.01, 0.45, 0.016), 0.01, "no overshoot")
end)

test("sliding: stops at a wall, runs along it, is held in a corner, and backs out", function()
  local north = {normal = V.new(0, -1, 0), room = 0.02}
  same(R.slide(V.new(0, 0.1, 0), {north}), V.new(0, 0.02, 0), "head on")
  same(R.slide(V.new(0.1, 0.1, 0), {north}), V.new(0.1, 0.02, 0), "at an angle")
  local east = {normal = V.new(-1, 0, 0), room = 0}
  same(R.slide(V.new(0.1, 0.1, 0), {north, east}), V.new(0, 0.02, 0), "corner")
  same(R.slide(V.new(0, 0, 0), {{normal = V.new(0, -1, 0), room = -0.05}}), V.new(0, -0.05, 0), "from inside")
  same(R.slide(V.new(0, -0.1, 0), {north}), V.new(0, -0.1, 0), "away")
end)

test("the player is only moved when the ball is on top of them", function()
  eq(R.push_back(V.new(0, 0, 1), V.new(0, 2, 0.5), 0.5), nil)
  local p = R.push_back(V.new(0, 0, 1), V.new(0, 0.6, 0.5), 0.5)
  ok(p.y < 0 and p.z == 1, "moved back, same height")
end)

test("sizes: what sticks, how the ball grows, how it reads", function()
  local function box(x, y, z) return {min = V.new(-x / 2, -y / 2, 0), max = V.new(x / 2, y / 2, z)} end
  ok(S.sticks(box(0.52, 0.52, 0.52), 0.35) and not S.sticks(box(0.53, 0.53, 0.53), 0.35), "gate")
  ok(S.sticks(box(0.1, 0.4, 2.5), 0.425), "a sign on its post is a small thing")
  near(S.grow(1, box(0, 0, 0)), 1, "nothing adds nothing")
  local r = S.grow(0.35, box(0.1, 0.1, 0.2))
  ok(r > 0.35 and r < 0.36, "a can is a small step")
  eq(S.text(0.2265), "45cm 3mm")
  eq(S.text(1.075), "2m 15cm")
  ok(not S.sane(box(0, 1, 1)) and not S.sane(box(151, 1, 1)) and S.sane(box(1, 1, 1)), "sane")
end)

test("a stuck item keeps its place on the surface and the way it faced", function()
  local ball = {pos = V.new(5, 5, 1), rot = V.from_euler(V.new(0.4, 1.0, -2.0)), radius = 1}
  local dims = {min = V.new(-0.1, -0.1, 0), max = V.new(0.1, 0.1, 0.4)}   -- stands on its origin
  local item = {pos = V.new(6.5, 5, 0.8), rot = V.new(0, 0, 0.9), dims = dims}
  local offset, rot = K.place(ball, item)
  local world = V.mul(ball.rot, V.from_euler(rot))
  same(V.apply(world, V.new(0, 1, 0)), V.forward(0.9), "facing", 1e-6)
  local mid = V.add(V.add(ball.pos, V.apply(ball.rot, offset)), V.apply(world, V.new(0, 0, 0.2)))
  same(V.scale(V.sub(mid, ball.pos), 1 / V.dist(mid, ball.pos)), V.new(1, 0, 0), "same side of the ball", 1e-6)
  near(V.dist(mid, ball.pos), 1 + 0.2 * (0.5 - K.SINK), "on the surface")
end)

test("touching: the box counts, however it is turned, not its middle", function()
  local K = require("core.stick")
  local post = {pos = V.new(0, 0, 0), rot = V.new(0, 0, 0), dims = {min = V.new(-0.1, -0.1, 0), max = V.new(0.1, 0.1, 6)}}
  ok(K.touches({pos = V.new(0.5, 0, 0.4), radius = 0.4}, post), "at the foot of a tall post")
  ok(not K.touches({pos = V.new(0.7, 0, 0.4), radius = 0.4}, post), "beside it")
  post.rot = V.new(0, math.pi / 2, 0)   -- lying along x
  ok(not K.touches({pos = V.new(0, 0, 3), radius = 0.4}, post), "where it stood")
  ok(K.touches({pos = V.new(3, 0, 0.3), radius = 0.4}, post) or K.touches({pos = V.new(-3, 0, 0.3), radius = 0.4}, post), "along it")
end)

test("hard hits: how hard, how many, which way", function()
  local N = require("core.knock")
  near(N.impact(V.new(1, 5, 0), V.new(0, -0.1, 0)), 5, "straight part only")
  eq(N.impact(V.new(0, -5, 0), V.new(0, -1, 0)), 0, "moving away")
  eq(N.impact(V.new(0, 5, 0), V.new(0, 0, 0)), 0, "nothing pushed")
  eq(N.count(N.SPEED, 50), 0, "slow")
  eq(N.count(N.SPEED + 0.5, 3), 1, "at least one")
  eq(N.count(99, 100), 100 * N.MOST, "at most")
  eq(N.count(9, 0), 0, "nothing to lose")
  local hits = {n = 0, last = 0}
  eq(N.row(hits, 1000), false, "one")
  eq(N.row(hits, 2000), false, "two")
  eq(N.row(hits, 3000), true, "three in a row")
  eq(N.row(hits, 4000), false, "and a new row")
  eq(N.row(hits, 5000), false, "two again")
  eq(N.row(hits, 5001 + N.WINDOW), false, "too late for three")
  for i = 1, 8 do
    local w = N.way(V.new(0, -1, 0), i)
    ok(w.y < -0.3 and math.abs(w.x) > 0.6, "back and to a side")
  end
end)

test("losing an item undoes its growth", function()
  local d = {min = V.new(-0.1, -0.1, 0), max = V.new(0.1, 0.1, 0.3)}
  local r, more = S.grow(0.5, d)
  near(S.shrink(r, more), 0.5, "same again")
  eq(S.shrink(0.01, 1), 0, "never below nothing")
end)

test("the camera: further and higher for a bigger ball, smooth, and short of a wall", function()
  local C = require("core.camera")
  same(C.look(V.new(0, 0, 0.7)), V.forward(0.7), "level")
  ok(C.look(V.new(-0.5, 0, 0)).z < -0.4, "down")
  local p = C.pivot(V.new(0, 0, 1), V.new(0, 2, 5), 0, 1)
  same(p, V.new(0, 1, C.UP + C.UP_BY), "halfway")
  ok(C.distance(5) > C.distance(0.35) + 10, "further")
  near(C.ease(C.ease(1, 9, 0.01), 9, 0.03), C.ease(1, 9, 0.04), "any frame rate")
  eq(C.clear(4, nil), 4, "open")
  eq(C.clear(4, 9), 4, "wall far behind")
  near(C.clear(4, 2), 2 - C.CLEAR, "wall")
  eq(C.clear(4, 0.1), C.NEAREST, "wall right there")
end)

test("goals: time runs out, or the next one comes with more time, until the last", function()
  local G = require("core.goal")
  local g = G.new()
  local first, second = G.LEVELS[1], G.LEVELS[2]
  eq(G.step(g, 0.35, 10), nil, "on the way")
  near(g.left, first.time - 10, "clock")
  eq(G.step(g, first.size / 2, 10), "reached")
  near(g.left, first.time - 20 + second.time, "the rest is kept")
  eq(G.target(g), second.size / 2, "next")
  eq(G.step(g, 0.35, 1), nil, "smaller again: still the second")
  eq(G.step(g, 0.35, 9999), "over")
  g = G.new()
  eq(G.step(g, first.size / 2, 9999), "reached", "in the last moment")
  for i = 2, #G.LEVELS do eq(G.step(g, 99, 0), "reached", "goal " .. i) end
  eq(G.target(g), nil, "no more goals")
  eq(G.step(g, 0.35, 9999), nil, "nor a clock")
  for i = 2, #G.LEVELS do ok(G.LEVELS[i].size > G.LEVELS[i - 1].size, "goals get bigger") end
  eq(G.clock(125), "2:05")
  eq(G.clock(59.2), "1:00")
  eq(G.clock(0), "0:00")
end)

test("the pushing player's hands are on the ball at any size, and the head isn't in it", function()
  local body = {reach = 0.17, hands = 0.52, head = 0.7}
  for _, r in ipairs({0.425, 1, 3, 10}) do for _, giant in ipairs({1, 2, 5}) do
    local mid = r + R.gap(giant, r, body)   -- from the ball's middle to the player's
    local z = body.hands * giant - r
    ok(math.sqrt((mid - body.reach * giant) ^ 2 + z * z) >= r - 1e-6, "hands in the ball at " .. r .. " x" .. giant)
    ok(mid > 0, "in front")
    local back = R.push_back(V.new(0, 0, 1), V.new(0, mid, r), r, giant, body)
    eq(back, nil, "not put back where you belong")
  end end
  eq(R.gap(2), R.GAP * 2, "not measured")
end)

test("one thing never makes the ball leap", function()
  local r = S.grow(1.2, {min = V.new(0, 0, 0), max = V.new(1.9, 4.5, 1.4)})   -- a car
  near(r, 1.2 * 1.15 ^ (1 / 3), "a car on a 2.4 m ball")
end)
