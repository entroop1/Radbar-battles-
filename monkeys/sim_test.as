import { Tests } from "rive/test";
import { CELL, COLS, DAY, HOLD_TIME, Kind, Monkey, Mood, Phase, Plant, Sim, TICKLES, TROOP, VINE_LIFE } from "./sim";

const DT: f64 = 1.0 / 30.0;

function pass(sim: Sim, seconds: f64): void {
    for (let t: f64 = 0; t < seconds; t += DT) sim.step(DT);
}

function started(page: i32, seed: u32 = 1): Sim {
    let sim = new Sim(page, seed);
    sim.begin();
    return sim;
}

// A page with one monkey out, just above the first plant of a kind.
function above(sim: Sim, kind: Kind): Plant {
    for (let i = 0; i < TROOP; i++) sim.monkeys[i].timer = 999;
    let p = sim.plants[0];
    for (let i = 0; i < sim.plants.length; i++) if (sim.plants[i].kind == kind) {
        p = sim.plants[i];
        break;
    }
    let m = sim.monkeys[0];
    m.mood = Mood.run;
    m.x = p.x;
    m.y = p.y - 24;
    return p;
}

function risky(sim: Sim, col: i32, row: i32): bool {
    let p = sim.plantAt(col, row);
    return p != null && p.growth >= 1 && (p.kind != Kind.thicket || p.solid());
}

// A plain player: every `pause` seconds, finds the lowest monkey about to meet
// trouble and draws a vine along its way until the trouble is behind it.
function play(page: i32, seed: u32, pause: f64): Sim {
    let sim = started(page, seed);
    let wait: f64 = 1;
    while (sim.phase == Phase.play) {
        sim.step(DT);
        wait -= DT;
        if (wait > 0) continue;
        let who: Monkey? = null;
        for (let i = 0; i < TROOP; i++) {
            let m = sim.monkeys[i];
            if (m.mood == Mood.held) {
                sim.tap(m.x, m.y);
                wait = 0.3;
                who = null;
                break;
            }
            if (m.mood != Mood.run || m.y < 4 || (who != null && who.y > m.y)) continue;
            let c = <i32>(m.x / CELL);
            let r = <i32>(m.y / CELL);
            let near = false;
            for (let k = 0; k < 2; k++) {
                let n = sim.nextCell(c, r);
                c = n % COLS;
                r = n / COLS;
                if (risky(sim, c, r)) near = true;
            }
            if (near) who = m;
        }
        if (who == null || sim.ink < 45) continue;
        let v = sim.startVine(who.x, who.y);
        if (v == null) continue;
        let c = <i32>(who.x / CELL);
        let r = <i32>(who.y / CELL);
        let met = false;
        for (let k = 0; k < 9; k++) {
            let n = sim.nextCell(c, r);
            c = n % COLS;
            r = n / COLS;
            if (!sim.extend(v, (<f64>c + 0.5) * CELL, (<f64>r + 0.5) * CELL)) break;
            if (risky(sim, c, r)) met = true;
            else if (met) break;
        }
        sim.finish(v);
        wait = pause;
    }
    return sim;
}

