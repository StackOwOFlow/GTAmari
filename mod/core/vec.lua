-- Vectors {x=, y=, z=} and 3x3 rotation matrices (rows m[1..3][1..3]). Pure maths, no vh calls.
-- Angles are radians. Euler order is the game's rotation order 2: R = Rz * Rx * Ry, so a forward (+y) vector is
-- (-sin z cos x, cos z cos x, sin x).
local V = {}
local sin, cos, atan, sqrt, pi = math.sin, math.cos, math.atan, math.sqrt, math.pi

function V.new(x, y, z) return {x = x, y = y, z = z} end
function V.add(a, b, k) k = k or 1 return {x = a.x + b.x * k, y = a.y + b.y * k, z = a.z + b.z * k} end
function V.sub(a, b) return {x = a.x - b.x, y = a.y - b.y, z = a.z - b.z} end
function V.scale(a, k) return {x = a.x * k, y = a.y * k, z = a.z * k} end
function V.dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
function V.len(a) return sqrt(V.dot(a, a)) end
function V.dist(a, b) return V.len(V.sub(a, b)) end
-- A game heading (0 is +y, turning left is positive) as a flat direction.
function V.forward(heading) return {x = -sin(heading), y = cos(heading), z = 0} end
-- An angle brought into -pi..pi.
function V.wrap(a) return (a + pi) % (2 * pi) - pi end

function V.identity() return {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}} end
function V.mul(a, b)
  local m = {}
  for i = 1, 3 do
    local r = a[i]
    m[i] = {r[1] * b[1][1] + r[2] * b[2][1] + r[3] * b[3][1], r[1] * b[1][2] + r[2] * b[2][2] + r[3] * b[3][2],
      r[1] * b[1][3] + r[2] * b[2][3] + r[3] * b[3][3]}
  end
  return m
end
function V.transpose(m)
  return {{m[1][1], m[2][1], m[3][1]}, {m[1][2], m[2][2], m[3][2]}, {m[1][3], m[2][3], m[3][3]}}
end
function V.apply(m, v)
  return {x = m[1][1] * v.x + m[1][2] * v.y + m[1][3] * v.z, y = m[2][1] * v.x + m[2][2] * v.y + m[2][3] * v.z,
    z = m[3][1] * v.x + m[3][2] * v.y + m[3][3] * v.z}
end
-- The turn by ANGLE about the unit vector U (right-handed).
function V.axis_angle(u, angle)
  local c, s = cos(angle), sin(angle)
  local t = 1 - c
  return {{t * u.x * u.x + c, t * u.x * u.y - s * u.z, t * u.x * u.z + s * u.y},
    {t * u.x * u.y + s * u.z, t * u.y * u.y + c, t * u.y * u.z - s * u.x},
    {t * u.x * u.z - s * u.y, t * u.y * u.z + s * u.x, t * u.z * u.z + c}}
end
function V.from_euler(r)
  local cx, sx, cy, sy, cz, sz = cos(r.x), sin(r.x), cos(r.y), sin(r.y), cos(r.z), sin(r.z)
  return {{cz * cy - sz * sx * sy, -sz * cx, cz * sy + sz * sx * cy},
    {sz * cy + cz * sx * sy, cz * cx, sz * sy - cz * sx * cy}, {-cx * sy, sx, cx * cy}}
end
function V.to_euler(m)
  local s = math.max(-1, math.min(1, m[3][2]))
  if math.abs(s) > 0.99999 then return {x = s > 0 and pi / 2 or -pi / 2, y = 0, z = atan(m[2][1], m[1][1])} end
  return {x = math.asin(s), y = atan(-m[3][1], m[3][3]), z = atan(-m[1][2], m[2][2])}
end
-- Many small turns add rounding errors: makes the rows unit length and square to each other again.
function V.orthonormal(m)
  local a, b = V.new(m[1][1], m[1][2], m[1][3]), V.new(m[2][1], m[2][2], m[2][3])
  a = V.scale(a, 1 / V.len(a))
  b = V.add(b, a, -V.dot(a, b))
  b = V.scale(b, 1 / V.len(b))
  return {{a.x, a.y, a.z}, {b.x, b.y, b.z}, {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}}
end

return V
