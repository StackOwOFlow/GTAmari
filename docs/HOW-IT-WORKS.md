# How it works

## Parts

| Where | What |
|---|---|
| `mod/main.lua` | the mode: start, stop, each frame, picking up, camera, your size |
| `mod/game.lua` | every call into the game |
| `mod/core/` | the rules as pure maths: rolling, sizes, sticking, crashes, goals, camera, map pieces |
| `mod/sound.lua` | sounds and music |
| `plugin/map.cpp` | `GTAmariMap.asi`: finds, hides and gives back map pieces, and changes sizes |
| `tools/fake-game.lua`, `tools/world.lua` | a stand-in game, so the tests run anywhere |

## The ball isn't physics

Dozens of attached objects make a physics ball explode or clip. The mod owns the ball's place and rotation instead: each
frame it moves the ball, turns it by distance over radius, puts it on the ground with a ray down, and stops it at walls
with rays ahead. What sticks has its collision turned off and is attached to the ball where it touched.

## Picking up

A search finds what is near, `core/size.lua` says whether it is small enough, `core/stick.lua` whether the ball touches
it. The search is spread over many frames.

Buildings and trees are part of the map and can't be attached. The plugin lists the pieces nearby and hides the real one,
and a copy goes on the ball. The two sides talk through ViceHook events named `gtamap_*`, listed at the top of
`plugin/map.cpp`.

## Putting it back

Every item remembers where it was. The key, dying, a vehicle, a mission, a reload or an error all end in the same
`stop()`, which gives each item back on its own, so one that fails doesn't leave the others stuck. The mod only deletes
what it spawned.

## Traps

- **Addresses are for build 1.0.2.1 only.** The mod checks the build and doesn't start on another.
- **`vh.native` cuts 64-bit model keys to 32 bits**, so `GET_MODEL_DIMENSIONS` answers 0. `game.lua` reads the sizes from
  the game's own table instead.
- **Object handles die after the frame.** Pin what you keep (`G.held`).
- **Buffers have to be aligned to 16 bytes.** Some natives write that much at a time. `G.aligned` takes care of it.
- **The game has 400 places for things scripts spawn**, and closes when they run out. `game.room()` keeps 60 free.
- **Reloading the plugin during a round** may leave buildings hidden. Reloading the mod ends the round first.

## Tuning

The numbers that decide how a round feels are named at the top of the files in `mod/core/`. `lua tools/street.lua` rolls
up a made-up street with them and prints how long each size takes. Its street is a guess: compare rows with each other,
and don't trust a time by itself.
