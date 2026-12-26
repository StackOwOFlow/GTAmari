# Using your own music, sounds, ball and character

Everything here is a setting in `gtamari.ini`, in the mod's folder (`scripts\gtamari`). Your files stay on your PC:
`.gitignore` keeps them out of the repo. Only use files you made or have the right to use, and don't add them to a pull
request unless their licence allows it. The same goes for videos you share with them.

## Music

Put the file in the mod's folder and name it:

```ini
music_file = my-song.mp3
```

MP3, FLAC, M4A and WAV are accepted. It loops during a round. If it can't be played, the mod's own tune plays and
`ViceHook.log` says why.

## Sounds

Pick a word, put it in front of the names below, and put the files in the mod's folder:

```ini
sounds = mine
```

| File | Heard when |
|---|---|
| `mine-pop1.wav` to `mine-pop6.wav` | something sticks, a note higher each time |
| `mine-thud1.wav` to `mine-thud6.wav` | something large sticks |
| `mine-crash.wav` | a hard hit |
| `mine-goal.wav` | a goal is reached |
| `mine-over.wav` | time runs out |

You don't need all of them: the mod's own sound plays for each one that isn't there. Use 16-bit WAV, keep pops and thuds
under half a second, and cut the silence at the start.

## Ball

```ini
ball = prop_am_swissball_01a
```

Any object model of the game, by name. Round ones about 0.5 to 1.5 m wide work best. If the game refuses it, you get the
usual one.

## Character

```ini
character = csw_rivet_10
```

This can be a ped model of the game by name, or a custom character made with VicePeds. Empty means your own character.

### Rivet, the one that comes with the source

`characters/rivet.glb` is a small street-sweeping robot made for this project, about 1.1 m tall. It has to be turned into
a `.character` file on your own PC, because that step uses files from your copy of the game:

1. Install [VicePeds](https://github.com/FrosttysBots/VicePeds) and open its Importer.
2. Open `characters/rivet.glb`, choose the male skeleton, and use **Save as new character** with the name `Rivet`.
3. Put `Rivet.character` in `mods\Custom Characters` if the Importer didn't, and start the game.
4. Set `character = csw_rivet_10`.

### Your own

Any rigged humanoid GLB goes the same way. The name to use is `csw_`, the character's name in small letters with `_` for
everything else, and `_10`: "Tin Can" is `csw_tin_can_10`. If that doesn't work, give its key instead, `0x` and the 16
digits in VicePeds' `loader\list.txt`. If the game doesn't know the character you stay yourself, and the log says so.

To change Rivet, edit the shapes and colors in `tools/make-character.py` and run it from the repo root.