export class SimTests extends Tests {
    override run(): void {
        group("vines", () => {
            test("carry a monkey over thorns", (expect) => {
                let sim = started(0);
                let p = above(sim, Kind.bramble);
                let v = sim.startVine(p.x, p.y - 30)!;
                sim.extend(v, p.x, p.y + 50);
                sim.finish(v);
                pass(sim, 1.6);
                expect.that(sim.monkeys[0].spills).is(0);
                expect.that(sim.monkeys[0].y).greaterThan(p.y + 30);
            });
            test("without one, thorns send it back to the start", (expect) => {
                let sim = started(0);
                above(sim, Kind.bramble);
                pass(sim, 1);
                expect.that(sim.monkeys[0].spills).is(1);
                expect.that(<i32>sim.monkeys[0].mood).is(<i32>Mood.flung);
            });
            test("can be ridden while still being drawn", (expect) => {
                let sim = started(0);
                let p = above(sim, Kind.bramble);
                let v = sim.startVine(p.x, p.y - 30)!;
                sim.extend(v, p.x, p.y);
                pass(sim, 2);
                expect.that(<i32>sim.monkeys[0].mood).is(<i32>Mood.ride);
                sim.extend(v, p.x, p.y + 60);
                pass(sim, 1);
                expect.that(sim.monkeys[0].y).greaterThan(p.y + 50);
            });
            test("cost ink, stop when it is gone, and wither", (expect) => {
                let sim = started(0);
                let v = sim.startVine(20, 20)!;
                expect.that(sim.extend(v, 340, 20)).is(false);
                expect.that(sim.ink).lessThan(3);
                expect.that(v.length).greaterThan(200);
                expect.that(v.open).is(false);
                pass(sim, VINE_LIFE + 0.1);
                expect.that(sim.vines.length).is(0);
                expect.that(sim.ink).greaterThan(50);
            });
            test("drawn up from the tree still lead down to it", (expect) => {
                let sim = started(0);
                let v = sim.startVine(180, 460)!;
                sim.extend(v, 180, 380);
                sim.finish(v);
                expect.that(v.ys[0]).lessThan(v.ys[v.ys.length - 1]);
            });
        });

        group("jungle", () => {
            test("a snapper holds a monkey, and a vine saves it", (expect) => {
                let sim = started(1);
                let p = above(sim, Kind.snapper);
                pass(sim, 1);
                let m = sim.monkeys[0];
                expect.that(<i32>m.mood).is(<i32>Mood.held);
                let v = sim.startVine(p.x, p.y)!;
                sim.extend(v, p.x, p.y + 70);
                sim.finish(v);
                pass(sim, 0.2);
                expect.that(<i32>m.mood).is(<i32>Mood.ride);
                expect.that(p.prey == null).is(true);
            });
            test("tickling frees a monkey too, and nobody saved is spat out", (expect) => {
                let sim = started(1);
                let p = above(sim, Kind.snapper);
                pass(sim, 1);
                for (let i = 0; i < TICKLES; i++) sim.tap(p.x, p.y);
                expect.that(<i32>sim.monkeys[0].mood).is(<i32>Mood.run);
                let other = started(1);
                above(other, Kind.snapper);
                pass(other, 1 + HOLD_TIME);
                expect.that(other.monkeys[0].spills).is(1);
            });
            test("a tapped snapper shuts and is safe to cross", (expect) => {
                let sim = started(1);
                let p = above(sim, Kind.snapper);
                sim.tap(p.x, p.y);
                pass(sim, 2);
                expect.that(sim.monkeys[0].spills).is(0);
                expect.that(sim.monkeys[0].y).greaterThan(p.y + 10);
            });
            test("a thicket stops them until it is parted", (expect) => {
                let sim = started(2);
                let p = above(sim, Kind.thicket);
                let m = sim.monkeys[0];
                pass(sim, 3);
                expect.that(m.y).lessThan(p.y - 15);
                expect.that(m.stuck).is(true);
                sim.tap(m.x, p.y);
                pass(sim, 2);
                expect.that(m.y).greaterThan(p.y);
            });
            test("keeps growing", (expect) => {
                let sim = started(0);
                pass(sim, 30);
                expect.that(sim.sprouted).greaterThan(1);
            });
        });

        group("rounds", () => {
            for (let page = 0; page < 3; page++) {
                test("page " + (page + 1).toString() + ": idle players lose the troop, busy ones do not", (expect) => {
                    let idle = started(page);
                    pass(idle, DAY + 1);
                    let words = "page " + (page + 1).toString() + ": idle " + idle.home().toString();
                    let slow = play(page, 5, 2.4);
                    words += ", slow " + slow.home().toString();
                    let low = TROOP;
                    for (let seed: u32 = 1; seed <= 4; seed++) {
                        let sim = play(page, seed, 1.0);
                        words += ", quick " + sim.home().toString() + " in " + Math.round(sim.time).toString() + "s";
                        low = min(low, sim.home());
                    }
                    console.log(words);
                    expect.that(<i32>idle.phase).is(<i32>Phase.over);
                    expect.that(idle.home()).lessThan(4);
                    expect.that(low).greaterThan(5);
                });
            }
        });
    }
}
