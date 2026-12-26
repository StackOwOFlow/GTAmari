-- Makes the mod's sounds (mod/*.wav; ViceHook takes no folders in their names), all worked out here, so nothing in them is anyone else's:
--   lua tools/make-sounds.lua      (from the repo root; the same files every time)
local RATE = 22050

-- PARTS: {at = s, long = s, from = Hz, to = Hz (from), loud = 0..1, noise = true}. Each starts at once and dies away.
local function wav(name, parts)
  local last = 0
  for _, p in ipairs(parts) do last = math.max(last, p.at + p.long) end
  local n = math.ceil(last * RATE)
  local out, seed = {}, 1
  for i = 1, n do out[i] = 0 end
  for _, p in ipairs(parts) do
    local phase, low = 0, 0
    for i = 0, math.floor(p.long * RATE) - 1 do
      local t = i / (p.long * RATE)   -- 0..1
      local s
      if p.noise then
        seed = (seed * 1103515245 + 12345) % 2147483648
        low = low + 0.2 * (seed / 1073741824 - 1 - low)   -- muffled
        s = low * 2
      else
        phase = phase + (p.from + ((p.to or p.from) - p.from) * t) / RATE
        s = math.sin(2 * math.pi * phase) + 0.25 * math.sin(4 * math.pi * phase)
      end
      local fade = math.min(1, i / (0.004 * RATE)) * (1 - t) ^ 2   -- 4 ms in, so it doesn't click
      local at = math.floor(p.at * RATE) + i + 1
      if out[at] then out[at] = out[at] + s * fade * p.loud end
    end
  end
  local bytes = {}
  for i = 1, n do bytes[i] = string.pack("<i2", math.floor(math.max(-1, math.min(1, out[i])) * 32767)) end
  local data = table.concat(bytes)
  local f = assert(io.open("mod/" .. name .. ".wav", "wb"))
  f:write("RIFF", string.pack("<I4", 36 + #data), "WAVEfmt ", string.pack("<I4I2I2I4I4I2I2", 16, 1, 1, RATE, RATE * 2, 2, 16),
    "data", string.pack("<I4", #data), data)
  f:close()
end

local C4 = 261.63
local function note(steps) return C4 * 2 ^ (steps / 12) end

-- A struck wooden bar: its note, two quick overtones that aren't in tune with it, and the knock of the mallet.
local function bar(at, steps, long, loud)
  local f = note(steps)
  return {at = at, long = long, from = f, loud = loud}, {at = at, long = long * 0.35, from = f * 3.93, loud = loud * 0.35},
    {at = at, long = long * 0.15, from = f * 9.2, loud = loud * 0.12}, {at = at, long = 0.02, noise = true, loud = loud * 0.5}
end
local function song(...)   -- {at, steps, long, loud}, ...
  local parts = {}
  for _, b in ipairs({...}) do
    for _, p in ipairs({bar(table.unpack(b))}) do parts[#parts + 1] = p end
  end
  return parts
end

for i, steps in ipairs({0, 3, 5, 7, 10, 12}) do   -- a scale without wrong notes
  wav("pop" .. i, song({0, steps + 7, 0.28, 0.5}))
  local big = song({0, steps - 12, 0.4, 0.3})    -- something large: low, with a thud under it
  big[#big + 1] = {at = 0, long = 0.3, from = 110, to = 42, loud = 0.42}
  big[#big + 1] = {at = 0.02, long = 0.22, noise = true, loud = 0.3}
  wav("thud" .. i, big)
end
wav("crash", {{at = 0, long = 0.5, noise = true, loud = 0.5}, {at = 0, long = 0.35, from = 140, to = 45, loud = 0.5},
  {at = 0.05, long = 0.3, from = 330, to = 190, loud = 0.2}, {at = 0.2, long = 0.35, from = 260, to = 130, loud = 0.2}})
wav("goal", song({0, 5, 0.3, 0.35}, {0.1, 12, 0.3, 0.35}, {0.2, 10, 0.3, 0.35}, {0.3, 15, 0.3, 0.35},
  {0.48, 17, 1.1, 0.28}, {0.48, 5, 1.1, 0.22}, {0.5, 12, 1.1, 0.2}))
wav("over", song({0, 7, 0.4, 0.35}, {0.28, 3, 0.4, 0.35}, {0.56, 1, 0.4, 0.35}, {0.9, -5, 1.2, 0.4}, {0.9, -12, 1.2, 0.3}))
