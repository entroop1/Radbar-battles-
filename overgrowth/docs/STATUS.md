# Status

**Stage:** the [first test](DESIGN.md#first-test) is built and waiting for people to play it.

**What exists:** one page, four plants (shrub, fern, bramble, lure), silverfish, three waves, retry and carry on, a Motion switch, upright and wide layouts.

| File | What it holds |
| --- | --- |
| `sim.as` | All rules and balance numbers. No drawing |
| `sim_test.as` | Rule tests, and whole waves played by simple bots |
| `flora.as` | How plants look at each stage |
| `shapes.as` | Shared path builders |
| `game.as` | Layout, touch, drawing |

Scripts are AnimaScript because Rive Realm refuses Luau.

**Verified:** compiles with no warnings; 15 rule tests pass; all three waves played with simulated touches in headless captures (390 x 844), and the layout captured at 375 x 667, 820 x 1180, 844 x 390 and 1280 x 800.

The published `.riv` also loads and plays by touch in Chromium with Rive's web runtime 2.61.0 (planting, watering, first wave).

**Play it:** https://overgrowth-6m499g.rive.to (`rive . --publish=web` updates the same link).

**Not verified:** any real phone, the hosted page itself, a Realm submission, frame rate on a device, and whether it is fun or readable. No person has played it.

**Balance, from the bots only:** a bare page fades in wave 3; shrubs alone also fade there; two staggered beds with stings and ferns at the gaps hold all three waves.

**Performance:** no device numbers yet. Settled plants are painted once into a canvas and reused, so only moving plants, bugs and the tray are drawn each frame.

**Next:** play it on a phone and answer the first test's question.
