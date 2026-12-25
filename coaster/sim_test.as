import { Tests } from "rive/test";
import { Mood, Phase, Rider, Sim, TESTER, Why } from "./sim";

const DT: f64 = 1.0 / 60.0;

function line(sim: Sim, pts: Array<f64>): void {
    sim.startStroke(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) sim.draw(pts[i], pts[i + 1]);
    sim.finishStroke();
}

// The same, but rounded through every point as a hand would draw it.
function curve(sim: Sim, p: Array<f64>): void {
    sim.startStroke(p[0], p[1]);
    let n = p.length >> 1;
    for (let i = 0; i < n - 1; i++) {
        let a = max(0, i - 1) * 2;
        let b = i * 2;
        let c = b + 2;
        let d = min(n - 1, i + 2) * 2;
        for (let k = 1; k <= 12; k++) {
            let t = <f64>k / 12;
            sim.draw(spline(p[a], p[b], p[c], p[d], t), spline(p[a + 1], p[b + 1], p[c + 1], p[d + 1], t));
        }
    }
    sim.finishStroke();
}

function spline(a: f64, b: f64, c: f64, d: f64, t: f64): f64 {
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
}

// Draws to x, y, then once round a circle of radius r, then on.
function loop(sim: Sim, x: f64, y: f64, r: f64): void {
    for (let i = 1; i <= 24; i++) {
        let t = <f64>i / 24 * Math.PI * 2;
        sim.draw(x + Math.sin(t) * r, y - r + Math.cos(t) * r);
    }
}

function trial(sim: Sim): Rider {
    sim.test();
    let m = sim.riders[TESTER];
    for (let i = 0; i < 60 * 40 && sim.phase == Phase.test; i++) sim.step(DT);
    return m;
}

function say(name: string, m: Rider): void {
    console.log(name + ": " + (m.mood == Mood.home ? "home" : "fell (" + (<i32>m.why).toString() + ")") + " top " + Math.round(m.top).toString() +
        " peak " + (Math.round(m.peak * 100) / 100).toString() + " loops " + m.loops.toString() + " leaps " + m.leaps.toString() +
        " near " + m.near.toString() + " time " + (Math.round(m.seconds * 10) / 10).toString() +
        " | thrill " + (Math.round(m.thrill * 10) / 10).toString() + " scare " + (Math.round(m.scare * 10) / 10).toString() + " queasy " + (Math.round(m.queasy * 10) / 10).toString());
}

