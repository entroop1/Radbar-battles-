import { Tests } from "rive/test";
import { Bug, BugState, CALM_GROWTH, COLS, INK_KEEP, INK_MAX, Kind, Phase, Plant, ROWS, RUN_COST, Sim, SURGE_COST, WATER_COST, WELL_COL, WELL_ROW } from "./sim";

const DT: f64 = 1.0 / 30.0;

function pass(sim: Sim, seconds: f64): void {
    for (let t: f64 = 0; t < seconds; t += DT) sim.step(DT);
}

function grown(sim: Sim, kind: Kind, col: i32, row: i32, stage: i32): Plant {
    let p = sim.plant(kind, col, row)!;
    p.watered = true;
    p.stage = stage;
    p.grown = stage == 3 ? 60 : (stage == 2 ? 15 : 2.5);
    p.hp = p.maxHp();
    sim.route();
    return p;
}

// Plays the calm, then the wave, to whatever follows it.
function playWave(sim: Sim): void {
    pass(sim, CALM_GROWTH);
    sim.startWave();
    for (let i = 0; i < 30 * 180 && sim.phase == Phase.wave; i++) sim.step(DT);
}

// A row of plants across the page, watered while the ink lasts.
function row(sim: Sim, kind: Kind, r: i32, from: i32, to: i32): void {
    for (let c = from; c <= to; c++) {
        let p = sim.plant(kind, c, r);
        if (p != null && sim.ink > 35) sim.water(p);
    }
}

function report(name: string, sim: Sim): void {
    console.log(name + ": phase " + (<i32>sim.phase).toString() + " wave " + (sim.wave + 1).toString() +
        " ink " + Math.round(sim.ink).toString() + " turned back " + sim.turnedBack.toString() +
        " drank " + sim.drank.toString());
}

