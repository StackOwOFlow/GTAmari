-- The game layer: every native the mod uses, behind plain functions. Checked against ViceHook 0.30.0 to 0.36.0's source.
local V = require("core.vec")
local S = require("core.size")
local G = {}
local native = vh.native

-- ---- memory ----------------------------------------------------------------------------------------------------
-- Natives that answer through a pointer can write 16 bytes at a time, which faults on memory that isn't 16-byte
-- aligned, and vh.buffer's isn't before ViceHook 0.31.0. So: ask for more, find the buffer's address, and pass an
-- aligned address inside it.
-- vh has no call for the address. It is worked out from tostring(buffer) and proved with vh.mem_read before use.

local HEADER = 8   -- the buffer's size. Next come its bytes (ViceHook 0.30.0) or a pointer to them (0.31.0 and newer)
local MAGIC = 0x4B4154414D415249

local function hex(s) return s and #s <= 16 and math.tointeger(tonumber(s, 16)) or nil end

function G.aligned(size)
  local buf = vh.buffer(size + 16)
  local at = hex(tostring(buf):match(": 0?[xX]?(%x+)$"))
  if not at then return nil, "a buffer's address can't be read" end
  at = at + HEADER
  buf:set_i64(0, MAGIC)
  local magic = string.pack("<i8", MAGIC)
  local there = vh.mem_read(at, 8)
  if there and there ~= magic then
    at = string.unpack("<i8", there)
    there = vh.mem_read(at, 8)
  end
  if there ~= magic then return nil, "a buffer isn't where it was expected" end
  buf:set_i64(0, 0)
  local skip = -at % 16
  return {buf = buf, skip = skip, address = at + skip}
end

local HIT, POINT, NORMAL, ENTITY = 0, 32, 64, 96   -- the four answers of GET_SHAPE_TEST_RESULT
local out, cell
local known_build   -- see "sizes"

-- Before anything else. False and why when this ViceHook can't be used safely.
function G.init()
  local why
  out, why = G.aligned(128)
  if not out then return false, why end
  cell, why = G.aligned(16)
  if not cell then return false, why end
  if not known_build() then return false, "this version of the game isn't known" end
  return true
end

-- An entity's 16 bytes, from its text ("entity <hex>:<hex>"), written into CELL for natives that take a pointer to it.
local function to_cell(e)
  local a, b = tostring(e):match("^entity 0?[xX]?(%x+):0?[xX]?(%x+)$")
  a, b = hex(a), hex(b)
  if not a or not b then return false end
  cell.buf:set_i64(cell.skip, a)
  cell.buf:set_i64(cell.skip + 8, b)
  return cell.buf:entity(cell.skip) == e
end

-- ---- entities --------------------------------------------------------------------------------------------------

function G.me() return native("PLAYER::PLAYER_PED_ID") end
function G.exists(e) return e ~= nil and native("ENTITY::DOES_ENTITY_EXIST", e) end
function G.kind(e)
  return native("ENTITY::IS_ENTITY_A_PED", e) and "ped" or native("ENTITY::IS_ENTITY_A_VEHICLE", e) and "vehicle" or "object"
end
function G.pos(e) return native("ENTITY::GET_ENTITY_COORDS", e, false) end
function G.rot(e) return native("ENTITY::GET_ENTITY_ROTATION", e, 2) end
function G.heading(e) return native("ENTITY::GET_ENTITY_HEADING", e) end
function G.dead(e) return native("ENTITY::IS_ENTITY_DEAD", e) end
function G.driving(p) return native("PED::IS_PED_IN_ANY_VEHICLE", p, true, false, false) end
function G.inside(p, e) return native("PED::IS_PED_IN_VEHICLE", p, e, true, false, false) end
function G.move(e, p) native("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", e, p, false, false, false, 0.0) end
function G.turn(e, r) native("ENTITY::SET_ENTITY_ROTATION", e, r, 2, true) end
function G.solid(e, on) native("ENTITY::SET_ENTITY_COLLISION", e, on, on, false) end

