// The rules of Overgrowth: the page grid, plants, bugs, routes, waves and ink.
// Nothing here draws or reads input, so sim_test.as can play whole waves.
// Distances are in cells, times in seconds.

export const COLS: i32 = 9;
export const ROWS: i32 = 14;
export const CELLS: i32 = COLS * ROWS;
export const WELL_COL: i32 = 4;
export const WELL_ROW: i32 = 12;
export const WAVES: i32 = 3;

export const INK_MAX: f64 = 100;
export const WATER_COST: f64 = 4;
// Growing never takes the well below this, so only bugs can fade the page.
export const INK_KEEP: f64 = 25;
export const RUN_COST: f64 = 3;
export const SURGE_COST: f64 = 5;
export const INK_REFILL: f64 = 60;
const DRINK_RATE: f64 = 4;
const DRINK_TIME: f64 = 1.4;

// Each plant grows only this long in a calm stretch, so waiting is never better
// than playing, and the calm itself needs no clock.
export const CALM_GROWTH: f64 = 20;

const BUG_SPEED: f64 = 1.35;
// The bookworm is slow and strong, and goes straight for the well.
const WORM_SPEED: f64 = 0.62;
const WORM_BITE: f64 = 2.5;
const WORM_DRINK: f64 = 2.6;
const STING_COOLDOWN: f64 = 2.4;
const FAR: f64 = 1e9;

export const enum Kind {
    shrub = 0,
    fern = 1,
    bramble = 2,
    lure = 3,
}

export const enum Phase {
    calm = 0,
    wave = 1,
    faded = 2,
    done = 3,
}

export const enum BugState {
    walk = 0,
    chew = 1,
    lured = 2,
    nibble = 3,
    drink = 4,
    tired = 5,
    leave = 6,
}

// Seconds of growth after watering at which each stage starts. A seedling
// takes about two waves to become a thicket.
const STAGE_AT: StaticArray<f64> = [0, 2.5, 15, 60];

const SHRUB_HP: StaticArray<f64> = [0, 3, 10, 24];
const FERN_HP: StaticArray<f64> = [0, 3, 6, 10];
const BRAMBLE_HP: StaticArray<f64> = [0, 3, 8, 16];
const LURE_HP: StaticArray<f64> = [0, 4, 8, 14];
const FERN_SPEED: StaticArray<f64> = [1, 0.7, 0.48, 0.34];
const LURE_REACH: StaticArray<f64> = [0, 1.6, 2.3, 3.1];

export class Plant {
    stage: i32 = 0;
    grown: f64 = 0;
    hp: f64 = 0;
    watered: bool = false;
    // Growth so far in this calm.
    calmGrown: f64 = 0;
    // Seconds since the last visible change and since the last hit, for drawing.
    changed: f64 = 0;
    hit: f64 = 9;
    // The cell this one ran out from, or -1 for a planted seed.
    from: i32 = -1;
    // A thicket creeps once, and what crept never creeps again.
    crept: bool = false;

    // Kept here for the drawing side: the growth shown and last painted.
    shown: f64 = 0;
    painted: f64 = -1;

    constructor(public kind: Kind, public col: i32, public row: i32, public seed: u32) {}

    get index(): i32 {
        return this.row * COLS + this.col;
    }

    maxHp(): f64 {
        switch (this.kind) {
            case Kind.shrub: return SHRUB_HP[this.stage];
            case Kind.fern: return FERN_HP[this.stage];
            case Kind.bramble: return BRAMBLE_HP[this.stage];
            default: return LURE_HP[this.stage];
        }
    }

    // Grown shrubs and brambles close their cell: bugs go round or chew.
    blocks(): bool {
        return this.stage >= 2 && (this.kind == Kind.shrub || this.kind == Kind.bramble);
    }

    // Growth as one number: 0 a sketch, 1 a sprout, 2 a bush, 3 a thicket.
    get growth(): f64 {
        return <f64>this.stage + (this.stage < 3 ? this.progress() : 0);
    }

    // How far through the current stage, 0 to 1.
    progress(): f64 {
        if (this.stage >= 3) return 1;
        let from = STAGE_AT[this.stage];
        return Math.min(1, (this.grown - from) / (STAGE_AT[this.stage + 1] - from));
    }

