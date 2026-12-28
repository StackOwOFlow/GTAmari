-- Tests for the whole mod in a small solid world (tools/world.lua), run offline: lua tools/test.lua
local W = dofile("tools/world.lua")
local V = require("core.vec")

local function active() return fake.mod_vh.exports.is_active() end
local function on() fake.press("PAGEDOWN") if not active() then error(fake.last_note(), 2) end end
local function errors() for _, l in ipairs(fake.logs) do if l:find("error", 1, true) then return l end end end
local function close(a, b, what, by) if math.abs(a - b) > (by or 0.02) then error(what .. ": got " .. a .. ", want " .. b, 2) end end

local function stuck(things)
  local n = 0
  for _, e in ipairs(things) do if e.parent then n = n + 1 end end
  return n
end
local function shown(text)
  for _, d in ipairs(fake.draws) do if d.kind == "text" and d.text == text then return d end end
end

test("the mod starts off, and idle frames call no natives", function()
  W.load()
  eq(fake.mod.id, "gtamari", "id")
  fake.frame(10)
  eq(active(), false, "active")
  eq(#fake.calls, 0, "native calls")
end)

test("the key turns it on and off, and off deletes the ball", function()
  W.load()
  on()
  local ball = W.ball
  ok(ball.ghost, "the ball doesn't collide")
  fake.frame(3)
  fake.press("PAGEDOWN")
  eq(active(), false, "after two")
  eq(ball.deleted, true, "ball deleted")
end)

test("L1 + D-pad Down turns it on once per press", function()
  W.load()
  fake.pad_state = {lb = true, down = true}
  fake.frame(5)
  eq(active(), true, "held")
  fake.pad_state = {lb = true}
  fake.frame()
  fake.pad_state = {lb = true, down = true}
  fake.frame()
  eq(active(), false, "again")
end)

test("a reload while on shuts down cleanly and comes back off; while off it does nothing", function()
  W.load()
  on()
  local ball = W.ball
  fake.reload()
  eq(ball.deleted, true, "ball deleted")
  eq(active(), false, "after the reload")
  local logs = #fake.logs
  fake.reload()
  eq(#fake.logs, logs, "log lines")
end)

test("walking rolls the ball ahead, on the ground, by the right amount", function()
  W.load()
  on()
  W.walk(0, 2, 100)   -- 3.2 m
  eq(errors(), nil, "errors")
  local p = W.ball.pos
  close(p.y, 3.2 + 0.35 + 0.55, "ahead of the player")
  close(p.x, 0, "straight")
  close(p.z, 0.35, "on the ground")
  local top = V.apply(V.from_euler(W.ball.rot), V.new(0, 0, 1))
  local turned = (p.y - (0.425 + 0.55)) / 0.35
  close(top.z, math.cos(turned), "turned", 0.05)
end)

test("turning round swings the ball round, not through, the player", function()
  W.load()
  on()
  fake.frame()
  fake.player.heading = 3.0
  local nearest = 9
  for _ = 1, 120 do fake.frame() nearest = math.min(nearest, V.dist(V.new(W.ball.pos.x, W.ball.pos.y, 0), V.new(0, 0, 0))) end
  close(nearest, 0.9, "distance kept", 0.03)
  close(W.ball.pos.y, math.cos(3.0) * 0.9, "behind now")
end)

test("a wall stops the ball and the player behind it", function()
  W.load()
  W.wall(V.new(-20, 4, 0), V.new(20, 5, 6))
  on()
  W.walk(0, 3, 200)
  eq(errors(), nil, "errors")
  ok(W.ball.pos.y <= 4 - 0.35 + 0.01, "ball at " .. W.ball.pos.y)
  ok(fake.player.pos.y < 3.4, "player at " .. fake.player.pos.y)
end)

test("with the ball stuck at a wall the player isn't put back every frame, so they can turn round", function()
  W.load()
  W.wall(V.new(-20, 4, 0), V.new(20, 5, 6))
  on()
  local move, moved = fake.natives["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"], 0
  fake.natives["ENTITY::SET_ENTITY_COORDS_NO_OFFSET"] = function(e, p) if e == fake.player then moved = moved + 1 end move(e, p) end
  W.walk(0, 2, 300)
  ok(moved > 0 and moved < 60, "put back " .. moved .. " times")
  moved = 0
  fake.frame(100)
  eq(moved, 0, "standing there")
end)

test("a thing the game can't attach is left alone, and not tried again", function()
  for _, fail in ipairs({function() error("faulted") end, function() end}) do
    fake.reset()
    W.load()
    local can = W.thing("object", V.new(0, 2.5, 0.1), V.new(0.05, 0.05, 0.1))
    local tries = 0
    fake.natives["ENTITY::ATTACH_ENTITY_TO_ENTITY"] = function() tries = tries + 1 fail() end
    on()
    W.walk(0, 2, 150)
    eq(errors(), nil, "errors")
    eq(tries, 1, "tries")
    eq(can.ghost, false, "solid")
    eq(W.pins, 0, "pins")
    ok(fake.mod_vh.exports.is_active(), "the round goes on")
  end
end)

test("a thing the game can't attach: a copy goes on the ball, and the real one comes back at the end", function()
  W.load()
  local can = W.thing("object", V.new(0, 2.5, 0.1), V.new(0.05, 0.05, 0.1))
  fake.models[can.model] = {name = "can", kind = "object"}
  local attach = fake.natives["ENTITY::ATTACH_ENTITY_TO_ENTITY"]
  fake.natives["ENTITY::ATTACH_ENTITY_TO_ENTITY"] = function(e, ...)
    if e == can then error("faulted") end
    e.pins = 1   -- a script's own object needs no pin
    attach(e, ...)
  end
  local ball
  on()
  ball = W.ball
  W.walk(0, 2, 150)
  eq(errors(), nil, "errors")
  local copy
  for _, e in ipairs(fake.entities) do if e.parent == ball then copy = e end end
  ok(copy and copy ~= can and copy.model == can.model, "a copy is on the ball")
  ok(can.hidden and can.ghost, "the real one is hidden")
  fake.press("PAGEDOWN")
  eq(copy.deleted, true, "the copy is deleted")
  ok(not can.hidden and not can.ghost, "the real one is back")
  close(can.pos.y, 2.5, "in its place", 1e-4)
  eq(W.pins, 0, "pins")
end)

test("past the limit the smallest thing stays rolled up: hidden at home until the end", function()
  W.load()
  local cans = {}
  for i = 1, 185 do
    local h = i == 50 and 0.03 or 0.05
    cans[i] = W.thing("object", V.new(0, 1.5 + i * 0.1, h), V.new(0.02, 0.02, h))
  end
  on()
  W.walk(0, 2, 680)
  eq(errors(), nil, "errors")
  eq(stuck(cans), 180, "on the ball")
  ok(cans[50].hidden and cans[50].ghost and not cans[50].parent, "the smallest is hidden")
  ok(shown("185 things"), "all are counted")
  fake.press("PAGEDOWN")
  for i, c in ipairs(cans) do
    ok(not c.hidden and not c.ghost and not c.parent, "can " .. i .. " is back")
    close(c.pos.y, 1.5 + i * 0.1, "can " .. i, 1e-4)
  end
  eq(W.pins, 0, "pins")
end)

test("a curb is climbed", function()
  W.load()
  W.wall(V.new(-20, 3, 0), V.new(20, 50, 0.15))
  on()
  W.walk(0, 2, 200)
  close(W.ball.pos.z, 0.5, "on the curb")
end)

test("small things stick, move with the ball, and go back when it ends", function()
  W.load()
  local can = W.thing("object", V.new(0, 2.5, 0.1), V.new(0.05, 0.05, 0.1))
  local bench = W.thing("object", V.new(3, 2.5, 0.4), V.new(1, 0.3, 0.4))
  on()
  W.walk(0, 2, 150)
  eq(errors(), nil, "errors")
  eq(can.parent, W.ball, "the can is on the ball")
  ok(V.dist(W.frame(can), W.ball.pos) < 0.5, "close to it")
  eq(bench.parent, nil, "the bench is not")
  eq(W.open, 0, "item sets left open")
  fake.press("PAGEDOWN")
  eq(can.parent, nil, "let go")
  close(can.pos.y, 2.5, "back where it was", 1e-4)
  close(can.pos.z, 0.1, "at its height", 1e-4)
  eq(can.ghost, false, "solid again")
end)

test("too big for now is a wall, and after growing it sticks", function()
  local function crate(y) return W.thing("object", V.new(0, y, 0.45), V.new(0.45, 0.45, 0.45)) end
  W.load()
  local first = crate(4)
  on()
  W.walk(0, 2, 200)
  eq(first.parent, nil, "too big")
  ok(W.ball.pos.y < 3.6, "stopped at it")

  fake.reset()
  W.load()
  for i = 1, 170 do W.thing("object", V.new(0, 1.5 + i * 0.12, 0.11), V.new(0.11, 0.11, 0.11)) end
  local later = crate(25)
  on()
  W.walk(0, 2, 900)
  eq(errors(), nil, "errors")
  eq(later.parent, W.ball, "sticks now")
end)

-- Ten cans on the way to a wall at y = 12.
local function cans_and_wall()
  W.load()
  W.wall(V.new(-20, 12, 0), V.new(20, 13, 6))
  local cans = {}
  for i = 1, 10 do cans[i] = W.thing("object", V.new(0, 1.5 + i * 0.4, 0.1), V.new(0.05, 0.05, 0.1)) end
  on()
  return cans
end

-- Runs into the wall at y = 12 TIMES times.
local function ram(times)
  for i = 1, times do
    if i > 1 then fake.player.pos = V.new(0, 9, 1) fake.frame(5) end
    W.walk(0, 6.5, i == 1 and 135 or 50)
  end
end

test("walking into a wall loses nothing, sprinting into it knocks the newest things off", function()
  local cans = cans_and_wall()
  W.walk(0, 2, 420)
  eq(errors(), nil, "errors")
  eq(stuck(cans), 10, "after walking")

  fake.reset()
  cans = cans_and_wall()
  W.walk(0, 6.5, 95)   -- 9.9 m: nearly there
  eq(stuck(cans), 10, "before the wall")
  W.walk(0, 6.5, 40)   -- into it, and on pushing for half a second
  eq(stuck(cans), 10, "one crash is forgiven")
  fake.reset()
  cans = cans_and_wall()
  ram(3)
  eq(errors(), nil, "errors")
  eq(stuck(cans), 9, "after three in a row")
  local can = cans[10]
  eq(can.parent, nil, "the newest is off")
  eq(can.ghost, false, "solid again")
  ok(can.awake and can.vel.z > 0, "thrown")
  ok(can.pos.y < 11.9, "not in the wall")
  ok(W.ball.pos.y <= 12 - 0.35 + 0.01, "nor is the ball: " .. W.ball.pos.y)
  fake.press("PAGEDOWN")
  eq(W.pins, 0, "pins left")
  close(can.pos.y, 5.5, "home again", 1e-4)
  close(cans[1].pos.y, 1.9, "and the first", 1e-4)
end)

test("a knocked-off thing can stick again, and still goes to its first place", function()
  local cans = cans_and_wall()
  ram(3)
  local can = cans[10]
  eq(can.parent, nil, "off")
  can.pos = V.new(W.ball.pos.x, W.ball.pos.y, 0.1)
  fake.frame(5)
  eq(can.parent, nil, "not at once")
  fake.frame(120)
  eq(can.parent, W.ball, "later")
  fake.press("PAGEDOWN")
  close(can.pos.y, 5.5, "home", 1e-4)
end)

test("turning on the spot next to a wall is not a crash", function()
  W.load()
  W.wall(V.new(-20, 4.6, 0), V.new(20, 6, 6))
  local can = W.thing("object", V.new(0, 1.5, 0.1), V.new(0.05, 0.05, 0.1))
  on()
  W.walk(0, 2, 125)   -- 4 m
  fake.player.heading = math.pi
  fake.frame(60)
  fake.player.heading = 0
  fake.frame(60)
  eq(can.parent, W.ball, "still on")
end)

test("a knocked-off car you get into stays where it is", function()
  W.load()
  W.wall(V.new(-20, 12, 0), V.new(20, 13, 6))
  local car = W.thing("vehicle", V.new(0, 3, 0.1), V.new(0.05, 0.08, 0.05))   -- a toy, so the ball takes it at once
  on()
  ram(3)
  eq(errors(), nil, "errors")
  eq(car.parent, nil, "off")
  local y = car.pos.y
  fake.enter(car)
  fake.frame()
  eq(active(), false, "ended")
  close(car.pos.y, y, "not moved", 1e-6)
end)

test("a wall behind something small still stops the ball", function()
  W.load()
  W.wall(V.new(-20, 4, 0), V.new(20, 5, 6))
  W.thing("object", V.new(0, 3.99, 0.35), V.new(0.1, 0.01, 0.1))   -- a sign on the wall
  on()
  local furthest = 0
  for _ = 1, 100 do W.walk(0, 6.5, 1) furthest = math.max(furthest, W.ball.pos.y) end
  ok(furthest <= 4 - 0.35 + 0.01, "ball got to " .. furthest)
end)

test("people and cars stick once the ball is big, and the smallest item goes back past the limit", function()
  W.load()
  local person = W.thing("ped", V.new(0, 100, 1), V.new(0.3, 0.3, 0.9))
  local car = W.thing("vehicle", V.new(0, 120, 0.7), V.new(0.9, 2.2, 0.7))
  local first
  local y = 2.0
  for i = 1, 260 do   -- each one about as big as the ball can take by then
    local h = 0.11 * 1.012 ^ i
    local e = W.thing("object", V.new(0, y, h), V.new(h, h, h))
    y = y + 2 * h + 0.3
    first = first or e
  end
  person.pos.y, car.pos.y = y + 5, y + 15
  on()
  W.walk(0, 6, math.ceil((y + 20) / 6 / 0.016))
  eq(errors(), nil, "errors")
  eq(person.parent, W.ball, "person")
  eq(car.parent, W.ball, "car")
  eq(first.parent, nil, "the smallest is off again")
  close(first.pos.y, 2.0, "where it was", 1e-4)
  local on_it = 0
  for _, e in ipairs(fake.entities) do if e.parent == W.ball then on_it = on_it + 1 end end
  ok(on_it <= 180, on_it .. " items")
end)

local function crowd_round()   -- a ball big enough for people, and one who plays a scene in its way
  W.load()
  local y = 2.0
  for i = 1, 260 do
    local h = 0.11 * 1.012 ^ i
    W.thing("object", V.new(0, y, h), V.new(h, h, h))
    y = y + 2 * h + 0.3
  end
  return W.thing("ped", V.new(0, y + 5, 1), V.new(0.3, 0.3, 0.9), {scene = true}), math.ceil((y + 20) / 6 / 0.016)
end
local function off_by(e) return V.dist(fake.natives["ENTITY::GET_ENTITY_COORDS"](e), W.ball.pos) end

test("someone who plays a scene comes along with the ball and doesn't stay standing there", function()
  local person, frames = crowd_round()
  on()
  W.walk(0, 6, frames)
  eq(errors(), nil, "errors")
  eq(person.parent, W.ball, "on the ball")
  ok(off_by(person) < 12 and person.scene == nil, "not where it was: " .. off_by(person))
end)

test("someone on a chair is picked up from it", function()
  local person, frames = crowd_round()
  local chair = W.thing("object", V.new(person.pos.x, person.pos.y, 1), V.new(0.3, 0.3, 0.5), {mission = true})
  person.parent, person.offset, person.offset_rot = chair, V.new(0, 0, 0), V.new(0, 0, 0)
  on()
  W.walk(0, 6, frames)
  eq(errors(), nil, "errors")
  eq(person.parent, W.ball, "on the ball")
end)

test("someone who slips off the ball, or back into a scene, is put on it again; off, they are home", function()
  local person, frames = crowd_round()
  local home = V.new(person.pos.x, person.pos.y, person.pos.z)
  on()
  W.walk(0, 6, frames)
  person.parent = nil
  fake.frame(300)
  eq(person.parent, W.ball, "slipped off")
  person.scene, person.pos = true, V.new(home.x, home.y - 40, home.z)
  fake.frame(300)
  eq(person.scene, nil, "in a scene")
  eq(person.parent, W.ball, "on the ball again")
  fake.press("PAGEDOWN")
  eq(errors(), nil, "errors")
  eq(person.parent, nil, "off")
  close(V.dist(person.pos, home), 0, "home")
end)

test("the game puts a new one where the ball took a thing: hidden for the round, and one of them is there after it", function()
  for _, forgot in ipairs({false, true}) do
    fake.reset()
    W.load()
    local half = V.new(0.05, 0.05, 0.05)
    local can = W.thing("object", V.new(0, 2.5, 0.05), half)
    on()
    W.walk(0, 2, 150)
    eq(can.parent, W.ball, "on the ball")
    if forgot then can.deleted = true end
    local new = W.thing("object", V.new(0, 2.5, 0.05), half, {model = can.model})
    fake.frame(20)
    eq(new.hidden, true, "the new one is hidden")
    eq(new.parent, nil, "and stays there")
    fake.press("PAGEDOWN")
    eq(errors(), nil, "errors")
    eq(new.hidden == true, not forgot, "the new one after the round")
    if not forgot then close(can.pos.y, 2.5, "the first one is home") eq(can.hidden, false, "and shown") end
    eq(W.pins, 0, "pins")
  end
end)

test("the story's things, held things, and the player are left alone", function()
  W.load()
  local small = V.new(0.05, 0.05, 0.05)
  local mission = W.thing("object", V.new(0, 1.5, 0.05), small, {mission = true})
  local owner = W.thing("ped", V.new(50, 0, 1), V.new(0.3, 0.3, 0.9))
  local held = W.thing("object", V.new(0, 0, 0), small, {parent = owner, offset = V.new(-50, 2, -0.9), offset_rot = V.new(0, 0, 0)})
  on()
  W.walk(0, 2, 100)
  eq(errors(), nil, "errors")
  eq(mission.parent, nil, "mission")
  eq(held.parent, owner, "held")
  eq(fake.player.parent, nil, "player")
end)

test("an error puts everything back and says so", function()
  W.load()
  local can = W.thing("object", V.new(0, 1.5, 0.1), V.new(0.05, 0.05, 0.1))
  on()
  W.walk(0, 2, 60)
  eq(can.parent, W.ball, "stuck")
  fake.natives["ENTITY::GET_ENTITY_HEADING"] = function() error("the game said no") end
  fake.frame()
  eq(active(), false, "off")
  eq(can.parent, nil, "let go")
  eq(W.ball.deleted, true, "ball deleted")
  ok(errors():find("the game said no", 1, true), "logged")
end)

test("getting into a vehicle or dying ends it", function()
  W.load()
  on()
  fake.enter(W.thing("vehicle", V.new(9, 9, 1), V.new(1, 2, 1)))
  fake.frame()
  eq(active(), false, "vehicle")
  fake.enter(nil)
  on()
  fake.player.dead = true
  fake.frame()
  eq(active(), false, "dead")
end)

test("it starts with the buffers of ViceHook 0.31.0 and newer", function()
  W.load()
  fake.new_buffers = true
  on()
  eq(active(), true, "active")
  eq(errors(), nil, "errors")
end)

test("without a provable buffer address it refuses to start", function()
  W.load()
  fake.mod_vh.mem_read = function() return nil end
  fake.press("PAGEDOWN")
  eq(active(), false, "active")
  ok(fake.last_note():find("can't run here", 1, true), fake.last_note())
  eq(#fake.spawned, 0, "spawned")
end)

test("sizes come from the game's own table, for keys above 2^63 too", function()
  W.load()
  local can = W.thing("object", V.new(0, 1.7, 0.1), V.new(0.05, 0.05, 0.1), {model = 0xA44FF0A8FFD52E12})
  ok(can.model < 0, "a negative key")
  local none = fake.vehicle(12345, V.new(0, 2.0, 0.1))   -- in no table
  none.kind = "object"
  local palm = W.thing("object", V.new(0, 2.4, 0.1), V.new(0.1, 0.1, 0.1))   -- a thin trunk to a ray
  W.model(palm.model, {min = V.new(-2, -2, 0), max = V.new(2, 2, 6)})
  on()
  W.walk(0, 2, 100)
  eq(errors(), nil, "errors")
  eq(can.parent, W.ball, "the can sticks")
  eq(none.parent, nil, "a thing without a size doesn't")
  eq(palm.parent, nil, "nor does the palm")
end)

test("another version of the game: it refuses to start", function()
  W.load()
  fake.memory[fake.game_base + 0xBF810] = ("x"):rep(64)
  fake.press("PAGEDOWN")
  eq(active(), false, "active")
  ok(fake.last_note():find("version of the game", 1, true), fake.last_note())
  eq(#fake.spawned, 0, "spawned")
end)

test("the camera is behind the ball, looks the game camera's way, and stays out of walls", function()
  W.load()
  on()
  W.view = V.new(-0.2, 0, 0)
  W.walk(0, 2, 100)
  eq(errors(), nil, "errors")
  ok(W.cam.shown, "shown")
  eq(W.cam.fov, 50.0, "fov")
  close(W.cam.rot.x, -0.2, "same turn")
  ok(W.cam.pos.y < fake.player.pos.y - 2.5, "behind the player")
  ok(W.cam.pos.z > 1.5, "above")
  W.view = V.new(0, 0, math.pi / 2)   -- looks to -x, so it stands at +x
  fake.frame()
  ok(W.cam.pos.x > 3, "swung round")
  W.wall(V.new(2, -50, 0), V.new(3, 50, 9))
  fake.frame()
  ok(W.cam.pos.x > 3, "no jump")
  for _ = 1, 60 do fake.frame() end
  close(W.cam.pos.x, 1.7, "in front of the wall")
  W.view = V.new(0.6, 0, 0)   -- looking up: not under the ground
  for _ = 1, 60 do fake.frame() end
  ok(W.cam.pos.z > 0.1, "above the ground: " .. W.cam.pos.z)
end)

test("the camera moves back smoothly as the ball grows", function()
  W.load()
  for i = 1, 60 do W.thing("object", V.new(0, 1.5 + i * 0.15, 0.11), V.new(0.11, 0.11, 0.11)) end
  on()
  fake.frame()
  local function back() return (fake.player.pos.y + W.ball.pos.y) / 2 - W.cam.pos.y end
  local first, last, jump = back(), back(), 0
  for _ = 1, 350 do
    W.walk(0, 2, 1)
    jump, last = math.max(jump, math.abs(back() - last)), back()
  end
  ok(last > first + 0.3, "from " .. first .. " to " .. last)
  ok(jump < 0.05, "a jump of " .. jump)
end)

test("the game's camera comes back however the mode ends", function()
  local ends = {
    key = function() fake.press("PAGEDOWN") end,
    death = function() fake.player.dead = true fake.frame() end,
    vehicle = function() fake.enter(W.thing("vehicle", V.new(9, 9, 1), V.new(1, 2, 1))) fake.frame() end,
    reload = function() fake.reload() end,
    ["ball gone"] = function() W.ball.deleted = true fake.natives["ENTITY::DOES_ENTITY_EXIST"] = function(e) return e ~= nil and not e.deleted end fake.frame() end,
    ["camera error"] = function() fake.natives["CAM::SET_CAM_ROT"] = function() error("no") end fake.frame() end,
  }
  for what, finish in pairs(ends) do
    fake.reset()
    W.load()
    on()
    fake.frame(3)
    ok(W.cam and W.cam.shown, what .. ": shown before")
    finish()
    eq(active(), false, what)
    eq(W.cams, 0, what .. ": cameras left")
  end
  fake.reset()   -- the very first frame fails, after the camera was made
  W.load()
  on()
  fake.natives["CAM::SET_CAM_COORD"] = function() error("no") end
  fake.frame()
  eq(active(), false, "first frame")
  eq(W.cams, 0, "first frame: cameras left")
end)

test("without a camera, or when it can't be given back, the rest still works", function()
  W.load()
  local can = W.thing("object", V.new(0, 1.5, 0.1), V.new(0.05, 0.05, 0.1))
  fake.natives["CAM::CREATE_CAMERA"] = function() return -1 end
  on()
  W.walk(0, 2, 60)
  eq(errors(), nil, "errors")
  eq(can.parent, W.ball, "stuck")
  fake.reset()
  W.load()
  can = W.thing("object", V.new(0, 1.5, 0.1), V.new(0.05, 0.05, 0.1))
  on()
  W.walk(0, 2, 60)
  fake.natives["CAM::DESTROY_CAM"] = function() error("no") end
  fake.press("PAGEDOWN")
  eq(can.parent, nil, "let go")
  eq(W.ball.deleted, true, "ball deleted")
end)


test("out of time: the mode ends, says so, and puts everything back", function()
  W.load()
  local can = W.thing("object", V.new(0, 1.5, 0.1), V.new(0.05, 0.05, 0.1))
  on()
  W.walk(0, 2, 70)   -- 1.1 s
  eq(can.parent, W.ball, "stuck")
  ok(shown("Goal 2m 00cm") and shown("3:59"), "goal shown, clock running")
  local ms = fake.frame_ms
  fake.frame_ms = 60000   -- the game was paused for a minute
  fake.frame()
  fake.frame_ms = ms
  ok(shown("3:59"), "a pause doesn't count")
  fake.frame(math.ceil(205 / 0.016))
  eq(active(), true, "not yet")
  local red = false
  for _, d in ipairs(fake.draws) do if d.kind == "text" and d.color == 0xFF5050FF then red = true end end
  ok(not red, "35 s left: not red yet")
  fake.frame(math.ceil(20 / 0.016))
  for _, d in ipairs(fake.draws) do if d.kind == "text" and d.color == 0xFF5050FF then red = true end end
  ok(red, "red near the end")
  fake.frame(math.ceil(20 / 0.016))
  eq(errors(), nil, "errors")
  eq(active(), false, "ended")
  ok(fake.last_note():find("Time's up", 1, true), fake.last_note())
  eq(can.parent, nil, "let go")
  eq(#fake.draws, 0, "nothing drawn any more")
  on()
  fake.frame()
  ok(shown("4:00"), "a new round has a full clock")
end)

test("reaching the goal brings the next one", function()
  W.load()
  for i = 1, 130 do W.thing("object", V.new(0, 1.5 + i * 0.1, 0.2), V.new(0.2, 0.2, 0.2)) end
  on()
  W.walk(0, 2, 700)
  eq(errors(), nil, "errors")
  ok(fake.last_note():find("Next: 4m 00cm", 1, true), fake.last_note())
  ok(shown("Goal 4m 00cm"), "shown")
end)

-- Which sounds were started, in order. MS: how long each plays (the fake's never end by themselves).
local function listen(ms)
  local names, audio, ends = {}, fake.mod_vh.audio, {}
  local play, playing = audio.play, audio.playing
  audio.play = function(name, opts)
    local id, why = play(name, opts)
    if id then names[#names + 1] = name:match("^(%w+)%.wav$") ends[id] = fake.mod_vh.ticks() + ms end
    return id, why
  end
  audio.playing = function(id)
    if ends[id] and fake.mod_vh.ticks() >= ends[id] then fake.sounds[id] = nil end
    return playing(id)
  end
  return names
end
local function heard(names, what)
  local n = 0
  for _, name in ipairs(names) do if name == what then n = n + 1 end end
  return n
end

test("sounds: quick pickups climb the scale, a pause starts it again, a crash is heard once", function()
  W.load()
  W.wall(V.new(-20, 12, 0), V.new(20, 13, 6))
  for _, y in ipairs({1.9, 2.3, 2.7, 7}) do W.thing("object", V.new(0, y, 0.1), V.new(0.05, 0.05, 0.1)) end
  on()
  local names = listen(140)
  W.walk(0, 2, 280)
  eq(errors(), nil, "errors")
  eq(table.concat(names, " "), "pop1 pop2 pop3 pop1", "sounds")
  W.walk(0, 6.5, 100)
  eq(heard(names, "crash"), 1, "crashes")
end)

test("sounds: the goal and the end of time are heard, and too many at once is no error", function()
  W.load()
  for i = 1, 130 do W.thing("object", V.new(0, 1.5 + i * 0.1, 0.2), V.new(0.2, 0.2, 0.2)) end
  on()
  local names = listen(1e9)   -- they never end, the worst case
  W.walk(0, 2, 700)
  eq(errors(), nil, "errors")
  for _, l in ipairs(fake.logs) do ok(not l:find("no sounds", 1, true), l) end
  eq(heard(names, "goal"), 1, "goal")
  ok(#names <= 9, #names .. " at once")
  local goal = require("core.goal")
  fake.frame(math.ceil((goal.LEVELS[1].time + goal.LEVELS[2].time) / 0.016))
  eq(active(), false, "ended")
  eq(heard(names, "over"), 1, "over")
end)

test("sounds: when they can't play, it is logged once and the ball rolls on", function()
  for _, broken in ipairs({function() return nil, "no sound here" end, function() error("no sound here") end}) do
    fake.reset()
    W.load()
    local cans = {}
    for i = 1, 4 do cans[i] = W.thing("object", V.new(0, 1.5 + i * 0.4, 0.1), V.new(0.05, 0.05, 0.1)) end
    fake.mod_vh.audio.play = broken
    on()
    W.walk(0, 2, 150)
    eq(stuck(cans), 4, "stuck")
    local n = 0
    for _, l in ipairs(fake.logs) do if l:find("no sound here", 1, true) then n = n + 1 end end
    eq(n, 2, "log lines")   -- the music, and the first pop
  end
end)

test("stride: you step over a low wall and onto a low terrace, not over a high wall, and never while standing", function()
  local function walk(top, thick, frames)
    fake.reset()
    W.load()
    W.wall(V.new(-20, 3, 0), V.new(20, 3 + thick, top))
    on()
    local high = 0
    for _ = 1, frames do W.walk(0, 2, 1) high = math.max(high, fake.player.pos.z) end
    eq(errors(), nil, "errors")
    ok(not fake.player.ghost, "solid again")
    return high, fake.player.pos
  end
  local high, at = walk(0.5, 0.2, 200)
  ok(high > 1.4 and high < 1.7, "over the top, went to " .. high)
  close(at.z, 1, "down again", 0.1)
  high, at = walk(0.5, 40, 200)
  close(at.z, 1.5, "up on it", 0.1)
  high = walk(2.5, 0.2, 200)
  close(high, 1, "a high wall stays a wall", 0.05)
  fake.reset()
  W.load()
  W.wall(V.new(-20, 0.5, 0), V.new(20, 0.7, 0.5))
  on()
  fake.frame(60)
  close(fake.player.pos.z, 1, "standing", 0.05)
end)

test("music: it plays again and again during a round, your own file if you name one, and stops with it", function()
  W.load()
  local function tune() for _, s in pairs(fake.sounds) do if s.loop then return s end end end
  on()
  eq(tune().file, "music.wav", "ours")
  eq(tune().volume, 0.5, "volume")
  fake.press("PAGEDOWN")
  eq(tune(), nil, "stopped")
  fake.files["music.mp3"], fake.files["gtamari.ini"] = "x", "music_file = music.mp3"
  on()
  eq(tune().file, "music.mp3", "yours")
end)

test("what is on the ball is no wall for it, even when rays still hit it, as they do cars", function()
  W.load()
  on()
  local car = W.thing("vehicle", V.new(0, 3, 0.5), V.new(0.25, 0.25, 0.25))
  W.walk(0, 2, 90)
  ok(car.parent, "it stuck")
  W.rays_hit_attached = true
  local y = W.ball.pos.y
  W.walk(0, 2, 120)
  W.rays_hit_attached = nil
  ok(W.ball.pos.y > y + 3, "it rolled on: " .. W.ball.pos.y - y)
end)

test("after a round your own character is told to stand still, once the game has had time to walk it off", function()
  W.load()
  on()
  fake.press("PAGEDOWN")
  local n = 0
  fake.natives["TASK::CLEAR_PED_TASKS"] = function() n = n + 1 end
  fake.frame(100)
  eq(n, 0, "you were yourself all along: left alone")
end)

local function drive(x, y, frames)
  fake.pad_state = {lx = x, ly = y}
  for _ = 1, frames do fake.frame() end
end

test("the stick rolls the ball at a steady speed, you stay behind it, and it stops when you let go", function()
  W.load()
  W.view = V.new(0, 0, 0)
  on()
  drive(0, 1, 60)
  local slow, fast = 99, 0
  for _ = 1, 120 do
    local y = W.ball.pos.y
    drive(0, 1, 1)
    local d = W.ball.pos.y - y
    slow, fast = math.min(slow, d), math.max(fast, d)
  end
  ok(slow > 0.06 and fast < slow * 1.1, "steady: " .. slow .. " to " .. fast)
  local gap = W.ball.pos.y - fake.player.pos.y
  ok(gap > 0.6 and gap < 1.2, "behind it, by " .. gap)
  drive(0, 0, 60)
  local y = W.ball.pos.y
  drive(0, 0, 30)
  close(W.ball.pos.y, y, "stopped")
  drive(1, 0, 90)
  ok(W.ball.pos.x > 2, "and to the right")
  eq(errors(), nil, "errors")
end)

test("driving: a thin post doesn't stop the ball, a wall does", function()
  W.load()
  W.view = V.new(0, 0, 0)
  W.wall(V.new(-0.03, 5, 0), V.new(0.03, 5.06, 3))
  W.wall(V.new(-9, 12, 0), V.new(9, 12.5, 3))
  on()
  drive(0, 1, 300)
  ok(W.ball.pos.y > 11 and W.ball.pos.y < 12 or math.abs(W.ball.pos.x) > 9, "at the wall or past its end: " .. W.ball.pos.x .. " " .. W.ball.pos.y)
  ok(fake.player.pos.y < W.ball.pos.y, "you didn't pass it")
end)

test("near the game's limit of handles nothing is searched any more", function()
  W.load()
  local can = W.thing("object", V.new(0, 3, 0.1), V.new(0.05, 0.05, 0.1))
  fake.memory[fake.game_base + 0x98F84A0] = string.pack("<I8", 0x6000)
  fake.memory[0x6000] = string.pack("<I8I4I4I4", 0, 32, 1850, 1600)
  on()
  W.walk(0, 2, 200)
  eq(can.parent, nil, "left alone")
  fake.memory[0x6000] = string.pack("<I8I4I4I4", 0, 32, 1850, 900)
  can.pos = V.new(0, W.ball.pos.y + 1, 0.1)
  W.walk(0, 2, 200)
  eq(can.parent, W.ball, "picked up again")
end)

test("driving into something with a way round it: the ball rolls round it", function()
  W.load()
  W.view = V.new(0, 0, 0)
  W.wall(V.new(-1.2, 6, 0), V.new(0.8, 10, 1.5))   -- a parked car
  on()
  drive(0, 1, 420)
  ok(W.ball.pos.y > 12, "past it: " .. W.ball.pos.y)
  eq(errors(), nil, "errors")
end)

test("driving past the corner of a parked car beside a curb: it never jolts back", function()
  W.load()
  W.view = V.new(0, 0, 0)
  W.wall(V.new(-2.4, 6, 0), V.new(-0.2, 10, 1.5))   -- only the corner is in the way
  on()
  local last = W.ball.pos.y
  for i = 1, 300 do
    drive(0, 1, 1)
    ok(W.ball.pos.y > last - 0.05, "jolt at " .. last)
    last = W.ball.pos.y
  end
  ok(last > 14, "past it: " .. last)
end)

test("the camera looks over a wall behind you instead of coming up close", function()
  local camera = require("core.camera")
  local rot = camera.tilt(V.new(-0.2, 0, 1), 0.6)
  ok(math.abs(rot.x + 0.8) < 1e-9 and rot.z == 1, "further down, the same way")
  eq(camera.tilt(V.new(-1.4, 0, 0), 0.6).x, -1.4, "never past straight down")
end)

for _, r in ipairs({1, 4}) do
  test(r == 1 and "a small ball doesn't go through a wall" or "a big ball goes through what it can't take after a moment", function()
    W.load(r)
    W.view = V.new(0, 0, 0)
    W.wall(V.new(-200, 14, 0), V.new(200, 16, 60))
    on()
    drive(0, 1, 500)
    if r == 1 then ok(W.ball.pos.y < 14, "stopped: " .. W.ball.pos.y) else ok(W.ball.pos.y > 20, "through: " .. W.ball.pos.y) end
    eq(errors(), nil, "errors")
  end)
end

test("you walk while you push: the legs swing, and stop when the ball does", function()
  W.load()
  W.view = V.new(0, 0, 0)
  local swings, clear = {}, 0
  local turn, back = fake.mod_vh.bone_rotation, fake.mod_vh.bone_rotation_clear
  fake.mod_vh.bone_rotation = function(p, bone, x, y, z) if bone == "SKEL_L_THIGH" then swings[#swings + 1] = z end return turn(p, bone, x, y, z) end
  fake.mod_vh.bone_rotation_clear = function(p, bone) if bone == "SKEL_L_THIGH" then clear = #swings end return back(p, bone) end
  on()
  drive(0, 1, 200)
  local least, most = math.huge, -math.huge
  for _, z in ipairs(swings) do least, most = math.min(least, z), math.max(most, z) end
  ok(least < -30 and most > 35, "forward and back: " .. least .. " to " .. most)
  drive(0, 0, 200)
  local n = #swings
  drive(0, 0, 30)
  ok(#swings == n and clear == n, "they stand")
end)

test("a small ball wedged on all sides rolls back the way it came", function()
  W.load()
  W.view = V.new(0, 0, 0)
  on()
  drive(0, 1, 200)
  local y = W.ball.pos.y
  W.wall(V.new(-9, y + 0.6, 0), V.new(9, y + 0.9, 3))
  W.wall(V.new(-9, y - 0.9, 0), V.new(9, y - 0.6, 3))
  W.wall(V.new(-0.9, y - 0.9, 0), V.new(-0.6, y + 0.9, 3))
  W.wall(V.new(0.6, y - 0.9, 0), V.new(0.9, y + 0.9, 3))
  local least = y
  for _ = 1, 400 do drive(0, 1, 1) least = math.min(least, W.ball.pos.y) end
  ok(least < y - 1.4, "back out: " .. least - y)
  eq(errors(), nil, "errors")
end)