-- Each thing a script spawned holds one of 400 places in a table of the game until it is deleted, and the game ends
-- itself when they run out. Are there N left, and SPARE more?
local PLACES = 0x7BC4FD8
function G.room(n, spare)
  local at = vh.mem_read(vh.game_base() + PLACES, 8)
  local t = at and vh.mem_read(string.unpack("<I8", at), 20)
  if not t then return true end
  local all, used = string.unpack("<I4I4", t, 13)
  return used + n + spare <= all
end

-- How many more handles the game can give scripts this frame. Every thing a search finds takes one, and so do the copies;
-- out of them the game crashes (1850 in all, over 1700 in use around a 45 m ball).
local HANDLES = 0x98F84A0
-- Reading it is slow, so with plenty left (MANY) the last answer counts for 100 ms.
local MANY, left, left_at = 700, 0, 0
function G.handles()
  if left > MANY and vh.ticks() - left_at < 100 then return left end
  local at = vh.mem_read(vh.game_base() + HANDLES, 8)
  local t = at and vh.mem_read(string.unpack("<I8", at), 20)
  if not t then return math.huge end
  local all, used = string.unpack("<I4I4", t, 13)
  left, left_at = all - used, vh.ticks()
  return left
end

function G.spawn(model, at)
  local e = vh.spawn_object(model, at)
  if e then native("ENTITY::FREEZE_ENTITY_POSITION", e, true) end
  return e
end
-- Only for what the mod spawned itself. True when the game was told: the thing is gone a moment later.
function G.delete(e)
  if not G.exists(e) then return true end
  if not to_cell(e) then return false end
  -- hidden and off the ball first: a piece of street deleted while it was attached stayed on the screen
  native("ENTITY::SET_ENTITY_VISIBLE", e, false)
  if native("ENTITY::IS_ENTITY_ATTACHED", e) then native("ENTITY::DETACH_ENTITY", e, true, true) end
  native("ENTITY::DELETE_ENTITY", cell.address)
  return true
end

-- You become a new ped of MODEL, the way the game's own lead switch does it: vh.change_model only works under ViceMenu,
-- and we run under ViceLua. Your own character waits here, hidden. Nil when the game refused.
local function park(e, on)
  G.show(e, not on)
  G.freeze(e, on)
  native("ENTITY::SET_ENTITY_INVINCIBLE", e, on)
end
function G.calm(e) if G.exists(e) then native("TASK::CLEAR_PED_TASKS", e, true, false) end end
local function player_into(e)
  native("_UNNAMED::VI_CHANGE_PLAYER_PED", native("PLAYER::GET_PLAYER_INDEX"), e, false, true, false)
  if G.me() ~= e then return false end
  G.calm(e)   -- else it goes on walking about like the people in the street
  return true
end
function G.become(model)
  local own = G.me()
  local at, heading = G.pos(own), G.heading(own)
  park(own, true)   -- out of the new one's way
  local e = vh.spawn_ped(model, at, heading)
  if e and player_into(e) then
    G.see(e, true)
    return {own = own, ped = e, at = at}
  end
  park(own, false)
  if e then G.delete(e) end
  return nil
end
-- Back from G.become. False: not now (you are dead, driving, or loading), ask again later.
function G.unbecome(as)
  local me = G.me()
  if not G.exists(me) or G.dead(me) or G.driving(me) then return false end
  if not G.exists(as.own) then return true end
  if me ~= as.ped then   -- the game gave you another ped. Yours, if it still stands where we hid it, is let go.
    if me == as.own or V.dist(G.pos(as.own), as.at) < 5 then park(as.own, false) end
    G.delete(as.ped)
    return true
  end
  G.move(as.own, G.pos(me))
  native("ENTITY::SET_ENTITY_HEADING", as.own, G.heading(me))
  park(as.own, false)
  if not player_into(as.own) then park(as.own, true) return false end
  G.delete(as.ped)
  return true
end

-- The story's own entities, and things held or worn by something else, are not for the ball. People attached to an object
-- are (they sit on a chair), unless it is BALL itself.
function G.free(e, kind, ball)
  if native("ENTITY::IS_ENTITY_A_MISSION_ENTITY", e) then return false end
  return not native("ENTITY::IS_ENTITY_ATTACHED", e)
    or kind == "ped" and native("ENTITY::IS_ENTITY_ATTACHED_TO_ANY_OBJECT", e) and not G.on(e, ball)
