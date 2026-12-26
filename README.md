# GTAmari

Katamari Damacy-like gameplay mod for GTA VI's story mode, with its own character, music and sounds. Turn it on and a ball appears in front of you. Push it around, and whatever
is small enough sticks to it. The ball grows, so bigger things stick next: signs and hydrants, then people and cars, then
trees and whole buildings. Turn it off and everything goes back to where it was found.

**Early version (0.1.0).** It has been played in the real game, but expect rough edges. Save your game before you try it.

| | |
|---|---|
| ![Taking a lifeguard tower off the beach](docs/media/beach.webp) | ![Picking up the first buildings](docs/media/street.webp) |
| **7 m:** a lifeguard tower comes along | **15 m:** the first buildings stick |
| ![A 28 m ball rolling up city blocks](docs/media/city.webp) | ![Past the last goal with whole hotels on the ball](docs/media/huge.webp) |
| **28 m:** whole city blocks | **40 m:** past the last goal |

## What it does

- **Everything sticks, by size:** props, people, vehicles and, with the plugin, buildings, walls, fences and trees.
- **You see it grow:** the ball gets bigger, so does your character, and the camera moves back.
- **What you take stays gone:** also when you look back from far away or return later in the round.
- **Goals and a clock:** six sizes to reach, from 2 m to 40 m. The clock can be turned off.
- **Water:** the ball floats, dives with you, and picks up fish.
- **Crashes:** three hard hits in a row knock things off.
- **Bring your own:** character, ball, music and sounds are settings. No code to change.
- **It tidies up:** when a round ends, however it ends, the city is put back.

[docs/FEATURES.md](docs/FEATURES.md) has all of it in detail.

## You need

- Your own copy of GTA VI. If the mod doesn't support your game's build, it says so and doesn't start.
- [ViceHook](https://github.com/0x000NULL/vicehook) 0.30.0 or newer, with `ViceLua.asi` or `ViceMenu.asi` in the mods folder.
- For buildings, trees and growing: the plugin `GTAmariMap.asi`, which you build from `plugin/` (see below).

## Install

1. Copy everything in `mod/` to `scripts\gtamari` in your mods folder, so that you get
   `mods\scripts\gtamari\main.lua`.
2. Build the plugin with `sh plugin/build.sh` (needs [zig](https://ziglang.org)) and put `plugin/GTAmariMap.asi` in the
   mods folder, beside `ViceLua.asi`. Without it the mod works, but the map stays put and nothing changes size.

To remove it, delete `scripts\gtamari` and `GTAmariMap.asi`. The mod changes no game files.

## Play

| | |
|---|---|
| Turn it on and off | Page Down, or L1 + D-pad Down (LB + D-pad Down) |
| Roll | Walk as always; the ball stays in front of you. Sprint to go faster |
| Look around | Right stick or mouse |

- A thing sticks when its bulk (the side of a cube as big as it is) is at most the ball's width (75%). Anything bigger
  is a wall. A person sticks from a ball of about 1 m, a car from about 3 m.
- Goals: 2 m in 4:00, then 4 m, 7 m, 12 m, 20 m and 40 m, each with more time on the clock. Time you have left is kept.
- A round also ends when you die, get into a vehicle or start a mission.

## Settings

The mod makes `gtamari.ini` in its own folder the first time it runs. Delete it to get the defaults back.

| Setting | Default | |
|---|---|---|
| `key` | `PAGEDOWN` | The key that turns the mode on and off. Counts from the next game start |
| `volume` | `100` | The mod's sounds, 0 (none) to 100 |
| `music` | `50` | The music during a round, 0 (none) to 100 |
| `music_file` | `` | Your own music: a file in the mod's folder. Empty: the mod's own tune |
| `sounds` | `` | Your own sounds: `mine` plays `mine-pop1.wav` and so on. Empty: the mod's own |
| `ball` | `prop_am_swissball_01a` | The ball you push: a model name of the game |
| `character` | `` | Who you are during a round: a custom character or any ped model. Empty: your own character |
| `camera` | `on` | A camera that moves back as the ball grows. `off`: the game's own |
| `timer` | `on` | The clock. `off`: roll as long as you like, the goals stay |
| `streets` | `off` | `on`: a ball over 10 m picks up streets, ground and bridge decks too. `off`: it rolls over them |

All but `key` count from the next time you turn the mode on. [docs/CUSTOMIZING.md](docs/CUSTOMIZING.md) shows how to use
your own music, sounds and characters.

## Known problems

- The game can still crash with a very big ball, though rarely now. In testing most rounds to between 60 and 100 m ended
  well, and one crashed at 88 m. The cause isn't known yet.
- Now and then a copy of a small object reappears where the ball picked it up, and a taken building can show for a moment.
- Your character's hair doesn't grow with the rest of them.
- A taken building's invisible walls stay in the game: walk into one and you are put on the other side.
- Rows of more than 30 of the same piece never stick.
- At 100 m the ball is full: it keeps rolling but takes nothing more.
- Nothing stops the game's autosave while you play as another character. Use a save you can spare.
- The sounds don't follow the game's volume settings.

If something goes wrong, `ViceHook.log` in the mods folder says what.

## For developers

- `mod/` is what gets installed: `main.lua` is the mode, `game.lua` has every call into the game, `core/` is pure maths.
- `lua tools/test.lua` runs the tests without the game (Lua 5.4 or newer).
- `powershell -ExecutionPolicy Bypass -File tools\package.ps1` runs the tests and zips `mod/`. The plugin isn't in the zip.
- `tools/make-sounds.lua`, `tools/make-music.py` and `tools/make-character.py` make the sounds, the tune and Rivet again.

[docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) explains the design and the traps.

## Licence and credits

MIT, see [LICENSE](LICENSE). The sounds, the music and the character were made for this project and are under the same
licence. [NOTICE.md](NOTICE.md) lists the third-party code. The repo has no files from any game, and this project isn't
connected to or endorsed by Rockstar Games, Take-Two or Bandai Namco.
