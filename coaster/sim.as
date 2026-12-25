// The rules of the vine coaster. No drawing here. Distances are page points,
// times are seconds, and down the page is downhill.
export const COLS: i32 = 9;
export const ROWS: i32 = 14;
export const CELL: f64 = 40;
export const PAGE_W: f64 = 360;
export const PAGE_H: f64 = 560;
export const TROOP: i32 = 10;
export const SEG: f64 = 6;
export const HOME_R: f64 = 40;
export const POST_R: f64 = 42;

// The ride itself
const PULL: f64 = 70;
const AIR_DRAG: f64 = 0.0013;
const ROLLING: f64 = 4;
const PUSH: f64 = 42;
// The most sideways pull a monkey can hold on to: speed x speed / radius.
export const GRIP: f64 = 650;
const LEAP: f64 = 0.62;
const CATCH: f64 = 16;
export const SNAP_SPEED: f64 = 100;
const SNAP: f64 = 28;
const FAR: f64 = 1e9;

export const NAMES: StaticArray<string> = ["Pip", "Biscuit", "Mango", "Dozy", "Mama", "Rascal", "Bean", "Coco", "Fig", "Tuck"];
export const SLEEPY: i32 = 3;
export const MOTHER: i32 = 4;
// How tight each one holds, and how much the air slows them.
const HOLD: StaticArray<f64> = [0.95, 1.0, 1.03, 0.9, 1.1, 1.05, 1.0, 0.97, 1.02, 0.94];
const DRAG: StaticArray<f64> = [1.16, 0.88, 1.0, 1.06, 0.94, 1.02, 1.0, 1.08, 0.97, 1.05];
// Bean is as average as monkeys come.
export const TESTER: i32 = 6;

// # hedge too tall to draw through, x thorns, o snapper, b bananas
const MAPS: StaticArray<string> = [
    "........." +
    "........." +
    "........." +
    "....b...." +
    "........." +
    ".xxx....." +
    ".xxxx..b." +
    "........." +
    ".b......." +
    "....xxx.." +
    "...xxx..." +
    "........." +
    "........." +
    ".........",

    "........." +
    "........." +
    "........." +
    "..o...b.." +
    "........." +
    "...######" +
    "........." +
    ".b....x.." +
    "......xx." +
    "######..." +
    ".......o." +
    "...b....." +
    "........." +
    ".........",

    "........." +
    "........." +
    "....##..." +
    "....##..." +
    ".b..##..." +
    "....##..." +
    "xx..##..." +
    "x...##..." +
    "....oo..b" +
    "........." +
    "b...x...." +
    "...xxx..." +
    "...xxx..." +
    ".........",
];
export const PAGE_COUNT: i32 = 3;
const POSTS: StaticArray<f64> = [46, 62, 46, 62, 46, 62];
const TREES: StaticArray<f64> = [290, 500, 70, 500, 290, 270];
const SUPPLY: StaticArray<f64> = [1250, 1250, 1350];

export const enum Kind { hedge = 0, thorns = 1, snapper = 2 }
export const enum Phase { build = 0, test = 1, open = 2 }
export const enum Mood { waiting = 0, ride = 1, air = 2, held = 3, fallen = 4, home = 5 }
export const enum Why { none = 0, bend = 1, slow = 2, short = 3, snapped = 4, nowhere = 5 }

export class Plant {
    prey: Rider? = null;
    shut: f64 = 0;
    gape: f64 = 1;
    constructor(public kind: Kind, public col: i32, public row: i32, public seed: u32) {}
    get x(): f64 { return (<f64>this.col + 0.5) * CELL; }
    get y(): f64 { return (<f64>this.row + 0.5) * CELL; }
}

export class Banana {
    constructor(public x: f64, public y: f64) {}
}

// One unbroken length of vine, a point every SEG.
export class Piece {
    xs: Array<f64> = [];
    ys: Array<f64> = [];
    // How hard the last test pulled at each point; over 1 is over the edge.
    load: Array<f64> = [];

    get n(): i32 { return this.xs.length; }
    get length(): f64 { return <f64>(this.xs.length - 1) * SEG; }

