// The rules of the monkey run. No drawing here. Distances are page points,
// with a cell of 40, and times are seconds.
export const COLS: i32 = 9;
export const ROWS: i32 = 14;
export const CELLS: i32 = COLS * ROWS;
export const CELL: f64 = 40;
export const PAGE_W: f64 = 360;
export const PAGE_H: f64 = 560;
export const TREE_X: f64 = 180;
export const TREE_Y: f64 = 500;
export const TROOP: i32 = 10;
export const DAY: f64 = 60;
export const INK_MAX: f64 = 100;
export const INK_REFILL: f64 = 11;
// Ink for one point of vine: a full pot draws about half the page.
export const VINE_COST: f64 = 0.4;
export const PART_COST: f64 = 10;
export const PART_TIME: f64 = 3.2;
export const VINE_LIFE: f64 = 5.5;
export const HOLD_TIME: f64 = 5.5;
export const TICKLES: i32 = 3;
const SHUT_TIME: f64 = 4;
const SEG: f64 = 6;
const RUN: f64 = 52;
const RIDE: f64 = 112;
const REACH: f64 = 26;
const SEE_VINE: f64 = 60;
const HOME_R: f64 = 36;
const SNAP: f64 = 26;
const FAR: f64 = 1e9;

export const NAMES: StaticArray<string> = ["Pip", "Biscuit", "Mango", "Dozy", "Mama", "Rascal", "Bean", "Coco", "Fig", "Tuck"];
export const GREEDY: i32 = 1;
export const SLEEPY: i32 = 3;
export const MOTHER: i32 = 4;

// # thicket, x bramble, o snapper, b bananas
const PAGES: StaticArray<string> = [
    "........." +
    "........." +
    "........." +
    "#..b....#" +
    "#xxxxxxx#" +
    "........." +
    "b.......b" +
    "........." +
    "###xxx###" +
    "........." +
    "..b......" +
    "........." +
    "........." +
    ".........",

    "........." +
    "........." +
    ".......b." +
    ".o..o..o." +
    "........." +
    "####.####" +
    "b...o...b" +
    "........." +
    "###xxx###" +
    "...o.o..." +
    ".b....b.." +
    "........." +
    "........." +
    ".........",

    "........." +
    "........." +
    "x...b...x" +
    "..x...x.." +
    "#########" +
    "b.......b" +
    ".o..x..o." +
    "xx.###.xx" +
    "....o...." +
    "###xxx###" +
    ".b.....b." +
    "........." +
    "........." +
    ".........",
];
export const PAGE_COUNT: i32 = 3;

export const enum Kind { thicket = 0, bramble = 1, snapper = 2 }
export const enum Phase { ready = 0, play = 1, over = 2 }
export const enum Mood { waiting = 0, run = 1, ride = 2, held = 3, flung = 4, eat = 5, nap = 6, home = 7 }

export class Plant {
    // 0 a sketch, 2 in the way, 3 full grown.
    growth: f64 = 3;
    parted: f64 = 0;
    // Snappers: seconds left shut, how far open they look, and who is inside.
    shut: f64 = 0;
    gape: f64 = 1;
    prey: Monkey? = null;
    tickled: i32 = 0;
    hit: f64 = 9;
    constructor(public kind: Kind, public col: i32, public row: i32, public seed: u32) {}
    get x(): f64 { return (<f64>this.col + 0.5) * CELL; }
    get y(): f64 { return (<f64>this.row + 0.5) * CELL; }
    get index(): i32 { return this.row * COLS + this.col; }
    solid(): bool { return this.kind == Kind.thicket && this.growth >= 2 && this.parted <= 0; }
}

export class Banana {
    age: f64 = 0;
    constructor(public x: f64, public y: f64) {}
}

