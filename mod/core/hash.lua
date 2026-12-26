-- The game's key of a model name: the low half of MurmurHash3 x64_128 (public domain, Austin Appleby), seed 0, of the
-- name in small letters. Custom characters aren't in the game's list of names, so their key has to be worked out.
local C1, C2 = 0x87C37B91114253D5, 0x4CF5AD432745937F

local function turn(x, r) return x << r | x >> (64 - r) end
local function mix(k)
  k = (k ~ k >> 33) * 0xFF51AFD7ED558CCD
  k = (k ~ k >> 33) * 0xC4CEB9FE1A85EC53
  return k ~ k >> 33
end

return function(name)
  name = name:lower()
  local h1, h2, whole = 0, 0, #name // 16 * 16
  for at = 1, whole, 16 do
    local k1, k2 = string.unpack("<i8i8", name, at)
    h1 = (turn(h1 ~ turn(k1 * C1, 31) * C2, 27) + h2) * 5 + 0x52DCE729
    h2 = (turn(h2 ~ turn(k2 * C2, 33) * C1, 31) + h1) * 5 + 0x38495AB5
  end
  local rest = name:sub(whole + 1)
  local k1, k2 = string.unpack("<i8i8", rest .. ("\0"):rep(16 - #rest))
  h2 = h2 ~ turn(k2 * C2, 33) * C1 ~ #name
  h1 = h1 ~ turn(k1 * C1, 31) * C2 ~ #name
  h1 = h1 + h2
  h2 = h2 + h1
  return mix(h1) + mix(h2)
end
