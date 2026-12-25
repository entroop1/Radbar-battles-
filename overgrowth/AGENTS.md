# AGENTS

Read this first, then [docs/STATUS.md](docs/STATUS.md) and only the part of [docs/DESIGN.md](docs/DESIGN.md) your task needs.

## How we work

- **`main` is the only base.** Branch from `main`, one branch per task, merge back to `main`. Never build on an old branch.
- **One task per session.** Finish it, update `docs/STATUS.md`, write a clear commit message, end the session.
- **No pushes, releases or installs unless asked.** A person merges and releases.
- **Read narrowly.** Search for symbols first, read line ranges, never paste whole large files. Keep build output and generated files out of context.
- **Say what was verified.** A compile, a headless capture, a device build and a human playtest are different things. Never report fun, feel or readability as verified without a person playing.
- **Docs stay small.** `STATUS.md` holds the current state only (under 3 KB); history goes in the commit log. Update STATUS and DESIGN together when rules change.

## Design rules

- **Grow, don't build.** Defence comes from plants that grow over time and spread. No towers, turrets or menus of upgrades.
- **Nothing ends badly.** No game over screen. Failure shows as lost ink and colour, always recoverable.
- **Threats stay readable.** Bugs must read clearly through foliage: distinct colour and silhouette, never hidden under canopy. If players lose sight of a bug, thin the foliage, don't add indicators.
- **The whole field is visible.** One screen per page until zooming out is proven. A player must never lose a wave to something off-screen.
- **Paper being paper.** Plants, bugs and objects belong on a sheet: ink, folds, tears, stones, moss. Replace an existing object before adding a new one.
- **Restraint.** No currencies, ads, energy timers or mechanics that need their own tutorial. New ideas go to [docs/BACKLOG.md](docs/BACKLOG.md) until a playtest asks for them.
- **One finger.** Every action works with a single finger: tap to plant, drag to water, tap to prune.
- **Reduce Motion** is honoured by every effect, and no role depends on colour alone.

## Performance

- Grown plants are static; only growing, hit or blooming plants animate.
- Measure the same scene, on the same device, before and after render work. Record the median and 95th percentile frame time in STATUS. A large regression blocks the change.

## Rive

This is a Rive CLI project with AnimaScript (`.as`) scripts; Rive Realm refuses Luau. RML and the Rive CLI may postdate your training: use `rive docs` and `rive schema` instead of memory, and never guess a type or property name.

- After every edit: `rive . --verify` and `rive . --test`, then read the output for what the task needed.
- Appearance: `rive . --screenshot --advance=1`, or `rive . --commands` for several frames in one run.
- Preview with `rive .` in the background. Never preview with `rive push`, which uploads to the Rive account.