export class Vine {
    xs: Array<f64> = [];
    ys: Array<f64> = [];
    // Still being drawn.
    open: bool = true;
    age: f64 = 0;
    riders: i32 = 0;
    constructor(public id: i32, x: f64, y: f64) {
        this.xs.push(x);
        this.ys.push(y);
    }
    get length(): f64 { return <f64>(this.xs.length - 1) * SEG; }
    get left(): f64 { return this.open ? VINE_LIFE : VINE_LIFE - this.age; }
    x(at: f64): f64 { return along(this.xs, at); }
    y(at: f64): f64 { return along(this.ys, at); }
    // The nearest point's place along the vine.
    nearest(x: f64, y: f64): f64 {
        let best = 0;
        let d = FAR;
        for (let i = 0; i < this.xs.length; i++) {
            let e = Math.hypot(this.xs[i] - x, this.ys[i] - y);
            if (e < d) {
                d = e;
                best = i;
            }
        }
        return <f64>best * SEG;
    }
}

function along(a: Array<f64>, at: f64): f64 {
    let f = Math.max(0, Math.min(<f64>(a.length - 1), at / SEG));
    let i = min(<i32>f, a.length - 1);
    let j = min(i + 1, a.length - 1);
    return a[i] + (a[j] - a[i]) * (f - <f64>i);
}

export class Monkey {
    x: f64 = TREE_X;
    y: f64 = -20;
    // Height off the page: hops, swings and flights.
    z: f64 = 0;
    mood: Mood = Mood.waiting;
    timer: f64 = 0;
    age: f64 = 0;
    facing: f64 = 1;
    vine: Vine? = null;
    at: f64 = 0;
    lastVine: i32 = -1;
    // Just landed or freed: nothing stings yet.
    grace: f64 = 0;
    fromX: f64 = 0;
    fromY: f64 = 0;
    stuck: bool = false;
    bananas: i32 = 0;
    spills: i32 = 0;
    swings: i32 = 0;
    napIn: f64 = 0;
    constructor(public index: i32) {}
    get ground(): bool { return this.mood == Mood.run || this.mood == Mood.eat || this.mood == Mood.nap; }
    get speed(): f64 {
        if (this.index == MOTHER) return RUN * 0.8;
        if (this.index == SLEEPY) return RUN * 0.88;
        return RUN * (0.94 + <f64>(this.index * 7 % 5) * 0.05);
    }
}

export class Shout {
    age: f64 = 0;
    constructor(public words: string, public x: f64, public y: f64, public warm: bool) {}
}

export class Sim {
    phase: Phase = Phase.ready;
    time: f64 = 0;
    ink: f64 = INK_MAX;
    plants: Array<Plant> = [];
    monkeys: Array<Monkey> = [];
    bananas: Array<Banana> = [];
    vines: Array<Vine> = [];
    shouts: Array<Shout> = [];
    eaten: i32 = 0;
    drawn: i32 = 0;
    parts: i32 = 0;
    best: i32 = 0;
    sprouted: i32 = 0;
    version: i32 = 0;
    private creepIn: f64 = 0;
    private grid: StaticArray<Plant?> = new StaticArray<Plant?>(CELLS);
    private dist: StaticArray<f64> = new StaticArray<f64>(CELLS);
    private done: StaticArray<bool> = new StaticArray<bool>(CELLS);
    private roll: u32;

    constructor(public page: i32 = 0, seed: u32 = 1) {
        this.roll = seed * 2654435761 + 97;
        let map = PAGES[page % PAGE_COUNT];
        for (let i = 0; i < CELLS; i++) {
            let c = map.charCodeAt(i);
            let col = i % COLS;
            let row = i / COLS;
            if (c == 35) this.put(Kind.thicket, col, row);
            else if (c == 120) this.put(Kind.bramble, col, row);
            else if (c == 111) this.put(Kind.snapper, col, row);
            else if (c == 98) this.bananas.push(new Banana((<f64>col + 0.5) * CELL, (<f64>row + 0.5) * CELL));
        }
        // The troop comes down in no fixed order, but never the slow ones first.
        for (let i = 0; i < TROOP; i++) {
            let m = new Monkey(i);
            m.x = this.gate();
            m.timer = 0.3 + <f64>((i * 7 + 5) % TROOP) * 1.3;
            m.napIn = 3 + this.rand() * 4;
            this.monkeys.push(m);
        }
        this.creepIn = 9;
        this.flow();
    }