    copy(): Plant {
        let p = new Plant(this.kind, this.col, this.row, this.seed);
        p.stage = this.stage;
        p.grown = this.grown;
        p.hp = this.hp;
        p.watered = this.watered;
        p.changed = this.changed;
        p.from = this.from;
        p.crept = this.crept;
        p.shown = this.shown;
        return p;
    }
}

export class Bug {
    col: i32;
    row: i32;
    fromCol: i32;
    fromRow: i32;
    toCol: i32;
    toRow: i32;
    state: BugState = BugState.walk;
    timer: f64 = 0;
    sting: f64 = 0;
    age: f64 = 0;
    heading: f64 = Math.PI / 2;
    moving: bool = true;
    turning: bool = false;
    target: Plant? = null;
    visited: Array<Plant> = [];
    maxEnergy: f64;

    constructor(public x: f64, public y: f64, public energy: f64, public quirk: u32, public worm: bool = false) {
        this.maxEnergy = energy;
        this.col = this.fromCol = this.toCol = <i32>Math.round(x);
        this.row = this.fromRow = this.toRow = <i32>Math.round(y);
    }

    get gone(): bool {
        return (this.state == BugState.tired || this.state == BugState.leave) && this.timer <= 0;
    }
}

// Something that just happened at a place, for the drawing side to show.
export class Puff {
    age: f64 = 0;
    // 0 sting, 1 bite, 2 tired, 3 water, 4 sip, 5 surge
    constructor(public type: i32, public x: f64, public y: f64) {}
}

export class Sim {
    phase: Phase = Phase.calm;
    wave: i32 = 0;
    ink: f64 = INK_MAX;
    plants: Array<Plant> = [];
    bugs: Array<Bug> = [];
    puffs: Array<Puff> = [];
    turnedBack: i32 = 0;
    drank: i32 = 0;
    // Plants the jungle has put out by itself on this page.
    spread: i32 = 0;

    // Goes up on every visible change to the plants.
    version: i32 = 0;

    // Resistance left between each cell and the well.
    dist: StaticArray<f64> = new StaticArray<f64>(CELLS);
    // The same for a bookworm, which counts steps and not leaves.
    private wormDist: StaticArray<f64> = new StaticArray<f64>(CELLS);
    private flat: StaticArray<f64> = new StaticArray<f64>(CELLS).fill(1);
    private edge: StaticArray<i32> = new StaticArray<i32>(CELLS);
    private grid: StaticArray<Plant?> = new StaticArray<Plant?>(CELLS);
    private cost: StaticArray<f64> = new StaticArray<f64>(CELLS);
    private done: StaticArray<bool> = new StaticArray<bool>(CELLS);
    private routeAge: f64 = 0;

    private toSpawn: i32 = 0;
    private spawned: i32 = 0;
    private spawnIn: f64 = 0;

    private saved: Array<Plant> = [];
    private savedInk: f64 = INK_MAX;

    private rng: u32;

    constructor(seed: u32 = 7) {
        this.rng = seed * 2654435761 + 1;
        this.route();
    }

    private rand(): f64 {
        let r = this.rng;
        r ^= r << 13;
        r ^= r >>> 17;
        r ^= r << 5;
        this.rng = r;
        return <f64>(r >>> 8) / 16777216.0;
    }

    // Planting, watering, pruning

    plantAt(col: i32, row: i32): Plant? {
        if (col < 0 || row < 0 || col >= COLS || row >= ROWS) return null;
        return this.grid[row * COLS + col];
    }

    canPlant(col: i32, row: i32): bool {
        // The top row is where bugs come in, and the well needs open ground.
        if (col < 0 || row < 1 || col >= COLS || row >= ROWS) return false;
        if (abs(col - WELL_COL) <= 1 && abs(row - WELL_ROW) <= 1) return false;
        for (let i = 0; i < this.entries(); i++) {
            if (this.entryCol(i) == col && this.entryRow(i) == row) return false;
        }
        return this.plantAt(col, row) == null;
    }

    plant(kind: Kind, col: i32, row: i32): Plant? {
        if (this.phase > Phase.wave || !this.canPlant(col, row)) return null;
        let p = new Plant(kind, col, row, <u32>(this.rand() * 1000000));
        this.plants.push(p);
        this.grid[p.index] = p;
        this.version++;
        return p;
    }

