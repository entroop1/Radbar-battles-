# Monkey run

A test of a reverse tower defence, on the same paper as [Overgrowth](../overgrowth/README.md): ten monkeys run for the fruit tree, the jungle is in the way, and you draw the vines they swing on.

**The question for players:** does catching a running monkey with a vine just in time feel great? If not, the idea stops here.

**Play it:** https://overgrowth-monkeys-3dnczg.rive.to (`rive . --publish=web` updates the same link)

```bash
rive .          # play it in a window
rive . --test   # the rules, and whole rounds played by a simple bot
```

## Rules

- **Monkeys never look.** They take the shortest way home, straight into thorns and traps, and turn aside only for vines and bananas.
- **Drag to draw a vine.** Any monkey in reach hops on and rides to its end, even while it is still being drawn. Vines cost ink, which refills when you are not drawing, and wither after 5.5 seconds.
- **Brambles** fling a monkey back to the start. **Snappers** hold one for 5.5 seconds, then spit it out: three taps or a vine through the trap frees it, and a tap on an open one shuts it for 4 seconds. **Thickets** block; a tap parts one for 3 seconds, for ink.
- **The jungle creeps** into open cells as the round goes on.
- **A round is one day,** 60 seconds. Whoever is still out at sunset camps for the night. Nobody is hurt.
- One is greedy, one keeps falling asleep, and one carries a baby.

## Files

| File | What it holds |
| --- | --- |
| `sim.as` | Rules, balance and the three pages. No drawing |
| `sim_test.as` | Rule tests and bot rounds |
| `game.as` | Layout, touch, drawing |
| `flora.as`, `leaf_sheet.as`, `art/leaves.png` | Ink Roam's leaves, copied from Overgrowth. Rebuild the sheet there with `tools/bake_leaves.py` |

## Status

**Checked:** 13 tests pass; all three pages captured under simulated touch at 390 x 844, and the start screen at 375 x 667, 820 x 1180, 844 x 390 and 1280 x 800. The published build also plays by touch in Chromium with Rive's web runtime 2.61.0 (page 1).

**Bot results:** with nobody playing, no monkey gets home. A slow bot brings home 10, 9 and 7 on the three pages, a quick one all ten.

**Not checked:** any person playing it, the hosted page itself, a real phone, or frame rate on a device. It has no sound yet.