    rand(): f64 {
        this.roll ^= this.roll << 13;
        this.roll ^= this.roll >> 17;
        this.roll ^= this.roll << 5;
        return <f64>this.roll / 4294967296.0;
    }

    private gate(): f64 { return TREE_X + (this.rand() - 0.5) * 90; }

    private put(kind: Kind, col: i32, row: i32): Plant {
        let p = new Plant(kind, col, row, <u32>(this.rand() * 100000));
        this.plants.push(p);
        this.grid[row * COLS + col] = p;
        this.version++;
        return p;
    }

    plantAt(col: i32, row: i32): Plant? {
        if (col < 0 || row < 0 || col >= COLS || row >= ROWS) return null;
        return this.grid[row * COLS + col];
    }

    private solidAt(x: f64, y: f64): bool {
        let p = this.plantAt(<i32>Math.floor(x / CELL), <i32>Math.floor(y / CELL));
        return p != null && p.solid();
    }

    home(): i32 {
        let n = 0;
        for (let i = 0; i < TROOP; i++) if (this.monkeys[i].mood == Mood.home) n++;
        return n;
    }

    get daylight(): f64 { return Math.max(0, 1 - this.time / DAY); }

    begin(): void {
        if (this.phase == Phase.ready) this.phase = Phase.play;
    }

    private shout(words: string, x: f64, y: f64, warm: bool): void {
        if (this.shouts.length > 7) this.shouts.shift();
        this.shouts.push(new Shout(words, x, y, warm));
    }

    // What the finger does

    // Starts a vine. It holds from the first stroke, so monkeys can ride
    // right behind the finger.
    startVine(x: f64, y: f64): Vine? {
        if (this.phase != Phase.play || this.ink < 6) return null;
        let v = new Vine(++this.drawn, x, y);
        this.vines.push(v);
        return v;
    }

    // False once the pot is dry.
    extend(v: Vine, x: f64, y: f64): bool {
        if (!v.open) return false;
        while (true) {
            let n = v.xs.length - 1;
            let dx = x - v.xs[n];
            let dy = y - v.ys[n];
            let d = Math.hypot(dx, dy);
            if (d < SEG) return true;
            if (this.ink < SEG * VINE_COST) {
                this.finish(v);
                return false;
            }
            this.ink -= SEG * VINE_COST;
            v.xs.push(v.xs[n] + dx / d * SEG);
            v.ys.push(v.ys[n] + dy / d * SEG);
        }
    }

    finish(v: Vine): void {
        if (!v.open) return;
        v.open = false;
        v.age = 0;
        // Drawn from the tree upward with nobody on it: it carries them down.
        let n = v.xs.length - 1;
        if (v.riders == 0 && this.far(v.xs[0], v.ys[0]) + 1 < this.far(v.xs[n], v.ys[n])) {
            v.xs.reverse();
            v.ys.reverse();
        }
    }

    private far(x: f64, y: f64): f64 {
        let c = max(0, min(COLS - 1, <i32>Math.floor(x / CELL)));
        let r = max(0, min(ROWS - 1, <i32>Math.floor(y / CELL)));
        return this.dist[r * COLS + c];
    }

