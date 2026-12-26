# Features

What needs the plugin `GTAmariMap.asi` is marked **(plugin)**.

## The ball

- It rolls ahead of you, climbs curbs and stops at walls. You walk with the game's own controls, 2.5 times as fast as usual.
- The blue ball itself grows **(plugin)**. What it took rides on its surface and turns with it.
- Its size is shown on screen: "45cm 3mm", then "2m 15cm".
- A ball of 5 m or more that is stuck against something too big for it pushes through after a moment.

## What sticks

| Things | When |
|---|---|
| Props, people, vehicles | Their bulk is at most 75% of the ball's width |
| Buildings, walls, fences, trees **(plugin)** | Their bulk is at most 1.5 times the ball's width |
| Streets, ground, bridge decks **(plugin)** | The ball is over 10 m wide and `streets` is `on` |

Bulk is the side of a cube with the same volume, so a thin sign counts as small. One thing adds at most 15% to the ball's
volume, so nothing makes it leap. Mission entities, and things worn or held by something else, are left alone.

At most 180 things are shown on the ball. After that the smallest go inside it: they still count.

## You

- You grow slowly, with the average size of what the ball took **(plugin)**, and push with both hands.
- You can play a round as another character, and are yourself again afterwards.
- If you end up under the map you are put back where you last stood.

## Goals and clock

| Goal | Time added |
|---|---|
| 2 m | 4:00 |
| 4 m | 4:00 |
| 7 m | 5:00 |
| 12 m | 10:00 |
| 20 m | 15:00 |
| 40 m | 20:00 |

Time you have left is carried over. The clock turns red for the last 30 seconds.

## Crashes

Three hits at a sprint (5 m/s or more), each within 6 seconds of the one before, knock off what stuck last: at most 15% of
the things in one go. They fly off, can be picked up again after 1.5 seconds, and still go home when the round ends.

## Water

The ball floats, dives with you and climbs out after you. Fish stick.

## Sound

- Pickups play a rising scale: things taken within 0.7 seconds of each other go one note up, to the sixth.
- Large things land with a thud. Crashes, goals and time's up have their own sounds.
- A tune loops during the round.

## Keeping the game running

- The mod watches the frame rate. While the game is slow, small things go in without being shown.
- The game has room for 400 things spawned by scripts and closes when they run out, so the mod keeps 60 free.
- An error in the mod ends the round and puts everything back first.