    water(p: Plant): bool {
        if (this.phase > Phase.wave || p.watered || this.ink < INK_KEEP + WATER_COST) return false;
        this.ink -= WATER_COST;
        p.watered = true;
        p.changed = 0;
        this.puffs.push(new Puff(3, p.col, p.row));
        this.version++;
        return true;
    }

    // Grows a plant on into the open cell beside it. Flowers do not run.
    run(from: Plant, col: i32, row: i32): Plant? {
        if (this.phase > Phase.wave || from.kind == Kind.lure || !from.watered || this.ink < INK_KEEP + RUN_COST) return null;
        if (max(abs(from.col - col), abs(from.row - row)) != 1) return null;
        let p = this.plant(from.kind, col, row);
        if (p == null) return null;
        this.ink -= RUN_COST;
        p.watered = true;
        p.from = from.index;
        return p;
    }

    // Ink poured on a growing plant while bugs are about: one stage at once.
    surge(p: Plant): bool {
        if (this.phase != Phase.wave || !p.watered || p.stage >= 3 || this.ink < INK_KEEP + SURGE_COST) return false;
        this.ink -= SURGE_COST;
        p.grown = STAGE_AT[p.stage + 1];
        this.puffs.push(new Puff(5, p.col, p.row));
        this.riseTo(p, p.stage + 1);
        this.version++;
        this.route();
        return true;
    }

    private riseTo(p: Plant, stage: i32): void {
        p.stage = stage;
        p.hp = p.maxHp();
        p.changed = 0;
        if (stage == 3) this.creep(p);
    }

    // A new thicket reaches into the gap beside it with the most neighbours.
    private creep(p: Plant): void {
        if (p.crept || p.kind == Kind.lure) return;
        p.crept = true;
        let best = -1;
        let most = -1.0;
        for (let k = 0; k < 4; k++) {
            let c = p.col + dirCol(k);
            let r = p.row + dirRow(k);
            if (!this.canPlant(c, r)) continue;
            let near = this.rand();
            for (let j = 0; j < 4; j++) if (this.plantAt(c + dirCol(j), r + dirRow(j)) != null) near += 1;
            if (near > most) {
                most = near;
                best = k;
            }
        }
        if (best < 0) return;
        let q = this.plant(p.kind, p.col + dirCol(best), p.row + dirRow(best));
        if (q == null) return;
        q.watered = true;
        q.crept = true;
        q.from = p.index;
        this.spread++;
    }

    prune(p: Plant): void {
        let i = this.plants.indexOf(p);
        if (i < 0) return;
        this.plants.splice(i, 1);
        this.grid[p.index] = null;
        this.version++;
        this.route();
    }

    // Waves

    // How many gaps in the page edge this wave uses.
    entries(): i32 {
        return this.wave + 1;
    }

    entryCol(i: i32): i32 {
        if (this.wave == 0) return 4;
        if (this.wave == 1) return i == 0 ? 1 : 7;
        return i == 0 ? 4 : (i == 1 ? 0 : 8);
    }

    entryRow(i: i32): i32 {
        return this.wave == 2 && i > 0 ? 3 : 0;
    }

    waveSize(): i32 {
        return this.wave == 0 ? 8 : (this.wave == 1 ? 14 : 22);
    }

    worms(): i32 {
        return this.wave == 0 ? 0 : (this.wave == 1 ? 1 : 3);
    }

    private isWorm(i: i32): bool {
        if (this.wave == 1) return i == 5;
        return this.wave == 2 && (i == 4 || i == 11 || i == 17);
    }

    // Seconds of wandering before a silverfish tires. A clear page takes about
    // eight to cross, so the maze has to add the rest.
    // Whether the thinnest route is short enough to walk before tiring.
    shortWalk(): bool {
        for (let e = 0; e < this.entries(); e++) {
            if (this.dist[this.entryRow(e) * COLS + this.entryCol(e)] / BUG_SPEED < this.stamina()) return true;
        }
        return false;
    }

    private stamina(): f64 {
        return this.wave == 0 ? 10 : (this.wave == 1 ? 14 : 20);
    }