export class SimTests extends Tests {
    override run(): void {
        group("planting", () => {
            test("only on open paper", (expect) => {
                let sim = new Sim();
                expect.that(sim.canPlant(2, 5)).is(true);
                expect.that(sim.canPlant(2, 0)).is(false);
                expect.that(sim.canPlant(WELL_COL, WELL_ROW)).is(false);
                expect.that(sim.canPlant(WELL_COL + 1, WELL_ROW - 1)).is(false);
                expect.that(sim.canPlant(COLS, 5)).is(false);
                expect.that(sim.canPlant(2, ROWS)).is(false);
                sim.plant(Kind.fern, 2, 5);
                expect.that(sim.canPlant(2, 5)).is(false);
            });
            test("water costs ink and leaves the well its reserve", (expect) => {
                let sim = new Sim();
                let p = sim.plant(Kind.fern, 2, 5)!;
                expect.that(sim.water(p)).is(true);
                expect.that(sim.water(p)).is(false);
                expect.that(sim.ink).is(INK_MAX - WATER_COST);
                sim.ink = INK_KEEP + WATER_COST - 1;
                expect.that(sim.water(sim.plant(Kind.fern, 3, 5)!)).is(false);
            });
            test("dry seeds do not grow, watered ones sprout", (expect) => {
                let sim = new Sim();
                let dry = sim.plant(Kind.shrub, 1, 5)!;
                let wet = sim.plant(Kind.shrub, 2, 5)!;
                sim.water(wet);
                pass(sim, 5);
                expect.that(dry.stage).is(0);
                expect.that(wet.stage).is(1);
            });
            test("waiting in the calm only grows so much", (expect) => {
                let sim = new Sim();
                let p = sim.plant(Kind.shrub, 2, 5)!;
                sim.water(p);
                pass(sim, 300);
                expect.that(p.grown).lessThan(CALM_GROWTH + 0.1);
                expect.that(p.stage).is(2);
            });
        });

        group("calm", () => {
            test("a seed watered late still gets its full stretch of growth", (expect) => {
                let sim = new Sim();
                sim.water(sim.plant(Kind.shrub, 2, 5)!);
                pass(sim, 60);
                let late = sim.plant(Kind.shrub, 3, 5)!;
                sim.water(late);
                expect.that(sim.settled()).lessThan(1);
                pass(sim, 60);
                expect.that(late.stage).is(2);
                expect.that(sim.settled()).is(1);
            });
        });

        group("spreading", () => {
            test("a plant runs into the open cell beside it, for ink", (expect) => {
                let sim = new Sim();
                let p = grown(sim, Kind.shrub, 2, 5, 1);
                let q = sim.run(p, 3, 5)!;
                expect.that(q.watered).is(true);
                expect.that(<i32>q.kind).is(<i32>Kind.shrub);
                expect.that(q.from).is(p.index);
                expect.that(sim.ink).is(INK_MAX - RUN_COST);
                expect.that(sim.run(p, 3, 5) == null).is(true);
                expect.that(sim.run(p, 5, 5) == null).is(true);
                expect.that(sim.run(grown(sim, Kind.lure, 6, 5, 2), 7, 5) == null).is(true);
            });
            test("a surge lifts one stage, only while bugs are about", (expect) => {
                let sim = new Sim();
                let p = grown(sim, Kind.shrub, 2, 5, 1);
                expect.that(sim.surge(p)).is(false);
                sim.startWave();
                expect.that(sim.surge(p)).is(true);
                expect.that(p.stage).is(2);
                expect.that(p.blocks()).is(true);
                expect.that(sim.ink).is(INK_MAX - SURGE_COST);
            });
            test("a thicket creeps once, into the gap in its bed", (expect) => {
                let sim = new Sim();
                grown(sim, Kind.shrub, 2, 5, 2);
                let p = grown(sim, Kind.shrub, 4, 5, 2);
                sim.startWave();
                sim.surge(p);
                let q = sim.plantAt(3, 5);
                expect.that(q != null).is(true);
                expect.that(sim.spread).is(1);
                expect.that(q!.crept).is(true);
            });
        });

        group("bookworm", () => {
            test("goes straight through a young bed and leaves a hole", (expect) => {
                let sim = new Sim();
                for (let c = 0; c < COLS; c++) if (c != 8) grown(sim, Kind.shrub, c, 5, 2);
                let b = new Bug(4, 2, 500, 9, true);
                sim.startWave();
                sim.bugs.push(b);
                pass(sim, 14);
                expect.that(b.y).greaterThan(5);
                expect.that(Math.abs(b.x - 4)).lessThan(2.5);
            });
            test("is worn out by two rows of thicket", (expect) => {
                let sim = new Sim();
                for (let r = 4; r <= 6; r += 2) for (let c = 0; c < COLS; c++) grown(sim, Kind.shrub, c, r, 3);
                let b = new Bug(4, 2, 26, 9, true);
                sim.startWave();
                sim.bugs.push(b);
                pass(sim, 40);
                // The worm and the eight silverfish that came with it.
                expect.that(sim.turnedBack).is(9);
                expect.that(sim.drank).is(0);
            });
        });

        group("routes", () => {
            test("bugs take the gap in a bed", (expect) => {
                let sim = new Sim();
                for (let c = 0; c < COLS; c++) if (c != 7) grown(sim, Kind.shrub, c, 6, 3);
                let at = 4;
                let crossed = -1;
                for (let i = 0; i < 60 && at / COLS != WELL_ROW - 1; i++) {
                    at = sim.nextCell(at % COLS, at / COLS, 0);
                    if (at / COLS == 6) crossed = at % COLS;
                }
                expect.that(crossed).is(7);
            });
            test("no slipping through a diagonal bed", (expect) => {
                let sim = new Sim();
                grown(sim, Kind.shrub, 3, 5, 3);
                grown(sim, Kind.shrub, 4, 6, 3);
                let next = sim.nextCell(4, 5, 0);
                expect.that(next == 6 * COLS + 3).is(false);
            });
            test("a full block is chewed through, at its weakest plant", (expect) => {
                let sim = new Sim();
                for (let c = 0; c < COLS; c++) grown(sim, Kind.shrub, c, 6, c == 5 ? 2 : 3);
                let b = new Bug(4, 2, 500, 9);
                sim.startWave();
                sim.bugs.push(b);
                let chewed = false;
                let weak = sim.plantAt(5, 6)!;
                for (let i = 0; i < 30 * 40; i++) {
                    sim.step(DT);
                    if (b.state == BugState.chew && b.toCol == 5) chewed = true;
                }
                expect.that(chewed).is(true);
                expect.that(weak.stage).lessThan(3);
            });
        });

        group("the walk", () => {
            test("is too short on bare paper and long enough round staggered beds", (expect) => {
                let sim = new Sim();
                expect.that(sim.shortWalk()).is(true);
                for (let c = 0; c < COLS - 1; c++) grown(sim, Kind.shrub, c, 4, 2);
                for (let c = 1; c < COLS; c++) grown(sim, Kind.shrub, c, 7, 2);
                expect.that(sim.shortWalk()).is(false);
            });
        });

        group("plants", () => {
            test("ferns slow", (expect) => {
                let open = new Sim();
                let ferny = new Sim();
                for (let r = 1; r < 10; r++) for (let c = 0; c < COLS; c++) grown(ferny, Kind.fern, c, r, 3);
                let a = new Bug(4, 0, 500, 9);
                let b = new Bug(4, 0, 500, 9);
                open.startWave();
                ferny.startWave();
                open.bugs.push(a);
                ferny.bugs.push(b);
                pass(open, 4);
                pass(ferny, 4);
                expect.that(b.y).lessThan(a.y - 2);
            });
            test("brambles sting", (expect) => {
                let sim = new Sim();
                // No way round: every cell of the row pricks.
                for (let c = 0; c < COLS; c++) grown(sim, Kind.bramble, c, 5, 3);
                let b = new Bug(4, 2, 500, 9);
                sim.startWave();
                sim.bugs.push(b);
                pass(sim, 8);
                expect.that(b.energy).lessThan(500 - 8 - 3.9);
            });
            test("lures pull a bug aside, once", (expect) => {
                let sim = new Sim();
                let flower = grown(sim, Kind.lure, 6, 4, 3);
                let b = new Bug(4, 2, 500, 9);
                sim.startWave();
                sim.bugs.push(b);
                let visited = false;
                for (let i = 0; i < 30 * 25; i++) {
                    sim.step(DT);
                    if (b.state == BugState.nibble) visited = true;
                }
                expect.that(visited).is(true);
                expect.that(b.visited.length).is(1);
                expect.that(b.state == BugState.nibble).is(false);
                expect.that(flower.stage).greaterThan(0);
            });
        });

        group("waves", () => {
            test("a bare page gets by at first, fades by the last wave, and can be retried", (expect) => {
                let sim = new Sim();
                playWave(sim);
                report("bare", sim);
                expect.that(sim.wave).is(1);
                playWave(sim);
                playWave(sim);
                report("bare", sim);
                expect.that(<i32>sim.phase).is(<i32>Phase.faded);
                sim.retry();
                expect.that(<i32>sim.phase).is(<i32>Phase.calm);
                expect.that(sim.ink).greaterThan(50);
            });
            test("retry brings back what the bugs ate", (expect) => {
                let sim = new Sim();
                grown(sim, Kind.shrub, 2, 6, 3);
                sim.startWave();
                sim.prune(sim.plantAt(2, 6)!);
                sim.phase = Phase.faded;
                sim.retry();
                expect.that(sim.plantAt(2, 6) != null).is(true);
            });
            test("a simple jungle holds all three waves", (expect) => {
                for (let seed: u32 = 1; seed <= 5; seed++) {
                    let sim = new Sim(seed);
                    // Two beds with gaps on opposite sides, then thicken the gaps.
                    row(sim, Kind.shrub, 4, 1, 7);
                    row(sim, Kind.bramble, 5, 7, 8);
                    row(sim, Kind.fern, 6, 5, 8);
                    playWave(sim);
                    report("jungle", sim);
                    expect.that(sim.wave).is(1);
                    row(sim, Kind.shrub, 8, 2, 8);
                    row(sim, Kind.shrub, 4, 0, 0);
                    row(sim, Kind.fern, 8, 0, 1);
                    row(sim, Kind.bramble, 9, 0, 1);
                    playWave(sim);
                    report("jungle", sim);
                    expect.that(sim.wave).is(2);
                    row(sim, Kind.bramble, 6, 0, 2);
                    row(sim, Kind.lure, 6, 3, 3);
                    row(sim, Kind.fern, 10, 0, 8);
                    playWave(sim);
                    report("jungle", sim);
                    expect.that(<i32>sim.phase).is(<i32>Phase.done);
                }
            });
            test("shrubs alone are not enough for the last wave", (expect) => {
                let sim = new Sim();
                row(sim, Kind.shrub, 6, 0, 8);
                playWave(sim);
                report("shrubs", sim);
                if (sim.phase == Phase.faded) sim.carryOn();
                playWave(sim);
                report("shrubs", sim);
                if (sim.phase == Phase.faded) sim.carryOn();
                playWave(sim);
                report("shrubs", sim);
                expect.that(sim.ink).lessThan(INK_MAX);
            });
        });
    }
}