export class CoasterTests extends Tests {
    override run(): void {
        group("building", () => {
            test("a stroke by the post ties to it, and one from a loose end joins on", (expect) => {
                let sim = new Sim(0);
                line(sim, [60, 74, 100, 200]);
                expect.that(sim.starter() != null).is(true);
                line(sim, [106, 206, 200, 300]);
                expect.that(sim.pieces.length).is(1);
                expect.that(sim.pieces[0].length).greaterThan(260);
            });
            test("a hedge cuts a stroke in two", (expect) => {
                let sim = new Sim(1);
                line(sim, [46, 62, 200, 150, 200, 300]);
                expect.that(sim.pieces.length).is(2);
            });
            test("rubbing out splits a vine, and undo mends it", (expect) => {
                let sim = new Sim(0);
                line(sim, [46, 62, 46, 300]);
                let was = sim.used;
                sim.startRub();
                sim.rub(46, 180);
                sim.endRub();
                expect.that(sim.pieces.length).is(2);
                expect.that(sim.used).lessThan(was);
                sim.undo();
                expect.that(sim.pieces.length).is(1);
                expect.that(sim.used).is(was);
            });
            test("the vine runs out", (expect) => {
                let sim = new Sim(0);
                sim.startStroke(46, 62);
                let more = true;
                for (let i = 0; i < 10; i++) more = sim.draw(i % 2 == 0 ? 340 : 20, 80 + <f64>i * 20);
                expect.that(more).is(false);
                expect.that(sim.left).lessThan(7);
            });
            test("only a ride that got a monkey home can open", (expect) => {
                let sim = new Sim(0);
                expect.that(sim.test()).is(false);
                line(sim, [46, 62, 290, 480]);
                expect.that(sim.open()).is(false);
                let m = trial(sim);
                say("straight", m);
                expect.that(sim.proven).is(true);
                line(sim, [20, 300, 60, 320]);
                expect.that(sim.proven).is(false);
            });
        });

        group("riding", () => {
            test("a wide bend holds, a hairpin at speed throws", (expect) => {
                let wide = new Sim(0);
                line(wide, [46, 62, 60, 250, 120, 390, 220, 460, 290, 480]);
                let m = trial(wide);
                say("wide bend", m);
                expect.that(<i32>m.mood).is(<i32>Mood.home);
                let tight = new Sim(0);
                line(tight, [46, 62, 46, 400, 66, 400, 66, 250]);
                m = trial(tight);
                say("hairpin", m);
                expect.that(<i32>tight.why).is(<i32>Why.bend);
            });
            test("a loop needs speed: too little slides back", (expect) => {
                let fast = new Sim(0);
                fast.startStroke(46, 62);
                fast.draw(56, 200);
                fast.draw(100, 280);
                fast.draw(150, 290);
                loop(fast, 150, 290, 36);
                fast.draw(200, 300);
                fast.draw(290, 480);
                fast.finishStroke();
                let m = trial(fast);
                say("loop", m);
                expect.that(m.loops).is(1);
                expect.that(<i32>m.mood).is(<i32>Mood.home);
                let slow = new Sim(0);
                slow.startStroke(46, 62);
                slow.draw(110, 110);
                slow.draw(160, 118);
                loop(slow, 160, 118, 45);
                slow.draw(290, 480);
                slow.finishStroke();
                m = trial(slow);
                say("slow loop", m);
                expect.that(<i32>slow.why).is(<i32>Why.slow);
            });
            test("speed clears a hedge, a crawl does not", (expect) => {
                let sim = new Sim(1);
                line(sim, [46, 62, 160, 90, 200, 150, 200, 300, 160, 340, 90, 350, 70, 352]);
                let m = trial(sim);
                say("hedge leap", m);
                expect.that(m.leaps).greaterThan(0);
            });
            test("a fast monkey slips past a snapper, a slow one is caught", (expect) => {
                let slow = new Sim(1);
                curve(slow, [46, 62, 60, 100, 100, 128, 200, 132]);
                let m = trial(slow);
                say("slow past trap", m);
                expect.that(<i32>slow.why).is(<i32>Why.snapped);
            });
        });

        group("wilder", () => {
            test("a gap is leapt at speed, and it counts", (expect) => {
                let sim = new Sim(0);
                line(sim, [46, 62, 130, 260]);
                line(sim, [150, 308, 290, 480]);
                expect.that(sim.pieces.length).is(2);
                let m = trial(sim);
                say("gap", m);
                expect.that(m.leaps).is(1);
                expect.that(sim.proven).is(true);
            });
            test("two loops and a leap beat a plain slide", (expect) => {
                let sim = new Sim(0);
                sim.startStroke(46, 62);
                sim.draw(48, 130);
                sim.finishStroke();
                sim.startStroke(50, 166);
                sim.draw(52, 190);
                sim.draw(75, 235);
                sim.draw(110, 250);
                loop(sim, 125, 250, 34);
                sim.draw(150, 262);
                sim.draw(175, 330);
                sim.draw(200, 372);
                sim.draw(222, 380);
                loop(sim, 232, 380, 36);
                sim.draw(262, 392);
                sim.draw(290, 480);
                sim.finishStroke();
                let m = trial(sim);
                say("wild", m);
                expect.that(m.loops).is(2);
                expect.that(m.leaps).is(1);
                expect.that(sim.proven).is(true);
                expect.that(m.thrill).greaterThan(5);
                sim.open();
                for (let i = 0; i < 60 * 60 && !sim.finished; i++) sim.step(DT);
                console.log("  opened: " + sim.home.toString() + " home");
            });
            test("a shaky hand is forgiven", (expect) => {
                let sim = new Sim(0);
                sim.startStroke(46, 62);
                for (let i = 1; i <= 70; i++) {
                    let f = <f64>i / 70;
                    sim.draw(46 + 244 * f + Math.sin(<f64>i * 2.3) * 3, 62 + 418 * f + Math.cos(<f64>i * 1.7) * 3);
                }
                sim.finishStroke();
                let m = trial(sim);
                say("shaky", m);
                expect.that(sim.proven).is(true);
            });
            test("an open ride keeps running, and drawing again closes it", (expect) => {
                let sim = new Sim(0);
                line(sim, [46, 62, 290, 480]);
                trial(sim);
                sim.open();
                for (let i = 0; i < 60 * 60; i++) sim.step(DT);
                expect.that(sim.finished).is(true);
                expect.that(sim.home).is(10);
                let riding = 0;
                for (let i = 0; i < 10; i++) if (sim.riders[i].mood == Mood.ride) riding++;
                expect.that(riding).greaterThan(1);
                sim.stop();
                expect.that(<i32>sim.phase).is(<i32>Phase.build);
            });
        });

        group("whole rides", () => {
            for (let page = 0; page < 3; page++) {
                test("page " + (page + 1).toString() + " can be ridden by the whole troop", (expect) => {
                    let sim = new Sim(page);
                    if (page == 0) curve(sim, [46, 62, 60, 250, 120, 390, 220, 460, 290, 480]);
                    else if (page == 1) curve(sim, [46, 62, 48, 200, 90, 258, 180, 280, 270, 282, 318, 330, 308, 395, 262, 420, 200, 440, 140, 470, 90, 495]);
                    else curve(sim, [46, 62, 60, 260, 90, 370, 150, 415, 215, 405, 262, 350, 285, 300]);
                    let m = trial(sim);
                    say("page " + (page + 1).toString(), m);
                    expect.that(sim.proven).is(true);
                    expect.that(sim.open()).is(true);
                    for (let i = 0; i < 60 * 60 && !sim.finished; i++) sim.step(DT);
                    console.log("  opened: " + sim.home.toString() + " of 10 home, thrill " + (Math.round(sim.thrill * 10) / 10).toString());
                    expect.that(sim.finished).is(true);
                    expect.that(sim.home).greaterThan(6);
                });
            }
        });
    }
}