    startWave(): void {
        if (this.phase != Phase.calm) return;
        this.saved = [];
        for (let i = 0; i < this.plants.length; i++) this.saved.push(this.plants[i].copy());
        this.savedInk = this.ink;
        this.phase = Phase.wave;
        this.toSpawn = this.waveSize();
        this.spawned = 0;
        this.spawnIn = 0.3;
        this.turnedBack = 0;
        this.drank = 0;
        this.route();
    }

    // Back to the calm before this wave, with the plants as they stood and a
    // fresh stretch of growth, so a retry is always a little kinder.
    retry(): void {
        if (this.phase != Phase.faded) return;
        this.plants = this.saved;
        this.saved = [];
        this.grid.fill(null);
        for (let i = 0; i < this.plants.length; i++) this.grid[this.plants[i].index] = this.plants[i];
        this.ink = Math.max(this.savedInk, INK_REFILL);
        this.calm();
    }

    // Keep the page as it is and go on to the next wave.
    carryOn(): void {
        if (this.phase == Phase.faded) this.endWave();
    }

    private endWave(): void {
        if (this.wave + 1 >= WAVES) {
            this.bugs = [];
            this.phase = Phase.done;
            this.version++;
            return;
        }
        this.wave++;
        this.ink = Math.min(INK_MAX, this.ink + INK_REFILL);
        // A new gap in the edge clears whatever grew over it.
        for (let i = 0; i < this.entries(); i++) {
            let p = this.plantAt(this.entryCol(i), this.entryRow(i));
            if (p != null) this.prune(p);
        }
        this.calm();
    }

    private calm(): void {
        this.phase = Phase.calm;
        for (let i = 0; i < this.plants.length; i++) this.plants[i].calmGrown = 0;
        this.bugs = [];
        this.toSpawn = 0;
        this.spawned = 0;
        this.version++;
        this.route();
    }