    copy(): Piece {
        let p = new Piece();
        p.xs = this.xs.slice();
        p.ys = this.ys.slice();
        p.load = this.load.slice();
        return p;
    }

    add(x: f64, y: f64): void {
        this.xs.push(x);
        this.ys.push(y);
        this.load.push(0);
    }

    flip(): void {
        this.xs.reverse();
        this.ys.reverse();
        this.load.reverse();
    }

    x(s: f64): f64 { return along(this.xs, s); }
    y(s: f64): f64 { return along(this.ys, s); }

    // Heading at s, read over a short length so a shaky hand is forgiven.
    heading(s: f64): f64 {
        let a = Math.max(0, s - 7);
        let b = Math.min(this.length, s + 7);
        return Math.atan2(this.y(b) - this.y(a), this.x(b) - this.x(a));
    }

    // Turn per point of length, signed.
    bend(s: f64): f64 {
        let a = Math.max(0, s - 13);
        let b = Math.min(this.length, s + 13);
        if (b - a < 12) return 0;
        return turn(this.heading(a), this.heading(b)) / (b - a);
    }

    nearest(x: f64, y: f64): f64 {
        let best = 0;
        let d = FAR;
        for (let i = 0; i < this.n; i++) {
            let e = Math.hypot(this.xs[i] - x, this.ys[i] - y);
            if (e < d) {
                d = e;
                best = i;
            }
        }
        return <f64>best * SEG;
    }

    // Rounds off a hand's wobble, then spaces the points evenly again.
    smooth(): void {
        let n = this.n;
        if (n < 4) return;
        for (let pass = 0; pass < 5; pass++) {
            let xs = this.xs.slice();
            let ys = this.ys.slice();
            for (let i = 1; i < n - 1; i++) {
                this.xs[i] = (xs[i - 1] + xs[i] * 2 + xs[i + 1]) / 4;
                this.ys[i] = (ys[i - 1] + ys[i] * 2 + ys[i + 1]) / 4;
            }
        }
        this.even();
    }

    even(): void {
        let total = 0.0;
        for (let i = 1; i < this.n; i++) total += Math.hypot(this.xs[i] - this.xs[i - 1], this.ys[i] - this.ys[i - 1]);
        let count = max(1, <i32>Math.round(total / SEG));
        let gap = total / <f64>count;
        let xs: Array<f64> = [this.xs[0]];
        let ys: Array<f64> = [this.ys[0]];
        let run = 0.0;
        for (let i = 1; i < this.n; i++) {
            let dx = this.xs[i] - this.xs[i - 1];
            let dy = this.ys[i] - this.ys[i - 1];
            let d = Math.hypot(dx, dy);
            while (xs.length < count && run + d >= gap * <f64>xs.length) {
                let f = d > 0 ? (gap * <f64>xs.length - run) / d : 0;
                xs.push(this.xs[i - 1] + dx * f);
                ys.push(this.ys[i - 1] + dy * f);
            }
            run += d;
        }
        xs.push(this.xs[this.n - 1]);
        ys.push(this.ys[this.n - 1]);
        this.xs = xs;
        this.ys = ys;
        this.load = [];
        for (let i = 0; i < xs.length; i++) this.load.push(0);
    }
}

function along(a: Array<f64>, s: f64): f64 {
    let f = Math.max(0, Math.min(<f64>(a.length - 1), s / SEG));
    let i = min(<i32>f, a.length - 1);
    let j = min(i + 1, a.length - 1);
    return a[i] + (a[j] - a[i]) * (f - <f64>i);
}

function turn(a: f64, b: f64): f64 {
    let d = b - a;
    while (d > Math.PI) d -= Math.PI * 2;
    while (d < -Math.PI) d += Math.PI * 2;
    return d;
}

export class Rider {
    x: f64 = 0;
    y: f64 = 0;
    z: f64 = 0;
    mood: Mood = Mood.waiting;
    timer: f64 = 0;
    age: f64 = 0;
    facing: f64 = 1;
    piece: Piece? = null;
    s: f64 = 0;
    // Along the vine; below 0 is back towards the piece's first point.
    v: f64 = 0;
    vx: f64 = 0;
    vy: f64 = 0;
    left: Piece? = null;
    strain: f64 = 0;
    slack: f64 = 0;
    leapt: bool = false;

