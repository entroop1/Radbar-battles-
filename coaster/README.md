# Vine coaster

A test game in the Ink Roam world: draw a vine, send a monkey down it, and see
if it works. A separate version from `../monkeys` and `../overgrowth`.

**Question for players:** can you look at your line, guess whether it will
work, and be wrong just often enough to laugh?

## How it plays

- **Draw** from the flag to the fruit tree. There is no timer, only a set
  amount of vine. **Rub out** just the bad piece, or **Undo**.
- **Test ride** sends Bean. If it fails, a cross marks where and says why.
  Amber vine nearly threw the rider; red, hatched vine did.
- Once Bean gets home you can **Open the ride** to all ten. Each holds on and
  catches the wind a little differently, so a close call for Bean may throw Dozy.
- The ride is marked for thrill, scare, queasiness and how many got home, gets
  a name (tap it for another), and keeps running until you change it.

## Rules

- Down the page is downhill. Drawing down gains speed, drawing up loses it.
- Pull in a bend is speed x speed / radius. Too much throws the rider.
- Too slow on a climb slides back. Rocking to a stop in a dip is stuck.
- A gap is leapt in the direction the vine points, for about 0.6 seconds.
- Hedges cut the vine. Thorns only hurt fallers. Traps catch slow riders.
- Loops, leaps, speed, near misses and bananas raise the thrill.

`sim.as` holds the rules and their numbers, `game.as` the drawing and touch.

## Status

Published at https://vine-coaster-xi2hmi.rive.to (Bartek workspace).

Three pages. Played by simulated touch in Chromium. Not yet played by a person, or timed on a phone. Rides are not
saved after the page is closed.

    rive . --verify
    rive . --test