    // How far the calm's growth has come, 0 to 1, by its slowest plant.
    settled(): f64 {
        let least = CALM_GROWTH;
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.watered && p.stage < 3) least = Math.min(least, p.calmGrown);
        }
        return least / CALM_GROWTH;
    }

    bugsLeft(): i32 {
        let n = this.toSpawn - this.spawned;
        for (let i = 0; i < this.bugs.length; i++) {
            if (this.bugs[i].state < BugState.tired) n++;
        }
        return n;
    }

    // Routes

    private enterCost(p: Plant?): f64 {
        if (p == null || p.stage == 0) return 1;
        switch (p.kind) {
            case Kind.shrub: return p.stage == 1 ? 1.8 : 4 + p.hp;
            case Kind.fern: return 1 / FERN_SPEED[p.stage];
            case Kind.bramble: return p.stage == 1 ? 3 : 5 + p.hp;
            default: return 1.2;
        }
    }

    // Spread outwards from the well, always over the least resistance.
    route(): void {
        this.routeAge = 0;
        for (let i = 0; i < CELLS; i++) {
            this.cost[i] = this.enterCost(this.grid[i]);
        }
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.kind != Kind.bramble || p.stage == 0) continue;
            for (let r = max(0, p.row - 1); r <= min(ROWS - 1, p.row + 1); r++) {
                for (let c = max(0, p.col - 1); c <= min(COLS - 1, p.col + 1); c++) {
                    this.cost[r * COLS + c] += 0.5 * <f64>p.stage;
                }
            }
        }
        this.flow(this.cost, this.dist);
        this.flow(this.flat, this.wormDist);
    }

    private flow(cost: StaticArray<f64>, dist: StaticArray<f64>): void {
        dist.fill(FAR);
        this.done.fill(false);
        dist[WELL_ROW * COLS + WELL_COL] = 0;
        // Only the open edge is searched, not the whole page.
        let edge = this.edge;
        edge[0] = WELL_ROW * COLS + WELL_COL;
        let open = 1;
        while (open > 0) {
            let at = 0;
            for (let i = 1; i < open; i++) if (dist[edge[i]] < dist[edge[at]]) at = i;
            let best = edge[at];
            let d = dist[best];
            edge[at] = edge[--open];
            this.done[best] = true;
            let col = best % COLS;
            let row = best / COLS;
            for (let k = 0; k < 8; k++) {
                let c = col + dirCol(k);
                let r = row + dirRow(k);
                if (!this.canStep(c, r, col, row)) continue;
                let next = r * COLS + c;
                if (this.done[next]) continue;
                let through = d + cost[best] * (k < 4 ? 1 : Math.SQRT2);
                if (through >= dist[next]) continue;
                if (dist[next] == FAR) edge[open++] = next;
                dist[next] = through;
            }
        }
    }

    private blocked(col: i32, row: i32): bool {
        let p = this.plantAt(col, row);
        return p != null && p.blocks();
    }

    // Bugs cannot slip diagonally past the corner of a grown bed.
    private canStep(col: i32, row: i32, toCol: i32, toRow: i32): bool {
        if (col < 0 || row < 0 || col >= COLS || row >= ROWS) return false;
        if (toCol < 0 || toRow < 0 || toCol >= COLS || toRow >= ROWS) return false;
        if (col == toCol || row == toRow) return true;
        return !this.blocked(col, toRow) && !this.blocked(toCol, row);
    }

    // The cell the thinnest route enters next. `quirk` gives each bug its own
    // small taste, so a crowd wanders instead of marching in line.
    nextCell(col: i32, row: i32, quirk: u32, worm: bool = false): i32 {
        let dist = worm ? this.wormDist : this.dist;
        let cost = worm ? this.flat : this.cost;
        let here = dist[row * COLS + col];
        let best = -1;
        let score = FAR;
        for (let k = 0; k < 8; k++) {
            let c = col + dirCol(k);
            let r = row + dirRow(k);
            if (!this.canStep(col, row, c, r)) continue;
            let at = r * COLS + c;
            // Only ever downhill, so no taste can send a bug in circles.
            if (dist[at] >= here) continue;
            let taste: f64 = quirk == 0 ? 0 : <f64>((quirk * 31 + <u32>at * 2654435761) >>> 24) / 255 * 0.9;
            let s = dist[at] + cost[at] * (k < 4 ? 1 : Math.SQRT2) + taste;
            if (s < score) {
                score = s;
                best = at;
            }
        }
        return best;
    }

    // Time

    step(dt: f64): void {
        for (let i = this.puffs.length - 1; i >= 0; i--) {
            this.puffs[i].age += dt;
            if (this.puffs[i].age > 1) this.puffs.splice(i, 1);
        }
        for (let i = 0; i < this.plants.length; i++) {
            this.plants[i].changed += dt;
            this.plants[i].hit += dt;
        }
        if (this.phase == Phase.calm) {
            this.grow(dt);
            return;
        }
        if (this.phase == Phase.wave) this.grow(dt);
        if (this.phase == Phase.wave || this.phase == Phase.faded) this.stepWave(dt);
    }

    private grow(dt: f64): void {
        let calm = this.phase == Phase.calm;
        let stepped = false;
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (!p.watered) continue;
            if (calm) {
                if (p.calmGrown >= CALM_GROWTH) continue;
                p.calmGrown = Math.min(CALM_GROWTH, p.calmGrown + dt);
            }
            if (p.stage < 3) {
                p.grown += dt;
                if (p.grown >= STAGE_AT[p.stage + 1]) {
                    this.riseTo(p, p.stage + 1);
                    stepped = true;
                }
            }
            p.hp = Math.min(p.maxHp(), p.hp + dt * 0.15);
        }
        if (stepped) {
            this.version++;
            this.route();
        }
    }

    private stepWave(dt: f64): void {
        // Chewing thins a bed without changing its stage, so look again often.
        this.routeAge += dt;
        if (this.routeAge > 0.5) this.route();

        if (this.phase == Phase.wave && this.spawned < this.toSpawn) {
            this.spawnIn -= dt;
            if (this.spawnIn <= 0) this.spawn();
        }
        for (let i = this.bugs.length - 1; i >= 0; i--) {
            this.stepBug(this.bugs[i], dt);
            if (this.bugs[i].gone) this.bugs.splice(i, 1);
        }
        if (this.phase != Phase.wave) return;
        this.stings();
        if (this.ink <= 0) {
            this.ink = 0;
            this.phase = Phase.faded;
            for (let i = 0; i < this.bugs.length; i++) {
                let b = this.bugs[i];
                if (b.state < BugState.tired) this.retire(b, BugState.leave);
            }
        } else if (this.spawned >= this.toSpawn && this.bugs.length == 0) {
            this.endWave();
        }
    }

    private spawn(): void {
        let e = this.spawned % this.entries();
        let worm = this.isWorm(this.spawned);
        let energy = (worm ? 23 + <f64>this.wave * 3 : this.stamina()) * (0.88 + this.rand() * 0.24);
        let b = new Bug(this.entryCol(e), this.entryRow(e), energy, 1 + <u32>(this.rand() * 1000000), worm);
        this.bugs.push(b);
        this.spawned++;
        this.spawnIn = 0.9 + this.rand() * 0.7;
    }

    private retire(b: Bug, state: BugState): void {
        b.state = state;
        b.timer = 1.2;
        b.moving = false;
        b.target = null;
        if (state == BugState.tired) {
            this.turnedBack++;
            this.puffs.push(new Puff(2, b.x, b.y));
        }
    }

    private stepBug(b: Bug, dt: f64): void {
        b.age += dt;
        b.sting = Math.max(0, b.sting - dt);
        if (b.state >= BugState.tired) {
            b.timer -= dt;
            return;
        }
        if (b.state == BugState.drink) {
            b.timer -= dt;
            this.ink = Math.max(0, this.ink - DRINK_RATE * dt);
            if (b.timer <= 0) this.retire(b, BugState.leave);
            return;
        }
        b.energy -= dt;
        if (b.energy <= 0) {
            this.retire(b, BugState.tired);
            return;
        }
        if (b.state == BugState.nibble) {
            b.timer -= dt;
            let p = b.target;
            if (p == null || !this.alive(p) || b.timer <= 0) {
                b.target = null;
                b.state = BugState.walk;
                return;
            }
            this.bite(p, dt * 0.6);
            return;
        }

        let to = this.plantAt(b.toCol, b.toRow);
        let arrived = b.col == b.toCol && b.row == b.toRow;
        if (!arrived && to != null && to.blocks()) {
            // In front of a closed bed. Another way may have opened meanwhile.
            let next = this.nextCell(b.col, b.row, b.quirk, b.worm);
            if (next >= 0 && next != b.toRow * COLS + b.toCol) {
                b.toCol = next % COLS;
                b.toRow = next / COLS;
            } else {
                b.state = BugState.chew;
                b.moving = false;
                b.heading = Math.atan2(<f64>(b.toRow - b.row), <f64>(b.toCol - b.col));
                this.bite(to, b.worm ? dt * WORM_BITE : dt);
                return;
            }
        }
        if (b.state == BugState.chew) b.state = BugState.walk;
        this.walk(b, dt);
    }

    private walk(b: Bug, dt: f64): void {
        b.moving = true;
        let speed = b.worm ? WORM_SPEED : BUG_SPEED;
        let under = this.plantAt(<i32>Math.round(b.x), <i32>Math.round(b.y));
        if (under != null) {
            if (under.kind == Kind.fern) speed *= FERN_SPEED[under.stage];
            else if (under.stage == 1) speed *= 0.85;
        }
        if (b.turning) speed *= 1.5;

        let dx = <f64>b.toCol - b.x;
        let dy = <f64>b.toRow - b.y;
        let left = Math.sqrt(dx * dx + dy * dy);
        let go = speed * dt;
        if (left > go) {
            b.x += dx / left * go;
            b.y += dy / left * go;
            b.heading = Math.atan2(dy, dx);
            return;
        }
        b.x = b.toCol;
        b.y = b.toRow;
        b.fromCol = b.col;
        b.fromRow = b.row;
        b.col = b.toCol;
        b.row = b.toRow;
        b.turning = false;
        this.choose(b);
    }

    // At the middle of a cell: drink, follow a flower, or take the next step.
    private choose(b: Bug): void {
        if (abs(b.col - WELL_COL) <= 1 && abs(b.row - WELL_ROW) <= 1) {
            b.state = BugState.drink;
            b.timer = b.worm ? WORM_DRINK : DRINK_TIME;
            b.moving = false;
            b.heading = Math.atan2(<f64>(WELL_ROW - b.row), <f64>(WELL_COL - b.col));
            this.drank++;
            this.puffs.push(new Puff(4, b.x, b.y));
            return;
        }
        if (b.state == BugState.walk && !b.worm) this.smell(b);
        let flower = b.target;
        if (b.state == BugState.lured && flower != null) {
            if (b.col == flower.col && b.row == flower.row) {
                b.state = BugState.nibble;
                b.timer = 2 + <f64>flower.stage;
                b.moving = false;
                return;
            }
            let next = this.towards(b, flower);
            if (this.alive(flower) && next >= 0) {
                b.toCol = next % COLS;
                b.toRow = next / COLS;
                return;
            }
            b.target = null;
            b.state = BugState.walk;
        }
        let next = this.nextCell(b.col, b.row, b.quirk, b.worm);
        if (next < 0) next = this.nextCell(b.col, b.row, 0, b.worm);
        if (next >= 0) {
            b.toCol = next % COLS;
            b.toRow = next / COLS;
        }
    }

    // A flower in reach pulls each bug aside once.
    private smell(b: Bug): void {
        let near = FAR;
        let found: Plant? = null;
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.kind != Kind.lure || p.stage == 0 || b.visited.includes(p)) continue;
            let d = Math.hypot(<f64>p.col - b.x, <f64>p.row - b.y);
            if (d <= LURE_REACH[p.stage] && d < near) {
                near = d;
                found = p;
            }
        }
        if (found != null) {
            b.visited.push(found);
            b.target = found;
            b.state = BugState.lured;
        }
    }

    // One open step closer to a flower, or -1 when a bed is in the way.
    private towards(b: Bug, p: Plant): i32 {
        let best = -1;
        let near = Math.hypot(<f64>(p.col - b.col), <f64>(p.row - b.row));
        for (let k = 0; k < 8; k++) {
            let c = b.col + dirCol(k);
            let r = b.row + dirRow(k);
            if (!this.canStep(b.col, b.row, c, r) || this.blocked(c, r)) continue;
            let d = Math.hypot(<f64>(p.col - c), <f64>(p.row - r));
            if (d < near) {
                near = d;
                best = r * COLS + c;
            }
        }
        return best;
    }

    private alive(p: Plant): bool {
        return this.grid[p.index] == p;
    }

    private bite(p: Plant, amount: f64): void {
        if (p.hit > 0.35) {
            p.hit = 0;
            this.puffs.push(new Puff(1, p.col, p.row));
        }
        p.hp -= amount;
        if (p.hp > 0) return;
        // Eaten back a stage, never straight to nothing.
        if (p.stage <= 1) {
            this.prune(p);
            return;
        }
        p.stage--;
        p.grown = STAGE_AT[p.stage];
        p.hp = p.maxHp();
        p.changed = 0;
        this.version++;
        this.route();
    }

    // Brambles prick whatever passes their edge, and it runs back a step.
    private stings(): void {
        for (let i = 0; i < this.plants.length; i++) {
            let p = this.plants[i];
            if (p.kind != Kind.bramble || p.stage == 0) continue;
            for (let j = 0; j < this.bugs.length; j++) {
                let b = this.bugs[j];
                if (b.sting > 0 || b.state >= BugState.drink) continue;
                if (Math.hypot(<f64>p.col - b.x, <f64>p.row - b.y) > 1.45) continue;
                b.sting = STING_COOLDOWN;
                b.energy -= 1 + <f64>p.stage;
                p.hit = 0;
                this.puffs.push(new Puff(0, b.x, b.y));
                // A bookworm feels it and carries on.
                if (b.worm || b.state == BugState.nibble) continue;
                b.state = BugState.walk;
                b.target = null;
                if (b.col != b.toCol || b.row != b.toRow) {
                    b.toCol = b.col;
                    b.toRow = b.row;
                } else if (!this.blocked(b.fromCol, b.fromRow)) {
                    b.toCol = b.fromCol;
                    b.toRow = b.fromRow;
                }
                b.turning = true;
            }
        }
    }
}

function dirCol(k: i32): i32 {
    switch (k) {
        case 0: case 4: case 5: return 1;
        case 1: case 6: case 7: return -1;
        default: return 0;
    }
}

function dirRow(k: i32): i32 {
    switch (k) {
        case 2: case 4: case 6: return 1;
        case 3: case 5: case 7: return -1;
        default: return 0;
    }
}