end
-- Most people in the street play a scene (they sit, lean, smoke). It holds them in their place: attached to the ball they
-- would count as attached and still stay where they were. So it ends at once, and they leave their chair.
function G.rouse(ped)
  native("TASK::CLEAR_PED_TASKS_IMMEDIATELY", ped, false, true)
  G.detach(ped, true)
end
-- Out of sight and out of the way, or back. A hidden thing isn't picked up.
function G.show(e, on)
  native("ENTITY::SET_ENTITY_VISIBLE", e, on)
  G.solid(e, on)
end
function G.freeze(e, on) native("ENTITY::FREEZE_ENTITY_POSITION", e, on) end
function G.visible(e) return native("ENTITY::IS_ENTITY_VISIBLE", e) end
function G.see(e, on) native("ENTITY::SET_ENTITY_VISIBLE", e, on) end
-- Another one of the same model, or nil. It waits some frames, so only pinned handles are good after it.
function G.twin(e) return G.spawn(vh.model_key(e), G.pos(e)) end

-- False when the game couldn't: the call faults for a few objects (ViceHook catches it).
function G.attach(e, parent, offset, rot)
  pcall(native, "ENTITY::ATTACH_ENTITY_TO_ENTITY", e, parent, 0, offset, rot, false, false, false, false, 2)
  return native("ENTITY::IS_ENTITY_ATTACHED", e)
end
-- Rays still hit some of what is on the ball (cars), collision off or not.
function G.on(e, parent) return native("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", e, parent) end
-- AWAKE: it falls from there. Else it stays where it is put, as a sign on its post must.
function G.detach(e, awake)
  if native("ENTITY::IS_ENTITY_ATTACHED", e) then native("ENTITY::DETACH_ENTITY", e, awake, true) end
end

-- An object's handle from a search or a ray is good for this frame only: the game forgets it, and the object can't be
-- put back. So the object is pinned, and G.held gives a good handle in any later frame (not yet in this one). People
-- and cars need no pin.
function G.pin(e, kind)
  local pin = kind == "object" and native("ENTITY::_PIN_MAP_ENTITY", e) or 0
  return pin > 0 and pin or nil
end
function G.held(e, pin)
  local now = pin and native("ENTITY::_GET_PINNED_MAP_ENTITY", pin)
  return now and G.exists(now) and now or e
end
function G.let_go(pin) if pin then native("ENTITY::_UNPIN_MAP_ENTITY", pin) end end
-- The same thing, when one handle is from a new search.
function G.same(a, b)
  return a == b or G.exists(a) and G.exists(b) and vh.model_key(a) == vh.model_key(b) and V.dist(G.pos(a), G.pos(b)) < 0.01
end

-- Lets a thing go at V m/s, awake, so it falls and doesn't hang in the air.
function G.throw(e, v)
  native("PHYSICS::ACTIVATE_PHYSICS", e)
  native("ENTITY::SET_ENTITY_VELOCITY", e, v)
end

-- What is within RADIUS of AT: {entity =, kind = "ped" | "vehicle" | "object"} each.
local KINDS = {{"ped", 1, "MISC::_GET_PED_FROM_INDEXED_ITEM"}, {"vehicle", 2, "MISC::_GET_VEHICLE_FROM_INDEXED_ITEM"},
  {"object", 3, "MISC::_GET_OBJECT_FROM_INDEXED_ITEM"}}
-- The same in pieces, for many things: G.sweep starts on kind K (1 to G.SWEEPS), G.next gives one after the other
-- (entity, kind; false for one that is gone; nil at the end), also over several frames.
G.SWEEPS = #KINDS
function G.sweep(at, radius, k)
  local set = native("ITEMSET::CREATE_ITEMSET", true)
  native("ENTITY::_GET_ENTITIES_NEAR_POINT", at, radius, set, KINDS[k][2])
  return {set = set, kind = KINDS[k], i = 0, n = native("ITEMSET::GET_ITEMSET_SIZE", set)}