    // What this run was like
    top: f64 = 0;
    peak: f64 = 0;
    turned: f64 = 0;
    wind: f64 = 0;
    loops: i32 = 0;
    leaps: i32 = 0;
    near: i32 = 0;
    bananas: i32 = 0;
    airtime: f64 = 0;
    seconds: f64 = 0;
    why: Why = Why.none;
    whyX: f64 = 0;
    whyY: f64 = 0;
    done: bool = false;
    passed: Array<i32> = [];

    constructor(public index: i32) {}

    get speed(): f64 { return this.mood == Mood.air ? Math.hypot(this.vx, this.vy) : Math.abs(this.v); }

    get thrill(): f64 {
        return Math.max(0.4, Math.min(10, (this.top - 60) * 0.024 + <f64>this.loops * 1.7 + <f64>this.leaps * 1.2 + <f64>this.near * 0.9 + <f64>this.bananas * 0.3));
    }
    get scare(): f64 { return Math.min(10, Math.min(1.1, this.peak) * 5.5 + <f64>this.loops * 0.8 + this.airtime * 1.8); }
    get queasy(): f64 { return Math.min(10, this.turned / (Math.PI * 2) * 1.9 + <f64>this.loops * 0.9); }
}

export class Shout {
    age: f64 = 0;
    constructor(public words: string, public x: f64, public y: f64, public warm: bool, public thought: bool) {}
}

export class Sim {
    phase: Phase = Phase.build;
    plants: Array<Plant> = [];
    bananas: Array<Banana> = [];
    pieces: Array<Piece> = [];
    riders: Array<Rider> = [];
    shouts: Array<Shout> = [];
    // The stroke being drawn
    stroke: Piece? = null;
    postX: f64;
    postY: f64;
    treeX: f64;
    treeY: f64;
    supply: f64;
    // A test has got home on the vine exactly as it is now.
    proven: bool = false;
    tests: i32 = 0;
    // The last run that failed, and where it went wrong.
    why: Why = Why.none;
    whyX: f64 = 0;
    whyY: f64 = 0;
    results: i32 = 0;
    home: i32 = 0;
    thrill: f64 = 0;
    scare: f64 = 0;
    queasy: f64 = 0;
    best: f64 = 0;
    finished: bool = false;
    strokes: i32 = 0;
    private undos: Array<Array<Piece>> = [];
    private launchIn: f64 = 0;
    private nextUp: i32 = 0;

    constructor(public page: i32 = 0) {
        let k = page % PAGE_COUNT;
        this.postX = POSTS[k * 2];
        this.postY = POSTS[k * 2 + 1];
        this.treeX = TREES[k * 2];
        this.treeY = TREES[k * 2 + 1];
        this.supply = SUPPLY[k];
        let map = MAPS[k];
        for (let i = 0; i < COLS * ROWS; i++) {
            let c = map.charCodeAt(i);
            let col = i % COLS;
            let row = i / COLS;
            let seed = <u32>(i * 37 + 11 + k * 5);
            if (c == 35) this.plants.push(new Plant(Kind.hedge, col, row, seed));
            else if (c == 120) this.plants.push(new Plant(Kind.thorns, col, row, seed));
            else if (c == 111) this.plants.push(new Plant(Kind.snapper, col, row, seed));
            else if (c == 98) this.bananas.push(new Banana((<f64>col + 0.5) * CELL, (<f64>row + 0.5) * CELL));
        }
        for (let i = 0; i < TROOP; i++) this.riders.push(new Rider(i));
    }

    // Building

    get used(): f64 {
        let n = 0.0;
        for (let i = 0; i < this.pieces.length; i++) n += this.pieces[i].length;
        let k = this.stroke;
        if (k != null) n += k.length;
        return n;
    }

    get left(): f64 { return Math.max(0, this.supply - this.used); }

