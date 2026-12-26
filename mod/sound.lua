-- The mod's sounds (*.wav beside this file, made by tools/make-sounds.lua). A sound that can't play never disturbs the game.
local S = {}

local POPS = 6           -- pop1 to pop6 and thud1 to thud6, each a note higher
local QUICK_MS = 700     -- picked up again within this: the next note up
local MOST_POPS = 8      -- no pop while this many sounds play. More than 16 is an error in ViceHook
local VOLUME = {pop = 0.35, thud = 0.5, crash = 0.6, goal = 0.6, over = 0.6}

S.loudness = 1           -- 0 to 1, from the settings file
S.tune = 0.5             -- the music's part of that
S.music_file = ""        -- the player's own, from the settings file
S.set = ""               -- the player's own sounds: SET-pop1.wav and so on

local playing, note, last, broken = {}, 0, -QUICK_MS, false

local function play(file, volume)
  if broken or S.loudness <= 0 then return end
  if S.set ~= "" then
    local ok, id = pcall(vh.audio.play, S.set .. "-" .. file .. ".wav", {volume = volume * S.loudness})
    if ok and id then playing[#playing + 1] = id return end   -- not there: ours
  end
  local ok, id, why = pcall(vh.audio.play, file .. ".wav", {volume = volume * S.loudness})
  if ok and id then playing[#playing + 1] = id return end
  broken = true   -- once is enough: the same would fail for every pickup
  vh.log("no sounds from now on: " .. tostring(ok and why or id))
end

-- WHAT: "pop" (picked something up), "thud" (something large for the ball), "crash", "goal" or "over".
function S.play(what)
  if what ~= "pop" and what ~= "thud" then return play(what, VOLUME[what]) end
  local now = vh.ticks()
  for i = #playing, 1, -1 do
    if not vh.audio.playing(playing[i]) then table.remove(playing, i) end
  end
  note = now - last <= QUICK_MS and math.min(note + 1, POPS) or 1
  last = now
  if #playing < MOST_POPS then play(what .. note, VOLUME[what]) end
end

-- The music of a round, again and again: the player's own file, or ours (tools/make-music.py).
local tune
function S.music(on)
  if tune then pcall(vh.audio.stop, tune) tune = nil end
  if not on or S.tune * S.loudness <= 0 then return end
  for _, file in ipairs(S.music_file ~= "" and {S.music_file, "music.wav"} or {"music.wav"}) do
    local ok, id, why = pcall(vh.audio.play, file, {volume = S.tune * S.loudness, loop = true})
    if ok and id then tune = id return end
    vh.log("no music from " .. file .. ": " .. tostring(ok and why or id))
  end
end

return S