end
function G.next(s)
  if s.i >= s.n then return nil end
  s.i = s.i + 1
  return native(s.kind[3], native("ITEMSET::GET_INDEXED_ITEM_IN_ITEMSET", s.i - 1, s.set)) or false, s.kind[1]
end
function G.swept(s) native("ITEMSET::DESTROY_ITEMSET", s.set) end

-- The objects within RADIUS of AT.
function G.objects(at, radius)
  local s, found = G.sweep(at, radius, 3), {}
  local e = G.next(s)
  while e ~= nil do
    if e then found[#found + 1] = e end
    e = G.next(s)
  end
  G.swept(s)
  return found
end

function G.near(at, radius)
  local found = {}
  for _, k in ipairs(KINDS) do
    local set = native("ITEMSET::CREATE_ITEMSET", true)
    native("ENTITY::_GET_ENTITIES_NEAR_POINT", at, radius, set, k[2])
    for i = 0, math.min(native("ITEMSET::GET_ITEMSET_SIZE", set), 256) - 1 do
      local e = native(k[3], native("ITEMSET::GET_INDEXED_ITEM_IN_ITEMSET", i, set))
      if e then found[#found + 1] = {entity = e, kind = k[1]} end
    end
    native("ITEMSET::DESTROY_ITEMSET", set)
  end
  return found
end

-- ---- the fixed map ---------------------------------------------------------------------------------------------
-- Buildings and walls are no entities to the natives. GTAmariMap.asi (plugin/map.cpp) finds and hides them; without it
-- no list ever comes and the ball leaves them alone.

-- F gets each list of pieces, some frames after G.map_ask.
function G.map_listen(f) vh.on("gtamap_list", function(_, v) if type(v) == "table" and v.list then f(v.list) end end) end
function G.map_ask(at, radius, least, most)
  vh.emit("gtamap_near", {x = at.x, y = at.y, z = at.z, r = radius, least = least, most = most})
end
function G.map_hide(e) vh.emit("gtamap_take", {e = e}) end
-- F gets all the pieces of a row, after G.map_row.
function G.map_whole(f) vh.on("gtamap_whole", function(_, v) if type(v) == "table" and v.list then f(v.list) end end) end
function G.map_row(e) vh.emit("gtamap_row", {e = e}) end
function G.map_back() vh.emit("gtamap_back", {}) end
-- Copies come from the plugin: vh.spawn_object holds up all of Lua until the game has made one, 2 to 6 frames in which the
-- ball and the camera stood still. WAITING: by number, true, then what came.
local MADE_MS = 3000
local waiting, asked = {}, 0
vh.on("gtamap_made", function(_, v)
  local id = type(v) == "table" and math.tointeger(v.id)
  if id and waiting[id] then waiting[id] = v end
end)
-- A piece's stand-in, in its place, or nil. It waits some frames: only from vh.after.
function G.map_copy(p)
  asked = asked + 1
  local id, till = asked, vh.ticks() + MADE_MS
  waiting[id] = true
  vh.emit("gtamap_make", {id = id, key = p.key, x = p.pos.x, y = p.pos.y, z = p.pos.z})
  while waiting[id] == true and vh.ticks() < till do vh.wait(0) end
  local v = waiting[id]
  waiting[id] = nil
  if v == true then
    vh.emit("gtamap_drop", {id = id})
    return nil
  end
  local a, b = hex(v.a), hex(v.b)
  if not a or not b or a == 0 and b == 0 then return nil end
  cell.buf:set_i64(cell.skip, a)
  cell.buf:set_i64(cell.skip + 8, b)
  local e = cell.buf:entity(cell.skip)
  if not G.exists(e) then return nil end
  G.turn(e, p.rot)
  return e
end

-- ---- rays ------------------------------------------------------------------------------------------------------

G.WORLD, G.VEHICLES, G.OBJECTS = 1, 2, 16   -- what a ray hits (add them up)

-- The first thing between FROM and TO: {point =, normal =, entity = or nil}, or nil.
function G.ray(from, to, flags, ignore)
  local id = native("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", from, to, flags, ignore, 7)
  if id <= 0 then return nil end
  local b, o, a = out.buf, out.skip, out.address
  b:set_i64(o + HIT, 0)
  b:set_i64(o + ENTITY, 0)
  b:set_i64(o + ENTITY + 8, 0)
  local state = native("SHAPETEST::GET_SHAPE_TEST_RESULT", id, a + HIT, a + POINT, a + NORMAL, a + ENTITY, false)
  if state ~= 2 or b:u8(o + HIT) == 0 then return nil end
  return {point = b:vector(o + POINT), normal = b:vector(o + NORMAL), entity = b:entity(o + ENTITY)}
end

-- The height of the water's surface at AT, nil where there is none.
function G.water(at)
  if not native("WATER::GET_WATER_HEIGHT", at, out.address + POINT) then return nil end
  return out.buf:vector(out.skip + POINT).x   -- one number, the first
end
-- You, S times your own size: the plugin does it, and tells F(size) when it has.
function G.resize(s) vh.emit("gtamap_size", {size = s}) end
-- The ball E is drawn S times its own size, by the plugin; nil: no ball any more. What is attached to it moves out by S as
-- well, but keeps its own size. F gets the size once it is so.
function G.inflate(e, s)
  local a, b = tostring(e):match("(%x+):0?[xX]?(%x+)$")
  vh.emit("gtamap_ball", {a = a or "0", b = b or "0", size = s or 1})
end
function G.on_inflated(f) vh.on("gtamap_balled", function(_, v) f(v.size) end) end
function G.on_sized(f) vh.on("gtamap_sized", function(_, v) f(v.size) end) end
-- PED drawn UP m higher: the pelvis takes the legs along and the spine all above it.
function G.lift(ped, up)
  if not G.exists(ped) then return end
  for _, bone in ipairs({"SKEL_PELVIS", "SKEL_SPINE_ROOT"}) do
    if up == 0 then vh.bone_transform_clear(ped, bone) else vh.bone_transform(ped, bone, 0, 0, up, 1, 1, 1) end
  end
end

-- PED's arms out in front and its back leaning forward, on top of how it walks, or back to normal. Degrees; found in the
-- game by turning each bone until the hands pointed at the ball.
local PUSH = {SKEL_SPINE1 = {-5, 0, 15}, SKEL_L_UPPERARM = {-30, 0, 115}, SKEL_R_UPPERARM = {40, 10, 120},
  SKEL_L_FOREARM = {50, -10, -15}, SKEL_R_FOREARM = {40, 0, -40}}
function G.pose(ped, on)
  if not G.exists(ped) then return end
  for bone, a in pairs(PUSH) do
    if on then vh.bone_rotation(ped, bone, a[1], a[2], a[3]) else vh.bone_rotation_clear(ped, bone) end
  end
  if not on then G.steps(ped, 0, 0) end
end
-- PED's legs walking and its arms working at the ball: it is put behind the ball every frame, so the game shows it
-- standing. PHASE: where in the step, a turn is one of each leg. MUCH: 0 (stands) to 1.
local LEGS = {"SKEL_L_THIGH", "SKEL_L_CALF", "SKEL_R_THIGH", "SKEL_R_CALF"}
-- Turning a bone is slow (half a ms each, ViceHook 0.30): only one leg or the arms and the back a frame, in turns.
local TURNS, turn = {"L", "R", "UP"}, 0
function G.steps(ped, phase, much)
  if much <= 0 then
    for _, bone in ipairs(LEGS) do vh.bone_rotation_clear(ped, bone) end
    return
  end
  turn = turn % #TURNS + 1
  local side = TURNS[turn]
  if side ~= "UP" then
    local a = phase + (side == "R" and math.pi or 0)
    vh.bone_rotation(ped, "SKEL_" .. side .. "_THIGH", 0, 0, (42 * math.sin(a) + 4) * much)
    vh.bone_rotation(ped, "SKEL_" .. side .. "_CALF", 0, 0, -(12 + 58 * math.max(0, math.cos(a))) * much)   -- the knee bends while the leg comes forward
    return
  end
  for bone, by in pairs({SKEL_L_UPPERARM = -12 * math.sin(phase) * much, SKEL_R_UPPERARM = 12 * math.sin(phase) * much}) do
    vh.bone_rotation(ped, bone, PUSH[bone][1], PUSH[bone][2], PUSH[bone][3] + by)
  end
  local spine = PUSH.SKEL_SPINE1
  vh.bone_rotation(ped, "SKEL_SPINE1", spine[1], spine[2] + 4 * math.sin(phase) * much, spine[3] + 8 * much)
end
-- {reach =, hands =, head =} in m, see roll.gap; nil when that makes no sense. FEET: how far PED's position is over its feet.
function G.body(ped, feet)
  local p, ahead = G.pos(ped), V.forward(G.heading(ped))
  local function bone(name)
    local at = native("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", ped, native("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", ped, vh.joaat(name)))
    local d = V.sub(at, p)
    return d.x * ahead.x + d.y * ahead.y, d.z + feet
  end
  local lf, lz = bone("SKEL_L_HAND")
  local rf, rz = bone("SKEL_R_HAND")
  local _, head = bone("SKEL_HEAD")
  local b = {reach = (lf + rf) / 2, hands = (lz + rz) / 2, head = head * 1.2}
  if b.reach < 0.1 or b.reach > 0.9 or b.hands < 0.2 or b.hands > 2 or b.head < b.hands or b.head > 3 then return nil end
  return b
end

-- The way the left stick (or the keys) points in the world, how far it is pushed (0 to 1), and whether you sprint; nil
-- when it is let go.
function G.stick()
  local pad = vh.pad()
  local x, y, run = 0, 0, false
  if pad then x, y, run = pad.lx, pad.ly, pad.a end
  if x * x + y * y < 0.04 then
    x, y = native("PAD::GET_CONTROL_NORMAL", 0, vh.joaat("INPUT_MOVE_LR")), -native("PAD::GET_CONTROL_NORMAL", 0, vh.joaat("INPUT_MOVE_UD"))
  end
  local l = math.sqrt(x * x + y * y)
  if l < 0.2 then return nil end
  run = run or native("PAD::GET_CONTROL_NORMAL", 0, vh.joaat("INPUT_SPRINT")) > 0.5
  return V.wrap(G.view_rot().z + math.atan(-x, y)), math.min(1, (l - 0.2) / 0.7), run
end
function G.face(ped, heading) native("ENTITY::SET_ENTITY_HEADING", ped, heading) end
-- PED doesn't trip and fall over things.
function G.steady(ped, on) if G.exists(ped) then native("PED::SET_PED_CAN_RAGDOLL", ped, not on) end end
-- s since the last frame, as the game counts it: vh.ticks goes in steps of 15 ms. Nil when it doesn't say.
function G.frame_time()
  local s = native("MISC::GET_FRAME_TIME")
  return s and s > 0 and s < 0.25 and s or nil
end

-- PED walks and runs RATE times as fast. Counts for one frame.
function G.hurry(ped, rate) native("PED::SET_PED_MOVE_RATE_OVERRIDE", ped, rate) end

function G.swimming(ped) return native("PED::IS_PED_SWIMMING", ped) or native("PED::IS_PED_SWIMMING_UNDER_WATER", ped) end

-- ---- camera ----------------------------------------------------------------------------------------------------
-- The same calls as the web shooters mod, whose camera works in the game. Rotations are radians, the view is degrees.

local SCRIPTED = 0x019286A9   -- "DEFAULT_SCRIPTED_CAMERA"

function G.view_rot() return native("CAM::GET_GAMEPLAY_CAM_ROT", 2) end   -- goes on turning while ours is shown

-- A camera that isn't shown yet, or nil. Whoever makes it must give it to G.drop_camera.
function G.camera()
  local id = native("CAM::CREATE_CAMERA", SCRIPTED, false)
  return id > 0 and id or nil
end
function G.aim_camera(id, pos, rot)
  native("CAM::SET_CAM_COORD", id, pos, false)
  native("CAM::SET_CAM_ROT", id, rot, 2, false)
end
function G.show_camera(id)
  native("CAM::SET_CAM_FOV", id, native("CAM::GET_GAMEPLAY_CAM_FOV"))
  native("CAM::SET_CAM_ACTIVE", id, true)
  native("CAM::RENDER_SCRIPT_CAMS", true, false, 0, true, false, 0)
end
-- Back to the game's own camera.
function G.drop_camera(id)
  native("CAM::RENDER_SCRIPT_CAMS", false, false, 0, true, false, 0)
  native("CAM::DESTROY_CAM", id, false)
end

-- ---- sizes -----------------------------------------------------------------------------------------------------
-- MISC::GET_MODEL_DIMENSIONS wants the whole 64-bit model key and vh.native hands it 32 bits, so it answers 0. What the
-- native does is only a lookup, done here with vh.mem_read: a hash table from key to slot, a pool of model records, and
-- the box in the record. The addresses are for the game build 1.0.2.1; CODE proves it is that one.

local PERSON = {min = V.new(-0.3, -0.25, -1.0), max = V.new(0.3, 0.25, 0.85)}   -- a ped's model box has room for its arms
local CODE = {   -- the game's own three functions for it: offset in the image, first bytes
  [0x20A1740] = "56574883ec284c89c64889d731d24531c0e8bae001fe4885c07412c5f8284030c5f82907c5f8284040c5f82906",
  [0xBF810] = "565755534885c9744b448b15b46461074d85d2743f4989d14889c831d249f7f24c8d1599646107486bd258428b44120c4885c0741f4a8d54120848c1e0034c8b",
  [0x4E929D0] = "81e1ffff3f0081f9ffff3f00743b488b05db32840289ca4189c9c1ea034183e107440fb60410488b059b3284024885c00f94c2450fa3c8731784d275170faf0d8c328402488b0408",
}
local TABLE = 0x76D5CD0    -- +4: how many buckets; then the buckets
local BUCKET = 0x58        -- +0xC: how many keys, +0x10: the keys (8 bytes each), +0x20: their slots (4 bytes each)
local POOL, STRIDE = 0x76D5C98, 0x76D5CA0
local BOX = 0x30           -- in a record: the least corner, 16 bytes, then the greatest
local MOST_KEYS = 512      -- in one bucket; vh.mem_read gives 4096 bytes at most
local sizes = {}

local function read(at, fmt)
  local bytes = at and vh.mem_read(at, string.packsize(fmt))
  if bytes then return string.unpack(fmt, bytes) end
end

function known_build()
  for at, code in pairs(CODE) do
    local bytes = vh.mem_read(vh.game_base() + at, #code // 2)
    if not bytes or bytes:gsub(".", function(c) return string.format("%02x", c:byte()) end) ~= code then return false end
  end
  return true
end

local function model_box(key)
  local base = vh.game_base()
  local buckets = read(base + TABLE + 4, "<I4")
  if not buckets or buckets == 0 then return nil end
  local at = base + TABLE + BUCKET * (((key >> 1) % buckets * 2 + (key & 1)) % buckets)   -- KEY is unsigned
  local n = read(at + 0xC, "<I4")
  if not n or n == 0 or n > MOST_KEYS then return nil end
  local keys = vh.mem_read(read(at + 0x10, "<i8"), n * 8)
  for i = 0, keys and n - 1 or -1 do
    if string.unpack("<i8", keys, i * 8 + 1) == key then
      local slot = read(read(at + 0x20, "<i8") + i * 4, "<I4")
      local pool, stride = read(base + POOL, "<i8"), read(base + STRIDE, "<I4")
      local record = slot and pool and stride and read(pool + (slot & 0x3FFFFF) * stride, "<i8")
      if not record or record == 0 then return nil end
      local x0, y0, z0, _, x1, y1, z1 = read(record + BOX, "<fffffff")
      return x0 and {min = V.new(x0, y0, z0), max = V.new(x1, y1, z1)}
    end
  end
end

-- {min =, max =} in the entity's own frame, or nil when the game has none for it, and the model's key.
local human = {}   -- by model
function G.dims(e, kind)
  local model = vh.model_key(e)
  if kind == "ped" then   -- fish and other animals have the size of their model
    if human[model] == nil then human[model] = native("PED::IS_PED_HUMAN", e) end
    if human[model] then return PERSON, model end
  end
  if sizes[model] == nil then
    local d = model_box(model)
    sizes[model] = d and S.sane(d) and d or false
  end
  return sizes[model] or nil, model
end

return G
