# Overgrowth

**Grow a jungle. Stop the bugs.**

A calm tower-defence game in the Ink Roam universe. You plant seeds on a paper page; they sprout, bush out and close into thickets over the waves. Paper-eating bugs look for the thinnest route through the jungle to the ink well. The jungle you grow is the maze.

Status: first playable test built, not yet played by people. See [docs/STATUS.md](docs/STATUS.md).

## Run it

Install the [Rive CLI](https://rive.app/docs/cli/getting-started), then from this folder:

```bash
rive .            # play it in a window
rive . --test     # run the rule tests
```

To play on a phone or publish, sign in with `rive login` first:

```bash
rive . --publish=web            # a web page anyone with the link can open
rive . --publish=realm --check  # ask Rive Realm whether it would accept it
rive . --publish=realm          # goes live on Rive Realm at once
```

## The game as a player meets it

- **Plant, then wait.** Tap to plant a seed. It starts as a pencil sketch, inks in when watered, and comes alive in colour. Old growth is strong; seedlings are fragile.
- **The gap is the maze.** Bugs follow the thinnest route. Thick beds slow and turn them; you shape where they walk by what you grow.
- **Plants have effects.** Brambles sting, sundews catch, ferns slow, lure flowers pull bugs aside, vines spread into gaps.
- **Nothing ends badly.** Bugs that reach the well drink some of its ink. The page can fade but never dies; you can always replant or retry the wave.

## Documents

| File | What it holds |
| --- | --- |
| [AGENTS.md](AGENTS.md) | Rules for anyone (person or agent) changing the project |
| [docs/DESIGN.md](docs/DESIGN.md) | Core rules, plants, bugs and the first test |
| [docs/STATUS.md](docs/STATUS.md) | What exists right now. Short, current state only |
| [docs/BACKLOG.md](docs/BACKLOG.md) | Ideas parked until a playtest asks for them |

Concept art: the "Overgrowth concept art" design canvas (key art, plants and bugs, growth stages, demo ad).

## Relationship to Ink Roam

Same world, same look: paper, ink, gouache wash, violet halftone shadows. Foliage techniques come from Ink Roam's Roam mode. Code is **ported** into this repo when needed, never linked across repos.