    // A tap shuts a snapper, tickles a full one, parts a thicket or wakes a sleeper.
    tap(x: f64, y: f64): bool {
        if (this.phase != Phase.play) return false;
        for (let i = 0; i < TROOP; i++) {
            let m = this.monkeys[i];
            if (m.mood == Mood.nap && Math.hypot(m.x - x, m.y - y) < 26) {
                m.timer = 0;
                return true;
            }
        }
        let best: Plant? = null;
        let d: f64 = 34;
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.kind == Kind.bramble || (p.kind == Kind.thicket && !p.solid())) continue;
            // Snappers are small and urgent, so they win a near thing.
            let e = Math.hypot(p.x - x, p.y - y) - (p.prey != null ? 10 : 0);
            if (e < d) {
                d = e;
                best = p;
            }
        }
        if (best == null) return false;
        best.hit = 0;
        if (best.kind == Kind.thicket) {
            if (this.ink < PART_COST) return false;
            this.ink -= PART_COST;
            best.parted = PART_TIME;
            this.parts++;
            this.version++;
            this.flow();
            return true;
        }
        let m = best.prey;
        if (m == null) {
            best.shut = SHUT_TIME;
            return true;
        }
        if (++best.tickled >= TICKLES) {
            this.free(best);
            m.mood = Mood.run;
            m.grace = 0.8;
            this.shout("Phew!", m.x, m.y - 24, true);
        }
        return true;
    }

    private free(p: Plant): void {
        p.prey = null;
        p.tickled = 0;
        p.shut = SHUT_TIME;
    }

    // Time

    step(dt: f64): void {
        for (let i = this.shouts.length - 1; i >= 0; i--) {
            this.shouts[i].age += dt;
            if (this.shouts[i].age > 1.1) this.shouts.splice(i, 1);
        }
        for (let i = 0; i < this.bananas.length; i++) this.bananas[i].age += dt;
        for (let i = 0; i < TROOP; i++) this.monkeys[i].age += dt;
        this.stepPlants(dt);
        if (this.phase != Phase.play) return;
        this.time += dt;
        let drawing = false;
        for (let i = this.vines.length - 1; i >= 0; i--) {
            let v = this.vines[i];
            if (v.open) drawing = true;
            else {
                v.age += dt;
                if (v.left <= 0) this.vines.splice(i, 1);
            }
        }
        if (!drawing) this.ink = Math.min(INK_MAX, this.ink + INK_REFILL * dt);
        for (let i = 0; i < TROOP; i++) this.stepMonkey(this.monkeys[i], dt);
        this.creepIn -= dt;
        if (this.creepIn <= 0) {
            this.creepIn = 7.5 - <f64>(this.page % PAGE_COUNT);
            this.creep();
        }
        if (this.home() == TROOP || this.time >= DAY) this.phase = Phase.over;
    }

    private stepPlants(dt: f64): void {
        let changed = false;
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            let was = p.solid();
            p.hit += dt;
            if (p.growth < 3) p.growth = Math.min(3, p.growth + dt * 0.5);
            p.parted = Math.max(0, p.parted - dt);
            if (p.solid() != was) changed = true;
            if (p.kind != Kind.snapper) continue;
            if (p.prey == null && p.shut > 0) p.shut -= dt;
            let to = p.prey != null || p.shut > 0 ? 0.0 : 1.0;
            p.gape += (to - p.gape) * Math.min(1, dt * (to == 0 ? 22 : 5));
        }
        if (changed) {
            this.version++;
            this.flow();
        }
    }

    // The jungle closes in: a sketch first, then a plant, beside its own kind.
    private creep(): void {
        if (this.sprouted >= 8 + this.page * 2) return;
        for (let tries = 0; tries < 30; tries++) {
            let p = this.plants[<i32>(this.rand() * <f64>this.plants.length)];
            if (p.kind == Kind.snapper) continue;
            let k = <i32>(this.rand() * 4);
            let c = p.col + dirCol(k);
            let r = p.row + dirRow(k);
            if (c < 0 || c >= COLS || r < 2 || r > 10 || this.plantAt(c, r) != null) continue;
            let x = (<f64>c + 0.5) * CELL;
            let y = (<f64>r + 0.5) * CELL;
            let busy = false;
            for (let i = 0; i < this.bananas.length; i++) if (Math.hypot(this.bananas[i].x - x, this.bananas[i].y - y) < 20) busy = true;
            if (busy) continue;
            this.put(p.kind, c, r).growth = 0;
            this.sprouted++;
            return;
        }
    }

    // How far each cell is from the tree. A thicket counts as a long detour,
    // so with no way round they crowd up against its thinnest part.
    private flow(): void {
        this.dist.fill(FAR);
        this.done.fill(false);
        this.dist[12 * COLS + 4] = 0;
        while (true) {
            let at = -1;
            let d = FAR;
            for (let i = 0; i < CELLS; i++) {
                if (!this.done[i] && this.dist[i] < d) {
                    d = this.dist[i];
                    at = i;
                }
            }
            if (at < 0) return;
            this.done[at] = true;
            let p = this.grid[at];
            let cost = p != null && p.solid() ? 7.0 : 1.0;
            let col = at % COLS;
            let row = at / COLS;
            for (let k = 0; k < 8; k++) {
                let c = col + dirCol(k);
                let r = row + dirRow(k);
                if (!this.canStep(c, r, col, row)) continue;
                let through = d + cost * (k < 4 ? 1 : Math.SQRT2);
                if (through < this.dist[r * COLS + c]) this.dist[r * COLS + c] = through;
            }
        }
    }

    private canStep(col: i32, row: i32, toCol: i32, toRow: i32): bool {
        if (col < 0 || row < 0 || col >= COLS || row >= ROWS) return false;
        if (toCol < 0 || toRow < 0 || toCol >= COLS || toRow >= ROWS) return false;
        if (col == toCol || row == toRow) return true;
        let a = this.plantAt(col, toRow);
        let b = this.plantAt(toCol, row);
        return !(a != null && a.solid()) && !(b != null && b.solid());
    }

    // The cell a monkey standing here heads for. They never look out for
    // thorns or traps: that is the player's job.
    nextCell(col: i32, row: i32): i32 {
        let best = -1;
        let least = FAR;
        for (let k = 0; k < 8; k++) {
            let c = col + dirCol(k);
            let r = row + dirRow(k);
            if (!this.canStep(col, row, c, r)) continue;
            let p = this.plantAt(c, r);
            let s = this.dist[r * COLS + c] + (p != null && p.solid() ? 7.0 : 1.0) * (k < 4 ? 1 : Math.SQRT2);
            if (s < least - 0.0001) {
                least = s;
                best = r * COLS + c;
            }
        }
        return best;
    }

    private stepMonkey(m: Monkey, dt: f64): void {
        m.grace = Math.max(0, m.grace - dt);
        m.timer -= dt;
        switch (m.mood) {
            case Mood.waiting:
                if (m.timer <= 0) {
                    m.mood = Mood.run;
                    m.y = -14;
                    m.lastVine = -1;
                }
                return;
            case Mood.flung: {
                let t = 1 - Math.max(0, m.timer) / 1.1;
                m.x = m.fromX + (TREE_X - m.fromX) * t;
                m.y = m.fromY + (-24 - m.fromY) * t;
                m.z = Math.sin(t * Math.PI) * 70;
                if (m.timer <= 0) {
                    m.z = 0;
                    m.x = this.gate();
                    m.mood = Mood.waiting;
                    m.timer = 0.5;
                }
                return;
            }
            case Mood.held:
                this.stepHeld(m);
                return;
            case Mood.ride:
                this.stepRide(m, dt);
                return;
            case Mood.home:
                return;
        }
        m.z = Math.max(0, m.z - dt * 90);
        if (this.reachHome(m) || this.catchVine(m, REACH) || this.hurt(m)) return;
        if (m.mood == Mood.eat || m.mood == Mood.nap) {
            if (m.timer <= 0) m.mood = Mood.run;
            return;
        }
        if (m.index == SLEEPY) {
            m.napIn -= dt;
            if (m.napIn <= 0 && m.y > 20) {
                m.napIn = 9 + this.rand() * 4;
                m.mood = Mood.nap;
                m.timer = 3.5;
                return;
            }
        }
        this.pick(m, true);
        if (<i32>m.mood != <i32>Mood.run) return;
        this.walk(m, dt);
    }

    private reachHome(m: Monkey): bool {
        if (Math.hypot(m.x - TREE_X, m.y - TREE_Y) > HOME_R) return false;
        m.mood = Mood.home;
        m.timer = 0;
        m.z = 0;
        m.vine = null;
        this.shout(m.index == MOTHER ? "Both home!" : "Home!", m.x, m.y - 30, true);
        return true;
    }

    // A monkey grabs any vine in reach, and rides from where it caught it.
    private catchVine(m: Monkey, reach: f64): bool {
        for (let i = this.vines.length - 1; i >= 0; i--) {
            let v = this.vines[i];
            if (v.id == m.lastVine || v.length < 18) continue;
            let at = v.nearest(m.x, m.y);
            // Nothing to gain from the last bit of a finished vine.
            if (!v.open && v.length - at < 20) continue;
            if (Math.hypot(v.x(at) - m.x, v.y(at) - m.y) > reach) continue;
            m.vine = v;
            m.at = at;
            m.lastVine = v.id;
            m.mood = Mood.ride;
            m.timer = 0.18;
            m.fromX = m.x;
            m.fromY = m.y;
            v.riders++;
            m.swings++;
            if (v.riders == 1) this.shout("Whee!", m.x, m.y - 26, true);
            else if (v.riders >= 3) this.shout(v.riders.toString() + " on a vine!", m.x, m.y - 26, true);
            return true;
        }
        return false;
    }

    private stepRide(m: Monkey, dt: f64): void {
        let v = m.vine!;
        let to = m.at + RIDE * dt;
        // No pushing past the one in front.
        for (let i = 0; i < TROOP; i++) {
            let o = this.monkeys[i];
            if (o != m && o.mood == Mood.ride && o.vine == v && o.at > m.at) to = Math.min(to, o.at - 13);
        }
        m.at = Math.max(m.at, Math.min(v.length, to));
        let x = v.x(m.at);
        let y = v.y(m.at);
        if (Math.abs(x - m.x) > 0.4) m.facing = x > m.x ? 1 : -1;
        if (m.timer > 0) {
            // The hop up onto the vine.
            let t = 1 - m.timer / 0.18;
            m.x = m.fromX + (x - m.fromX) * t;
            m.y = m.fromY + (y - m.fromY) * t;
            m.z = 16 * t;
        } else {
            m.x = x;
            m.y = y;
            m.z = 16;
        }
        if (this.reachHome(m)) return;
        this.pick(m, false);
        if ((!v.open && m.at >= v.length - 0.5) || v.left <= 0) {
            m.vine = null;
            m.mood = Mood.run;
            m.grace = 0.3;
        }
    }

    private stepHeld(m: Monkey): void {
        let p: Plant? = null;
        for (let i = 0; i < this.plants.length; i++) if (this.plants[i].prey == m) p = this.plants[i];
        if (p == null) {
            m.mood = Mood.run;
            return;
        }
        if (this.catchVine(m, REACH + 4)) {
            this.free(p);
            this.shout("Saved!", m.x, m.y - 26, true);
            return;
        }
        if (m.timer <= 0) {
            this.free(p);
            this.fling(m, "Ptoo!");
        }
    }

    private fling(m: Monkey, words: string): void {
        this.shout(words, m.x, m.y - 22, false);
        m.fromX = m.x;
        m.fromY = m.y;
        m.mood = Mood.flung;
        m.timer = 1.1;
        m.vine = null;
        m.spills++;
    }

    // Thorns send a monkey flying back to the start. Snappers hold on.
    private hurt(m: Monkey): bool {
        if (m.grace > 0) return false;
        let p = this.plantAt(<i32>Math.floor(m.x / CELL), <i32>Math.floor(m.y / CELL));
        if (p != null && p.kind == Kind.bramble && p.growth >= 2 && Math.abs(m.y - p.y) < 15) {
            p.hit = 0;
            this.fling(m, "Eek!");
            return true;
        }
        // Snappers lunge a little way out of their own cell.
        for (let i = 0; i < this.plants.length; i++) {
            let q = this.plants[i];
            if (q.kind != Kind.snapper || q.prey != null || q.shut > 0 || Math.hypot(m.x - q.x, m.y - q.y) > SNAP) continue;
            q.prey = m;
            q.tickled = 0;
            q.hit = 0;
            m.x = q.x;
            m.y = q.y;
            m.mood = Mood.held;
            m.timer = HOLD_TIME;
            this.shout("Snap!", m.x, m.y - 26, false);
            return true;
        }
        return false;
    }

    // Bananas picked up: a runner stops to eat, a rider grabs one in passing.
    private pick(m: Monkey, stop: bool): void {
        for (let i = 0; i < this.bananas.length; i++) {
            let b = this.bananas[i];
            if (Math.hypot(b.x - m.x, b.y - m.y) > 19) continue;
            this.bananas.splice(i, 1);
            this.eaten++;
            m.bananas++;
            this.shout("Yum!", b.x, b.y - 20, true);
            if (stop) {
                m.mood = Mood.eat;
                m.timer = 0.8;
            }
            return;
        }
    }

    private clear(x0: f64, y0: f64, x1: f64, y1: f64): bool {
        let n = <i32>Math.ceil(Math.hypot(x1 - x0, y1 - y0) / 10);
        for (let i = 1; i <= n; i++) {
            let t = <f64>i / <f64>n;
            if (this.solidAt(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)) return false;
        }
        return true;
    }

    private walk(m: Monkey, dt: f64): void {
        let col = max(0, min(COLS - 1, <i32>Math.floor(m.x / CELL)));
        let row = max(0, min(ROWS - 1, <i32>Math.floor(m.y / CELL)));
        let tx = m.x;
        let ty = m.y + 20;
        m.stuck = false;
        if (m.y >= 0) {
            let next = this.nextCell(col, row);
            let c = next % COLS;
            let r = next / COLS;
            let p = this.grid[next];
            tx = (<f64>c + 0.5) * CELL + <f64>(m.index * 5 % 7 - 3) * 3.5;
            ty = (<f64>r + 0.5) * CELL;
            if (p != null && p.solid()) m.stuck = true;
        }
        // Something nicer than the way home: a vine in sight, or bananas.
        let lure = SEE_VINE;
        for (let i = 0; i < this.vines.length; i++) {
            let v = this.vines[i];
            if (v.id == m.lastVine || v.length < 18) continue;
            let at = v.nearest(m.x, m.y);
            if (!v.open && v.length - at < 20) continue;
            let d = Math.hypot(v.x(at) - m.x, v.y(at) - m.y);
            if (d < lure && this.clear(m.x, m.y, v.x(at), v.y(at))) {
                lure = d;
                tx = v.x(at);
                ty = v.y(at);
                m.stuck = false;
            }
        }
        if (lure == SEE_VINE) {
            let nose: f64 = m.index == GREEDY ? 120 : 44;
            for (let i = 0; i < this.bananas.length; i++) {
                let b = this.bananas[i];
                let d = Math.hypot(b.x - m.x, b.y - m.y);
                if (d < nose && this.clear(m.x, m.y, b.x, b.y)) {
                    nose = d;
                    tx = b.x;
                    ty = b.y;
                    m.stuck = false;
                }
            }
        }
        let dx = tx - m.x;
        let dy = ty - m.y;
        let d = Math.max(0.001, Math.hypot(dx, dy));
        let pace = m.stuck ? 0.25 : 1.0;
        let vx = dx / d * m.speed * pace;
        let vy = dy / d * m.speed * pace;
        // A little elbow room.
        for (let i = 0; i < TROOP; i++) {
            let o = this.monkeys[i];
            if (o == m || !o.ground) continue;
            let ex = m.x - o.x;
            let ey = m.y - o.y;
            let e = Math.hypot(ex, ey);
            if (e > 17) continue;
            if (e < 0.1) {
                ex = m.index > o.index ? 1 : -1;
                e = 1;
            }
            vx += ex / e * 34 * (1 - e / 17);
            vy += ey / e * 20 * (1 - e / 17);
        }
        let x = Math.max(9, Math.min(PAGE_W - 9, m.x + vx * dt));
        let y = Math.min(PAGE_H - 9, m.y + vy * dt);
        // Out of a thicket is fine, into one is not.
        if (!this.solidAt(x, m.y) || this.solidAt(m.x, m.y)) m.x = x;
        if (!this.solidAt(m.x, y) || this.solidAt(m.x, m.y)) m.y = y;
        if (Math.abs(vx) > 6) m.facing = vx > 0 ? 1 : -1;
    }
}

function dirCol(k: i32): i32 {
    return k == 0 || k == 4 || k == 5 ? 1 : (k == 1 || k == 6 || k == 7 ? -1 : 0);
}

function dirRow(k: i32): i32 {
    return k == 2 || k == 4 || k == 6 ? 1 : (k == 3 || k == 5 || k == 7 ? -1 : 0);
}