    // Hedges are too tall for a vine, so a stroke across one leaves a gap.
    blocked(x: f64, y: f64): bool {
        if (x < 5 || y < 5 || x > PAGE_W - 5 || y > PAGE_H - 5) return true;
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.kind == Kind.hedge && Math.abs(p.x - x) < 21 && Math.abs(p.y - y) < 21) return true;
        }
        return false;
    }

    private remember(): void {
        let all: Array<Piece> = [];
        for (let i = 0; i < this.pieces.length; i++) all.push(this.pieces[i].copy());
        this.undos.push(all);
        if (this.undos.length > 20) this.undos.shift();
    }

    get canUndo(): bool { return this.undos.length > 0; }

    undo(): void {
        if (this.phase != Phase.build || this.undos.length == 0) return;
        this.pieces = this.undos.pop();
        this.changed();
    }

    private changed(): void {
        this.proven = false;
        this.finished = false;
        this.why = Why.none;
    }

    // The loose end nearest a point, moved into `spot`. The post counts as one.
    private spotX: f64 = 0;
    private spotY: f64 = 0;
    private snapTo(x: f64, y: f64, reach: f64): bool {
        let d = reach;
        for (let i = 0; i < this.pieces.length; i++) {
            let p = this.pieces[i];
            for (let e = 0; e < 2; e++) {
                let k = e == 0 ? 0 : p.n - 1;
                let f = Math.hypot(p.xs[k] - x, p.ys[k] - y);
                if (f < d) {
                    d = f;
                    this.spotX = p.xs[k];
                    this.spotY = p.ys[k];
                }
            }
        }
        if (d < reach) return true;
        if (Math.hypot(this.postX - x, this.postY - y) < POST_R && this.starter() == null) {
            this.spotX = this.postX;
            this.spotY = this.postY;
            return true;
        }
        return false;
    }

    startStroke(x: f64, y: f64): bool {
        if (this.phase != Phase.build || this.left < SEG * 2) return false;
        this.remember();
        this.strokes++;
        this.changed();
        this.strokeX = x;
        this.strokeY = y;
        if (this.snapTo(x, y, 26)) {
            this.strokeX = this.spotX;
            this.strokeY = this.spotY;
        }
        this.openStroke(this.strokeX, this.strokeY);
        return true;
    }
    private strokeX: f64 = 0;
    private strokeY: f64 = 0;

    private openStroke(x: f64, y: f64): void {
        if (this.blocked(x, y)) return;
        let k = new Piece();
        k.add(x, y);
        this.stroke = k;
    }

    // Draws on to x, y. False when the vine has run out.
    draw(x: f64, y: f64): bool {
        while (true) {
            let dx = x - this.strokeX;
            let dy = y - this.strokeY;
            let d = Math.hypot(dx, dy);
            if (d < SEG) return true;
            if (this.left < SEG) return false;
            this.strokeX += dx / d * SEG;
            this.strokeY += dy / d * SEG;
            let k = this.stroke;
            if (this.blocked(this.strokeX, this.strokeY)) this.closeStroke();
            else if (k == null) this.openStroke(this.strokeX, this.strokeY);
            else k.add(this.strokeX, this.strokeY);
        }
    }

    finishStroke(): void {
        this.closeStroke();
    }

    private closeStroke(): void {
        let k = this.stroke;
        this.stroke = null;
        if (k == null || k.n < 4) return;
        k.smooth();
        this.pieces.push(k);
        this.join(k);
    }

    // Ties a new piece to any loose end it touches.
    private join(k: Piece): void {
        for (let i = this.pieces.length - 1; i >= 0; i--) {
            let p = this.pieces[i];
            if (p == k) continue;
            for (let e = 0; e < 4; e++) {
                let a = (e & 1) == 0 ? p.n - 1 : 0;
                let b = (e & 2) == 0 ? 0 : k.n - 1;
                if (Math.hypot(p.xs[a] - k.xs[b], p.ys[a] - k.ys[b]) > 20) continue;
                if (a == 0) p.flip();
                if (b != 0) k.flip();
                let all = p.copy();
                for (let j = 0; j < k.n; j++) if (j > 0 || Math.hypot(p.xs[p.n - 1] - k.xs[0], p.ys[p.n - 1] - k.ys[0]) > 3) all.add(k.xs[j], k.ys[j]);
                this.soften(all, p.n - 1);
                all.even();
                this.pieces.splice(i, 1);
                this.pieces.splice(this.pieces.indexOf(k), 1);
                this.pieces.push(all);
                this.join(all);
                return;
            }
        }
    }

    private soften(p: Piece, at: i32): void {
        for (let pass = 0; pass < 6; pass++) {
            for (let i = max(1, at - 4); i <= min(p.n - 2, at + 4); i++) {
                p.xs[i] = (p.xs[i - 1] + p.xs[i] * 2 + p.xs[i + 1]) / 4;
                p.ys[i] = (p.ys[i - 1] + p.ys[i] * 2 + p.ys[i + 1]) / 4;
            }
        }
    }

    startRub(): bool {
        if (this.phase != Phase.build) return false;
        this.remember();
        return true;
    }

    rub(x: f64, y: f64): void {
        let next: Array<Piece> = [];
        let cut = false;
        for (let i = 0; i < this.pieces.length; i++) {
            let p = this.pieces[i];
            let hit = false;
            for (let j = 0; j < p.n; j++) if (Math.hypot(p.xs[j] - x, p.ys[j] - y) < 15) hit = true;
            if (!hit) {
                next.push(p);
                continue;
            }
            cut = true;
            let run = new Piece();
            for (let j = 0; j <= p.n; j++) {
                if (j < p.n && Math.hypot(p.xs[j] - x, p.ys[j] - y) >= 15) {
                    run.add(p.xs[j], p.ys[j]);
                    run.load[run.n - 1] = p.load[j];
                    continue;
                }
                if (run.n >= 4) next.push(run);
                run = new Piece();
            }
        }
        if (!cut) return;
        this.pieces = next;
        this.changed();
    }

    // A rub that touched nothing leaves nothing to undo.
    endRub(): void {
        let n = this.undos.length;
        if (n == 0) return;
        let last = this.undos[n - 1];
        if (last.length != this.pieces.length) return;
        for (let i = 0; i < last.length; i++) if (last[i].n != this.pieces[i].n) return;
        this.undos.pop();
    }

    // The piece that begins at the post.
    starter(): Piece? {
        for (let i = 0; i < this.pieces.length; i++) {
            let p = this.pieces[i];
            let a = Math.hypot(p.xs[0] - this.postX, p.ys[0] - this.postY);
            let b = Math.hypot(p.xs[p.n - 1] - this.postX, p.ys[p.n - 1] - this.postY);
            if (Math.min(a, b) > 26) continue;
            if (b < a) p.flip();
            return p;
        }
        return null;
    }

    // Riding

    private clear(): void {
        for (let i = 0; i < TROOP; i++) this.riders[i] = new Rider(i);
        for (let i = 0; i < this.plants.length; i++) {
            this.plants[i].prey = null;
            this.plants[i].shut = 0;
        }
        this.shouts = [];
        this.results = 0;
        this.home = 0;
    }

    test(): bool {
        if (this.phase != Phase.build || this.starter() == null) return false;
        this.clear();
        this.phase = Phase.test;
        this.tests++;
        this.why = Why.none;
        for (let i = 0; i < this.pieces.length; i++) this.pieces[i].load.fill(0);
        this.launch(TESTER);
        return true;
    }

    open(): bool {
        if (this.phase != Phase.build || !this.proven) return false;
        this.clear();
        this.phase = Phase.open;
        this.finished = false;
        this.thrill = 0;
        this.scare = 0;
        this.queasy = 0;
        this.nextUp = 0;
        this.launchIn = 0.4;
        return true;
    }

    // Back to the drawing.
    stop(): void {
        if (this.phase == Phase.build) return;
        this.clear();
        this.phase = Phase.build;
    }

    private launch(i: i32): void {
        let p = this.starter();
        if (p == null) return;
        let m = new Rider(i);
        this.riders[i] = m;
        m.piece = p;
        m.mood = Mood.ride;
        m.v = PUSH;
        m.x = p.xs[0];
        m.y = p.ys[0];
    }

    private shout(words: string, x: f64, y: f64, warm: bool, thought: bool = false): void {
        if (this.shouts.length > 6) this.shouts.shift();
        this.shouts.push(new Shout(words, x, y, warm, thought));
    }

    step(dt: f64): void {
        for (let i = this.shouts.length - 1; i >= 0; i--) {
            let s = this.shouts[i];
            s.age += dt;
            if (s.age > (s.thought ? 1.9 : 1.0)) this.shouts.splice(i, 1);
        }
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.kind != Kind.snapper) continue;
            if (p.prey == null && p.shut > 0) p.shut -= dt;
            let to = p.prey != null || p.shut > 0 ? 0.0 : 1.0;
            p.gape += (to - p.gape) * Math.min(1, dt * (to == 0 ? 22 : 5));
        }
        if (this.phase == Phase.open) {
            this.launchIn -= dt;
            if (this.launchIn <= 0) {
                // Once everyone has had a go they queue up and go round again.
                let m = this.riders[this.nextUp];
                let idle = m.mood == Mood.waiting ? true : m.mood == Mood.home ? m.timer > 2.5 : false;
                if (idle) {
                    this.launch(this.nextUp);
                    this.nextUp = (this.nextUp + 1) % TROOP;
                    this.launchIn = 1.05;
                }
            }
        }
        for (let i = 0; i < TROOP; i++) this.move(this.riders[i], dt);
    }

    private move(m: Rider, dt: f64): void {
        m.age += dt;
        switch (m.mood) {
            case Mood.waiting: return;
            case Mood.home:
                m.timer += dt;
                return;
            case Mood.ride:
                m.seconds += dt;
                this.ride(m, dt / 2);
                if (m.mood == Mood.ride) this.ride(m, dt / 2);
                break;
            case Mood.air:
                m.seconds += dt;
                this.fly(m, dt);
                break;
            case Mood.held:
                m.timer -= dt;
                if (m.timer <= 0) {
                    for (let i = 0; i < this.plants.length; i++) {
                        let p = this.plants[i];
                        if (p.prey != m) continue;
                        p.prey = null;
                        p.shut = 1.2;
                    }
                    this.shout("Ptoo!", m.x, m.y - 24, false);
                    this.fall(m);
                }
                return;
            case Mood.fallen: {
                m.timer -= dt;
                let t = 1 - Math.max(0, m.timer) / 1.3;
                m.z = Math.sin(t * Math.PI) * 60;
                m.x = m.vx + (this.postX + 60 - m.vx) * t;
                m.y = m.vy + (18 - m.vy) * t;
                if (m.timer <= 0) {
                    m.mood = Mood.waiting;
                    m.z = 0;
                    this.settle(m, false);
                }
                return;
            }
        }
        m.top = Math.max(m.top, m.speed);
        if (m.mood > Mood.air) return;
        for (let i = 0; i < this.bananas.length; i++) {
            let b = this.bananas[i];
            if (m.passed.includes(1000 + i) || Math.hypot(b.x - m.x, b.y - m.y) > 20) continue;
            m.passed.push(1000 + i);
            m.bananas++;
            this.shout("Yum!", b.x, b.y - 18, true);
        }
        if (Math.hypot(m.x - this.treeX, m.y - this.treeY) < HOME_R) {
            m.mood = Mood.home;
            m.timer = 0;
            m.z = 0;
            // One voice at a time, or nobody can be read.
            let quiet = true;
            for (let i = 0; i < this.shouts.length; i++) if (this.shouts[i].thought && this.shouts[i].age < 1.5) quiet = false;
            if (quiet) this.shout(this.thought(m), this.treeX, this.treeY - 56, true, true);
            this.settle(m, true);
        }
    }

    private ride(m: Rider, dt: f64): void {
        let p = m.piece!;
        let h = p.heading(m.s);
        let was = m.v;
        // Downhill is down the page. The air and the vine hold them back.
        let drag = AIR_DRAG * DRAG[m.index] * m.v * Math.abs(m.v);
        m.v += (PULL * Math.sin(h) - drag) * dt;
        // Once it has lost a climb it soon settles, so nobody waits long.
        let rub = ROLLING * (m.why == Why.slow ? 7 : 1) * dt;
        m.v = m.v > rub ? m.v - rub : m.v < -rub ? m.v + rub : 0;
        m.s += m.v * dt;
        if (was > 0 && m.v <= 0 && m.s > 20) {
            this.blame(m, Why.slow, p.x(m.s), p.y(m.s));
            this.shout("Uh-oh...", m.x, m.y - 26, false);
        }

        let end = m.v >= 0 ? m.s >= p.length : m.s <= 0;
        if (end) {
            let off = m.v >= 0 ? p.length : 0.0;
            m.x = p.x(off);
            m.y = p.y(off);
            // Slid all the way back to the start.
            if (Math.hypot(m.x - this.postX, m.y - this.postY) < 26) {
                this.blame(m, Why.slow, m.x, m.y);
                this.fall(m);
                return;
            }
            let g = p.heading(off);
            m.leapt = true;
            this.takeOff(m, Math.cos(g) * m.v, Math.sin(g) * m.v);
            if (m.speed > 50) this.shout("Wheee!", m.x, m.y - 26, true);
            return;
        }
        m.x = p.x(m.s);
        m.y = p.y(m.s);
        m.z = 0;
        if (Math.abs(Math.cos(h) * m.v) > 12) m.facing = Math.cos(h) * m.v > 0 ? 1 : -1;

        let bend = p.bend(m.s);
        let turned = bend * m.v * dt;
        m.turned += Math.abs(turned);
        m.wind += turned;
        if (Math.abs(m.wind) > Math.PI * 1.9) {
            m.wind = 0;
            m.loops++;
            this.shout("Loop!", m.x, m.y - 26, true);
        }
        let load = m.v * m.v * Math.abs(bend) / (GRIP * HOLD[m.index]);
        // An S unwinds itself; a straight run settles the count.
        if (Math.abs(bend) < 0.003) m.wind *= 1 - Math.min(1, dt * 2.5);
        m.peak = Math.max(m.peak, Math.min(1.2, load));
        if (this.phase == Phase.test) {
            let k = min(p.n - 1, <i32>Math.round(m.s / SEG));
            p.load[k] = Math.max(p.load[k], load);
        }
        m.strain = load > 1 ? m.strain + dt * (1 + (load - 1) * 4) : Math.max(0, m.strain - dt * 2);
        if (m.strain > 0.07) {
            this.blame(m, Why.bend, m.x, m.y);
            this.shout("Eeeek!", m.x, m.y - 26, false);
            m.leapt = false;
            this.takeOff(m, Math.cos(h) * m.v, Math.sin(h) * m.v);
            return;
        }

        // Rocking to a stop in a dip.
        m.slack = Math.abs(m.v) < 14 ? m.slack + dt : Math.max(0, m.slack - dt * 0.4);
        if (m.slack > 0.9) {
            this.blame(m, Why.slow, m.x, m.y);
            this.shout("Stuck!", m.x, m.y - 26, false);
            this.fall(m);
            return;
        }

        for (let i = 0; i < this.plants.length; i++) {
            let q = this.plants[i];
            if (q.kind != Kind.snapper || Math.hypot(q.x - m.x, q.y - m.y) > SNAP) continue;
            if (Math.abs(m.v) < SNAP_SPEED) {
                if (q.prey == null && q.shut <= 0) {
                    this.snap(m, q);
                    return;
                }
            } else if (!m.passed.includes(i)) {
                m.passed.push(i);
                m.near++;
                q.shut = 0.5;
                this.shout("Phew!", m.x, m.y - 26, true);
            }
        }
    }

    private snap(m: Rider, q: Plant): void {
        q.prey = m;
        this.blame(m, Why.snapped, q.x, q.y);
        m.piece = null;
        m.mood = Mood.held;
        m.timer = 1.5;
        m.x = q.x;
        m.y = q.y;
        m.z = 0;
        this.shout("Snap!", m.x, m.y - 26, false);
    }

    private takeOff(m: Rider, vx: f64, vy: f64): void {
        m.left = m.piece;
        m.piece = null;
        m.vx = vx;
        m.vy = vy;
        m.timer = 0;
        m.strain = 0;
        m.mood = Mood.air;
    }

    private fly(m: Rider, dt: f64): void {
        m.timer += dt;
        m.airtime += dt;
        m.vy += PULL * 0.5 * dt;
        m.x += m.vx * dt;
        m.y += m.vy * dt;
        let t = m.timer / LEAP;
        m.z = Math.sin(Math.min(1, t) * Math.PI) * 18;
        if (Math.abs(m.vx) > 12) m.facing = m.vx > 0 ? 1 : -1;
        // Any other vine in reach is caught, and what speed points along it is kept.
        for (let i = 0; i < this.pieces.length; i++) {
            let p = this.pieces[i];
            if (p == m.left && m.timer < 0.3) continue;
            let s = p.nearest(m.x, m.y);
            if (Math.hypot(p.x(s) - m.x, p.y(s) - m.y) > CATCH) continue;
            let h = p.heading(s);
            m.piece = p;
            m.s = s;
            m.v = m.vx * Math.cos(h) + m.vy * Math.sin(h);
            // Just enough to not be thrown straight off the end again.
            m.s = Math.max(1, Math.min(p.length - 1, m.s));
            m.mood = Mood.ride;
            m.wind = 0;
            if (m.leapt) m.leaps++;
            this.shout(m.leapt ? "Caught it!" : "Lucky!", m.x, m.y - 28, true);
            m.why = Why.none;
            return;
        }
        if (m.timer < LEAP && m.x > 4 && m.x < PAGE_W - 4 && m.y < PAGE_H - 4 && m.y > 0) return;
        if (m.why != Why.bend) this.blame(m, Why.short, m.x, m.y);
        for (let i = 0; i < this.plants.length; i++) {
            let q = this.plants[i];
            if (Math.hypot(q.x - m.x, q.y - m.y) > 26) continue;
            if (q.kind == Kind.snapper && q.prey == null) {
                let why = m.why;
                let x = m.whyX;
                let y = m.whyY;
                this.snap(m, q);
                this.blame(m, why, x, y);
                return;
            }
            this.shout(q.kind == Kind.thorns ? "Ouch!" : "Oof!", m.x, m.y - 24, false);
            this.fall(m);
            return;
        }
        this.shout("Bonk!", m.x, m.y - 24, false);
        this.fall(m);
    }

    private blame(m: Rider, why: Why, x: f64, y: f64): void {
        m.why = why;
        m.whyX = x;
        m.whyY = y;
    }

    private fall(m: Rider): void {
        m.piece = null;
        m.mood = Mood.fallen;
        m.timer = 1.3;
        m.vx = m.x;
        m.vy = m.y;
    }

    // One run is over, either way.
    private settle(m: Rider, home: bool): void {
        if (this.phase == Phase.test) {
            this.phase = Phase.build;
            this.proven = home;
            this.thrill = home ? m.thrill : 0;
            if (!home) {
                this.why = m.why;
                this.whyX = m.whyX;
                this.whyY = m.whyY;
            }
            return;
        }
        if (this.phase != Phase.open || this.finished) return;
        this.results++;
        if (home) {
            this.home++;
            this.thrill += m.thrill;
            this.scare += m.scare;
            this.queasy += m.queasy;
        }
        if (this.results < TROOP) return;
        let n = <f64>max(1, this.home);
        this.thrill /= n;
        this.scare /= n;
        this.queasy /= n;
        this.best = Math.max(this.best, this.thrill);
        this.finished = true;
    }

    private thought(m: Rider): string {
        let k = m.index % 2;
        if (m.queasy > 7) return k == 0 ? "I feel sick" : "Everything is spinning";
        if (m.loops > 1) return "LOOPS! Again!";
        if (m.loops == 1 && k == 0) return "Loop! Loop! Loop!";
        if (m.thrill > 7) return k == 0 ? "Again! Again!" : "Best ride EVER";
        if (m.peak > 0.93) return k == 0 ? "I nearly fell off!" : "My hands hurt";
        if (m.leaps > 0) return k == 0 ? "I can fly!" : "Was that gap on purpose?";
        if (m.bananas > 1) return "Snacks on board!";
        if (m.top < 115) return k == 0 ? "Too slow!" : "Is it over?";
        if (m.thrill < 4) return k == 0 ? "It was... nice" : (m.loops > 0 ? "Not bad!" : "Needs a loop");
        return k == 0 ? "That was fun!" : "One more go!";
    }
}
