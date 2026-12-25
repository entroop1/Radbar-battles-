// Overgrowth: draws the page, reads one finger, and runs the rules in sim.as.
import { Canvas } from "rive/canvas";
import { Color } from "rive/color";
import { PointerEvent } from "rive/events";
import { Context, Layout } from "rive/host";
import { Image, ImageFilter, ImageSampler, ImageWrap } from "rive/image";
import { Mat2D } from "rive/mat2d";
import { BlendMode, Gradient, GradientStop, Paint, PaintStyle, StrokeCap, StrokeJoin } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Font, Text, TextRunStyle } from "rive/text";
import { Flora, INK, VIOLET } from "./flora";
import { box, circle, ellipse, leaf, line, Rand, Rect, v } from "./shapes";
import {
    Bug, BugState, CELLS, COLS, INK_KEEP, INK_MAX, Kind, Phase, Plant, ROWS, RUN_COST, Sim, SURGE_COST, WATER_COST, WAVES, WELL_COL, WELL_ROW
} from "./sim";

const CELL: f64 = 40;
const PAGE_W: f64 = CELL * COLS;
const PAGE_H: f64 = CELL * ROWS;
const STEP: f64 = 1.0 / 30.0;
const TAP_SLOP: f64 = 10;
// The page never needs more pixels than this, however dense the screen.
const PIXEL_BUDGET: f64 = 2600000;

const DESK: Color = 0xFFE6D6B4;
const PAPER: Color = 0xFFF8F0DB;
const TEAL: Color = 0xFF14807F;
const TEAL_DEEP: Color = 0xFF0B4F57;

const NAMES: StaticArray<string> = ["Shrub", "Fern", "Bramble", "Lure"];
const JOBS: StaticArray<string> = ["blocks", "slows", "stings", "tempts"];

// One line of text that is only laid out again when its words change.
class Label {
    private text: Text = new Text();
    private words: string = "";
    private style: TextRunStyle;
    private wide: f64 = 0;
    private tall: f64 = 0;

    constructor(font: Font, size: f32, color: Color) {
        this.style = new TextRunStyle(font);
        this.style.size = size;
        let ink = new Paint();
        ink.color = color;
        this.style.paint = ink;
    }

    // `align` is 0 for left, 0.5 for centred and 1 for right, around x.
    // The text shrinks when it is wider than `room`.
    draw(r: Renderer, words: string, x: f64, y: f64, align: f64, room: f64 = 0): void {
        if (words != this.words) {
            this.words = words;
            this.text.clear();
            this.text.append(words, this.style);
            let b = this.text.bounds();
            this.wide = b.v1.x - b.v0.x;
            this.tall = b.v1.y - b.v0.y;
        }
        let fit = room > 0 && this.wide > room ? room / this.wide : 1;
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(<f32>fit, <f32>fit,
            <f32>(x - this.wide * fit * align), <f32>(y - this.tall * fit / 2)));
        this.text.draw(r);
        r.restore();
    }
}

export class Game extends Layout {
    context: Context? = null;
    sim: Sim = new Sim(<u32>(Math.random() * 100000));
    // One for the painted page, one for what moves and one for the tray, as a
    // batch of leaves must not change once it is drawn in a frame.
    flora: Flora = new Flora();
    moving: Flora = new Flora();
    potted: Flora = new Flora();
    leaves: Image? = null;
    clock: f64 = 0;
    owed: f64 = 0;
    calmMotion: bool = false;

    // Screen layout
    w: f64 = 390;
    h: f64 = 844;
    density: f64 = 1;
    wide: bool = false;
    px: f64 = 0;
    py: f64 = 0;
    zoom: f64 = 1;
    cards: Array<Rect> = [new Rect(), new Rect(), new Rect(), new Rect()];
    inkBar: Rect = new Rect();
    go: Rect = new Rect();
    motion: Rect = new Rect();
    first: Rect = new Rect();
    second: Rect = new Rect();
    panel: Rect = new Rect();
    snip: Rect = new Rect();
    hintX: f64 = 0;
    hintY: f64 = 0;
    hintRoom: f64 = 0;

    // The finger
    finger: f64 = -1;
    downX: f64 = 0;
    downY: f64 = 0;
    lastX: f64 = 0;
    lastY: f64 = 0;
    dragging: bool = false;
    onPage: bool = false;
    // A drag that starts on a living plant grows it onward, from here.
    tip: Plant? = null;
    surged: Array<i32> = [];

    picked: i32 = 0;
    selected: Plant? = null;
    note: string = "";
    noteAge: f64 = 9;
    shownInk: f64 = INK_MAX;

    // The settled page is painted once into a canvas and reused.
    page: Canvas? = null;
    pixels: f64 = 1;
    painted: u32 = 0;
    sampler: ImageSampler = ImageSampler(ImageWrap.clamp, ImageWrap.clamp, ImageFilter.bilinear);

    fill: Paint = new Paint();
    soft: Paint = new Paint();
    pool: Paint = new Paint();
    pen: Paint = new Paint()
        ..style = PaintStyle.stroke
        ..join = StrokeJoin.round
        ..cap = StrokeCap.round;

    sheet: Path = new Path();
    fibres: Path = new Path();
    marks: Path = new Path();
    washes: Path = new Path();
    dot: Path = new Path();
    drop: Path = new Path();
    spark: Path = new Path();
    well: Path = new Path();
    glint: Path = new Path();
    bugBody: Path = new Path();
    bugBands: Path = new Path();
    bugFeelers: Path = new Path();
    bugTail: Path = new Path();
    route: Path = new Path();
    routeFor: i32 = -1;
    cardPaths: Array<Path> = [];
    goPath: Path = new Path();
    barPath: Path = new Path();
    barLevel: Path = new Path();
    growLevel: Path = new Path();
    panelPath: Path = new Path();
    firstPath: Path = new Path();
    secondPath: Path = new Path();
    snipPath: Path = new Path();
    whole: Path = new Path();

    // Text
    title: Label? = null;
    hint: Label? = null;
    names: Array<Label> = [];
    jobs: Array<Label> = [];
    goText: Label? = null;
    inkText: Label? = null;
    motionText: Label? = null;
    snipText: Label? = null;
    headText: Label? = null;
    bodyText: Label? = null;
    firstText: Label? = null;
    secondText: Label? = null;

    override init(context: Context): bool {
        this.context = context;
        this.leaves = context.image("Leaves");
        let font = context.font("Lora");
        if (font == null) {
            context.log("Overgrowth needs fonts/Lora.ttf");
            return false;
        }
        this.title = new Label(font, 21, INK);
        this.hint = new Label(font, 15, 0xFF5B5568);
        for (let i = 0; i < 4; i++) {
            this.names.push(new Label(font, 15, INK));
            this.jobs.push(new Label(font, 12, 0xFF5B5568));
        }
        this.goText = new Label(font, 17, PAPER);
        this.inkText = new Label(font, 14, INK);
        this.motionText = new Label(font, 13, 0xFF5B5568);
        this.snipText = new Label(font, 16, PAPER);
        this.headText = new Label(font, 25, INK);
        this.bodyText = new Label(font, 15, 0xFF5B5568);
        this.firstText = new Label(font, 17, PAPER);
        this.secondText = new Label(font, 16, INK);
        this.shapes();
        this.arrange();
        return true;
    }

    override resize(width: f64, height: f64, scale: f64): void {
        if (width < 1 || height < 1) return;
        this.w = width;
        this.h = height;
        this.density = scale;
        this.arrange();
        this.painted = 0;
    }

    // Shapes that never change

    private shapes(): void {
        let q = new Rand(11);
        // A torn sheet: short uneven steps all the way round.
        let edge = 7.0;
        this.sheet.moveTo(v(0, 0));
        for (let x = edge; x < PAGE_W; x += edge) this.sheet.lineTo(v(x, q.between(-2.2, 1.2)));
        for (let y = 0.0; y < PAGE_H; y += edge) this.sheet.lineTo(v(PAGE_W + q.between(-1.2, 2.2), y));
        for (let x = PAGE_W; x > 0; x -= edge) this.sheet.lineTo(v(x, PAGE_H + q.between(-1.2, 2.2)));
        for (let y = PAGE_H; y > edge; y -= edge) this.sheet.lineTo(v(q.between(-2.2, 1.2), y));
        this.sheet.close();

        for (let i = 0; i < 150; i++) {
            let x = q.between(6, PAGE_W - 12);
            let y = q.between(6, PAGE_H - 6);
            let t = q.between(0, 6.28);
            line(this.fibres, x, y, x + Math.cos(t) * 5, y + Math.sin(t) * 5);
        }
        for (let i = 0; i < 7; i++) {
            ellipse(this.washes, q.between(40, PAGE_W - 40), q.between(60, PAGE_H - 60), q.between(40, 80), q.between(30, 60));
        }
        circle(this.dot, 0, 0, 1);
        leaf(this.drop, 0, -1.4, Math.PI / 2, 2.6, 0.95);
        for (let i = 0; i < 6; i++) {
            let t = <f64>i / 6 * Math.PI * 2;
            line(this.spark, Math.cos(t) * 0.55, Math.sin(t) * 0.55, Math.cos(t), Math.sin(t));
        }

        // The well: a wobbly round pool, 1 unit across its radius.
        let n = 14;
        for (let i = 0; i <= n; i++) {
            let t = <f64>i / n * Math.PI * 2;
            let r = 1 + Math.sin(t * 3 + 1) * 0.045 + Math.sin(t * 5) * 0.03;
            let u = t - Math.PI / n;
            let m = (1 + Math.sin(u * 3 + 1) * 0.045 + Math.sin(u * 5) * 0.03) * 1.025;
            if (i == 0) this.well.moveTo(v(Math.cos(t) * r, Math.sin(t) * r * 0.86));
            else this.well.quadTo(v(Math.cos(u) * m, Math.sin(u) * m * 0.86), v(Math.cos(t) * r, Math.sin(t) * r * 0.86));
        }
        this.well.close();
        this.glint.moveTo(v(-0.68, -0.2));
        this.glint.quadTo(v(-0.5, -0.55), v(-0.08, -0.62));
        this.pool.gradient = Gradient.radial(v(-0.2, -0.25), 1.25, [
            GradientStop(0, 0xFF2FB3A8),
            GradientStop(0.55, TEAL),
            GradientStop(1, TEAL_DEEP),
        ]);

        // A silverfish seen from above, its head along +x.
        this.bugBody.moveTo(v(10, 0));
        this.bugBody.cubicTo(v(10, 4.5), v(4, 5.4), v(0, 4.8));
        this.bugBody.cubicTo(v(-6, 3.8), v(-10, 1.6), v(-13, 0));
        this.bugBody.cubicTo(v(-10, -1.6), v(-6, -3.8), v(0, -4.8));
        this.bugBody.cubicTo(v(4, -5.4), v(10, -4.5), v(10, 0));
        this.bugBody.close();
        for (let i = 0; i < 4; i++) {
            let x = 4.0 - <f64>i * 3.4;
            let y = 4.4 - <f64>i * 0.8;
            this.bugBands.moveTo(v(x, -y));
            this.bugBands.quadTo(v(x - 1.8, 0), v(x, y));
        }
        for (let s = -1.0; s <= 1; s += 2) {
            this.bugFeelers.moveTo(v(9, 1.6 * s));
            this.bugFeelers.quadTo(v(14, 2.5 * s), v(16.5, 6.5 * s));
            this.bugTail.moveTo(v(-11, 0.6 * s));
            this.bugTail.quadTo(v(-15, 1.5 * s), v(-18.5, 5.5 * s));
        }
        this.bugTail.moveTo(v(-12, 0));
        this.bugTail.lineTo(v(-20, 0));
    }

    // Where everything sits: a phone upright, or anything wide.
    private arrange(): void {
        let w = this.w;
        let h = this.h;
        this.wide = w > h;
        let pad = 14.0;
        if (!this.wide) {
            let trayH = 160.0;
            let topH = 70.0;
            let room = h - trayH - topH;
            this.zoom = Math.min((w - 14) / PAGE_W, room / PAGE_H);
            this.px = (w - PAGE_W * this.zoom) / 2;
            this.py = topH + (room - PAGE_H * this.zoom) / 2;
            // On a tablet the tray keeps to the page's own width.
            let tw = Math.min(w - pad * 2, Math.max(360, PAGE_W * this.zoom));
            let left = (w - tw) / 2;
            let top = h - trayH + 8;
            this.inkBar = new Rect(left, top, tw * 0.44, 44);
            this.go = new Rect(left + tw * 0.44 + 10, top, tw * 0.56 - 10, 44);
            let gap = 8.0;
            let cw = (tw - gap * 3) / 4;
            for (let i = 0; i < 4; i++) this.cards[i] = new Rect(left + <f64>i * (cw + gap), top + 52, cw, 82);
            this.motion = new Rect(w - 104, 4, 94, 32);
            this.hintX = w / 2;
            this.hintY = 47;
            this.hintRoom = w - 28;
        } else {
            let side = Math.min(236, w * 0.3);
            this.zoom = Math.min((h - 14) / PAGE_H, (w - side * 2 - 20) / PAGE_W);
            this.px = (w - PAGE_W * this.zoom) / 2;
            this.py = (h - PAGE_H * this.zoom) / 2;
            let left = Math.min(w - side - pad, this.px + PAGE_W * this.zoom + 24);
            let ch = Math.min(96, (h - 44 * 2 - 60) / 2);
            let top = Math.max(12, (h - (ch * 2 + 44 * 2 + 26)) / 2);
            this.inkBar = new Rect(left, top, side, 44);
            for (let i = 0; i < 4; i++) {
                this.cards[i] = new Rect(left + <f64>(i % 2) * (side / 2 + 4), top + 52 + <f64>(i >> 1) * (ch + 8), side / 2 - 4, ch);
            }
            this.go = new Rect(left, top + 52 + ch * 2 + 16, side, 44);
            this.motion = new Rect(pad, h - 40, 94, 32);
            this.hintX = pad + (this.px - pad * 2) / 2;
            this.hintY = 62;
            this.hintRoom = this.px - pad * 2;
        }

        this.cardPaths = [];
        for (let i = 0; i < 4; i++) {
            let p = new Path();
            box(p, this.cards[i], 10, <u32>i + 1);
            this.cardPaths.push(p);
        }
        this.goPath.reset();
        box(this.goPath, this.go, 12, 21);
        this.barPath.reset();
        box(this.barPath, this.inkBar, 12, 22);

        let pw = Math.min(w - 32, 330);
        let ph = 226.0;
        let cy = this.wide ? h / 2 : this.py + PAGE_H * this.zoom * 0.42;
        this.panel = new Rect((w - pw) / 2, Math.max(8, cy - ph / 2), pw, ph);
        this.first = new Rect(this.panel.x + 22, this.panel.y + 104, pw - 44, 46);
        this.second = new Rect(this.panel.x + 22, this.panel.y + 160, pw - 44, 46);
        this.panelPath.reset();
        box(this.panelPath, this.panel, 14, 31);
        this.firstPath.reset();
        box(this.firstPath, this.first, 12, 32);
        this.secondPath.reset();
        box(this.secondPath, this.second, 12, 33);
        this.whole.reset();
        box(this.whole, new Rect(0, 0, w, h), 0);
        this.placeSnip();
    }

    private placeSnip(): void {
        let p = this.selected;
        if (p == null) return;
        let x = this.sx(p.col);
        let y = this.sy(p.row) - 56 * Math.max(0.8, this.zoom);
        if (y < 30) y = this.sy(p.row) + 56 * Math.max(0.8, this.zoom);
        this.snip = new Rect(Math.min(Math.max(x - 38, 6), this.w - 82), y - 22, 76, 44);
        this.snipPath = new Path();
        box(this.snipPath, this.snip, 12, 41);
    }

    // Cell positions on the screen, and back.
    private sx(col: f64): f64 {
        return this.px + (col + 0.5) * CELL * this.zoom;
    }

    private sy(row: f64): f64 {
        return this.py + (row + 0.5) * CELL * this.zoom;
    }

    private colAt(x: f64): i32 {
        return <i32>Math.floor((x - this.px) / (CELL * this.zoom));
    }

    private rowAt(y: f64): i32 {
        return <i32>Math.floor((y - this.py) / (CELL * this.zoom));
    }

    // One finger: tap to plant or pick, drag to water

    override pointerDown(event: PointerEvent): void {
        event.hit();
        if (this.finger >= 0) return;
        this.finger = event.id;
        this.downX = this.lastX = event.position.x;
        this.downY = this.lastY = event.position.y;
        this.dragging = false;
        let c = this.colAt(this.downX);
        let r = this.rowAt(this.downY);
        this.onPage = c >= 0 && r >= 0 && c < COLS && r < ROWS;
        let under = this.onPage ? this.sim.plantAt(c, r) : null;
        this.tip = under != null && under.watered ? under : null;
        this.surged = [];
    }

    override pointerMove(event: PointerEvent): void {
        if (event.id != this.finger) return;
        event.hit();
        let x: f64 = event.position.x;
        let y: f64 = event.position.y;
        if (!this.dragging) {
            if (Math.hypot(x - this.downX, y - this.downY) < TAP_SLOP) return;
            this.dragging = true;
        }
        if (this.onPage && this.sim.phase <= Phase.wave) this.pour(this.lastX, this.lastY, x, y);
        this.lastX = x;
        this.lastY = y;
    }

    override pointerUp(event: PointerEvent): void {
        if (event.id != this.finger) return;
        event.hit();
        this.finger = -1;
        if (!this.dragging) this.tap(this.downX, this.downY);
        this.dragging = false;
    }

    override pointerExit(event: PointerEvent): void {
        if (event.id != this.finger) return;
        this.finger = -1;
        this.dragging = false;
    }

    // Ink follows the finger, however fast it moved. It waters sketches, makes
    // growing plants surge during a wave, and draws a living plant onward.
    private pour(x0: f64, y0: f64, x1: f64, y1: f64): void {
        let reach = CELL * this.zoom * 0.62;
        let n = <i32>Math.ceil(Math.hypot(x1 - x0, y1 - y0) / (reach * 0.5)) + 1;
        for (let k = 1; k <= n; k++) {
            let x = x0 + (x1 - x0) * <f64>k / n;
            let y = y0 + (y1 - y0) * <f64>k / n;
            for (let i = 0; i < this.sim.plants.length; i++) {
                let p = this.sim.plants[i];
                if (Math.hypot(this.sx(p.col) - x, this.sy(p.row) - y) > reach) continue;
                if (!p.watered) this.wet(p);
                else if (this.sim.phase == Phase.wave && p.stage < 3 && !this.surged.includes(p.index)) {
                    this.surged.push(p.index);
                    if (!this.sim.surge(p)) this.say("The well keeps its last ink for the page");
                }
            }
            this.lead(this.colAt(x), this.rowAt(y));
        }
    }

    private lead(c: i32, r: i32): void {
        let tip = this.tip;
        if (tip == null || (tip.col == c && tip.row == r) || c < 0 || r < 0 || c >= COLS || r >= ROWS) return;
        let p = this.sim.plantAt(c, r);
        if (p != null) {
            if (p.watered) this.tip = p;
            return;
        }
        let q = this.sim.run(tip, c, r);
        if (q == null) {
            if (this.sim.ink < INK_KEEP + RUN_COST && this.sim.canPlant(c, r)) this.say("The well keeps its last ink for the page");
            return;
        }
        // It has only just been drawn, so this stroke does not surge it too.
        this.surged.push(q.index);
        this.tip = q;
    }

    private wet(p: Plant): void {
        if (!this.sim.water(p)) this.say("The well keeps its last ink for the page");
    }

    private say(words: string): void {
        this.note = words;
        this.noteAge = 0;
    }

    private tap(x: f64, y: f64): void {
        let sim = this.sim;
        if (this.motion.has(x, y)) {
            this.calmMotion = !this.calmMotion;
            return;
        }
        if (sim.phase == Phase.faded) {
            if (this.first.has(x, y)) sim.retry();
            else if (this.second.has(x, y)) sim.carryOn();
            return;
        }
        if (sim.phase == Phase.done) {
            if (this.first.has(x, y)) this.freshPage();
            return;
        }
        let chosen = this.selected;
        if (chosen != null) {
            if (this.snip.has(x, y)) sim.prune(chosen);
            this.selected = null;
            if (this.snip.has(x, y) || this.onPage) return;
        }
        for (let i = 0; i < 4; i++) {
            if (this.cards[i].has(x, y)) {
                this.picked = i;
                return;
            }
        }
        if (this.go.has(x, y)) {
            if (sim.phase == Phase.calm) sim.startWave();
            return;
        }
        if (!this.onPage) return;
        let c = this.colAt(x);
        let r = this.rowAt(y);
        let p = sim.plantAt(c, r);
        if (p != null) {
            if (!p.watered) this.wet(p);
            else {
                this.selected = p;
                this.placeSnip();
            }
            return;
        }
        if (sim.plant(<Kind>this.picked, c, r) == null) {
            this.say(r < ROWS / 2 ? "Bugs come in here" : "Leave room around the well");
        }
    }

    private freshPage(): void {
        this.sim = new Sim(<u32>(Math.random() * 100000));
        this.selected = null;
        this.painted = 0;
        this.routeFor = -1;
    }

    // Time

    override advance(seconds: f64): bool {
        let dt = Math.min(seconds, 0.25);
        this.clock += dt;
        this.noteAge += dt;
        this.owed += dt;
        while (this.owed >= STEP) {
            this.owed -= STEP;
            this.sim.step(STEP);
        }
        let ease = Math.min(1, dt * 6);
        this.shownInk += (this.sim.ink - this.shownInk) * ease;

        let sel = this.selected;
        if (sel != null && (this.sim.phase > Phase.wave || this.sim.plantAt(sel.col, sel.row) != sel)) this.selected = null;

        for (let i = 0; i < this.sim.plants.length; i++) {
            let p = this.sim.plants[i];
            let to = lookOf(p);
            if (this.calmMotion) p.shown = to;
            else if (p.shown < to) p.shown = Math.min(to, p.shown + dt * Math.max(0.7, (to - p.shown) * 3));
            else p.shown = to;
        }
        return true;
    }

    // Plants grow in small visible jumps, so between jumps they stand still
    // and can stay in the painted page.
    private lively(p: Plant): bool {
        return !this.calmMotion && (p.shown < lookOf(p) || p.hit < 0.6);
    }

    // Drawing

    override draw(r: Renderer): void {
        this.keepPage();
        let page = this.page;
        if (page != null && page.width > 0) {
            r.save();
            r.transform(Mat2D.withScale(<f32>(this.w / page.width), <f32>(this.h / page.height)));
            r.drawImage(page.image, this.sampler, BlendMode.srcOver, 1);
            r.restore();
        } else {
            this.paintPage(r);
        }

        r.save();
        r.transform(Mat2D.withScaleAndTranslation(<f32>this.zoom, <f32>this.zoom, <f32>this.px, <f32>this.py));
        this.drawPlants(r, this.moving, true);
        this.drawFade(r);
        this.drawWell(r);
        if (this.sim.phase == Phase.calm) this.drawRoute(r);
        this.drawChosen(r);
        // Bugs always walk on top of the leaves, so none is ever lost.
        for (let i = 0; i < this.sim.bugs.length; i++) this.drawBug(r, this.sim.bugs[i]);
        this.drawPuffs(r);
        r.restore();

        this.drawTray(r);
        this.drawWords(r);
        if (this.sim.phase >= Phase.faded) this.drawPanel(r);
    }

    private paint(r: Renderer, p: Path, color: Color): void {
        this.fill.color = color;
        r.drawPath(p, this.fill);
    }

    private stroke(r: Renderer, p: Path, color: Color, wide: f64): void {
        this.pen.color = color;
        this.pen.thickness = <f32>wide;
        r.drawPath(p, this.pen);
    }

    // Repaints the settled page only when something on it has changed.
    private keepPage(): void {
        let leaves = this.leaves;
        let mark: u32 = (leaves != null && leaves.width > 0 ? 17 : 23) + <u32>this.sim.wave * 7919;
        let plants = this.sim.plants;
        for (let i = 0; i < plants.length; i++) {
            let p = plants[i];
            if (!this.lively(p)) mark = mark * 31 + <u32>(p.index * 64 + <i32>Math.round(lookOf(p) * 4) + (p.watered ? 32 : 0)) * 2654435761 + p.seed;
        }
        if (mark == 0) mark = 1;
        if (mark == this.painted) return;
        let context = this.context;
        if (context == null) return;
        let pixels = Math.min(Math.max(this.density, 1), 3);
        pixels = Math.min(pixels, Math.sqrt(PIXEL_BUDGET / (this.w * this.h)));
        let cw = <u32>Math.ceil(this.w * pixels);
        let ch = <u32>Math.ceil(this.h * pixels);
        let page = this.page;
        if (page == null) {
            page = context.canvas(cw, ch);
            this.page = page;
            if (page == null) return;
        } else if (page.width != cw || page.height != ch) {
            page.resize(cw, ch);
        }
        let r = page.beginFrame(DESK);
        if (r == null) return;
        r.save();
        r.transform(Mat2D.withScale(<f32>(<f64>cw / this.w), <f32>(<f64>ch / this.h)));
        this.paintPage(r);
        r.restore();
        page.endFrame();
        this.painted = mark;
    }

    private paintPage(r: Renderer): void {
        this.paint(r, this.whole, DESK);
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(<f32>this.zoom, <f32>this.zoom, <f32>this.px, <f32>this.py));

        r.save();
        r.transform(Mat2D.withTranslation(3, 5));
        this.paint(r, this.sheet, Color.withAlpha(VIOLET, 70));
        r.restore();
        this.paint(r, this.sheet, PAPER);
        r.save();
        r.clipPath(this.sheet);
        this.soft.color = 0x22A8B86A;
        this.soft.feather = 30;
        r.drawPath(this.washes, this.soft);
        r.restore();
        this.stroke(r, this.fibres, 0x1C7A6A4A, 0.8);
        this.stroke(r, this.sheet, 0x66594F48, 1);

        // Faint dots mark open cells; the gaps are where bugs come in.
        this.marks = new Path();
        for (let y = 1; y < ROWS; y++) {
            for (let x = 0; x < COLS; x++) {
                if (this.sim.canPlant(x, y)) circle(this.marks, (<f64>x + 0.5) * CELL, (<f64>y + 0.5) * CELL, 1.3);
            }
        }
        this.paint(r, this.marks, 0x4A8A8478);
        for (let i = 0; i < this.sim.entries(); i++) this.drawGap(r, this.sim.entryCol(i), this.sim.entryRow(i));

        this.drawPlants(r, this.flora, false);
        r.restore();
    }

    // Shadows, then runners, then leaves, back to front, in as few draws as it takes.
    private drawPlants(r: Renderer, flora: Flora, moving: bool): void {
        let sheet = this.leaves;
        if (sheet == null || sheet.width == 0) return;
        let plants = this.sim.plants;
        for (let i = 0; i < plants.length; i++) {
            let p = plants[i];
            if (this.lively(p) != moving || p.from < 0) continue;
            let from = this.sim.plantAt(p.from % COLS, p.from / COLS);
            if (from != null) flora.runner(r, p.kind, plantX(from), plantY(from), plantX(p), plantY(p), p.seed, p.shown);
        }
        flora.begin();
        for (let pass = 0; pass < 2; pass++) {
            for (let i = 0; i < CELLS; i++) {
                let p = this.sim.plantAt(i % COLS, i / COLS);
                if (p == null || this.lively(p) != moving) continue;
                let lean = moving && p.hit < 0.6 ? Math.sin(p.hit * 32) * 0.12 * (1 - p.hit / 0.6) : 0;
                flora.add(p.kind, p.seed, p.shown, p.watered, plantX(p), plantY(p), 1, lean, pass == 0);
            }
        }
        flora.flush(r, sheet);
    }

    // A bite out of the page's edge.
    private drawGap(r: Renderer, col: i32, row: i32): void {
        let p = new Path();
        let x = (<f64>col + 0.5) * CELL;
        let y = (<f64>row + 0.5) * CELL;
        if (row == 0) {
            p.moveTo(v(x - 19, -4));
            p.lineTo(v(x + 19, -4));
            p.lineTo(v(x + 13, 6));
            p.lineTo(v(x + 7, 5));
            p.lineTo(v(x + 2, 12));
            p.lineTo(v(x - 5, 7));
            p.lineTo(v(x - 12, 9));
            p.close();
        } else {
            let e = col == 0 ? -4.0 : PAGE_W + 4;
            let s = col == 0 ? 1.0 : -1.0;
            p.moveTo(v(e, y - 19 * s));
            p.lineTo(v(e + 10 * s, y - 12 * s));
            p.lineTo(v(e + 9 * s, y - 5 * s));
            p.lineTo(v(e + 16 * s, y + 2 * s));
            p.lineTo(v(e + 9 * s, y + 8 * s));
            p.lineTo(v(e + 11 * s, y + 13 * s));
            p.lineTo(v(e, y + 19 * s));
            p.close();
        }
        this.paint(r, p, 0xFF4A4168);
        this.stroke(r, p, INK, 1.2);
    }

    // The page pales as the well empties.
    private drawFade(r: Renderer): void {
        let low = Math.max(0, 1 - this.shownInk / INK_KEEP);
        if (low > 0.01) this.paint(r, this.sheet, Color.withAlpha(PAPER, <i32>(low * 165)));
    }

    private drawWell(r: Renderer): void {
        let x = (<f64>WELL_COL + 0.5) * CELL;
        let y = (<f64>WELL_ROW + 0.5) * CELL;
        let size = 31.0;
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(<f32>size, <f32>size, <f32>x, <f32>y));
        this.paint(r, this.well, 0xFFDCCBA4);
        this.stroke(r, this.well, INK, 0.075);
        let full = 0.3 + 0.62 * Math.sqrt(Math.max(0, this.shownInk) / INK_MAX);
        if (this.shownInk > 0.5) {
            r.transform(Mat2D.withUniformScale(<f32>full));
            r.drawPath(this.well, this.pool);
            this.stroke(r, this.glint, 0xAAE8FFF6, 0.09);
            if (!this.calmMotion) {
                let t = (this.clock * 0.35) % 1;
                r.save();
                r.clipPath(this.well);
                r.transform(Mat2D.withUniformScale(<f32>(0.15 + t * 0.85)));
                this.stroke(r, this.dot, Color.withAlpha(0xFFBFF3E6, <i32>((1 - t) * 110)), 0.05);
                r.restore();
            }
        }
        r.restore();
    }

    // In the calm, a dotted pencil line shows the thinnest route as it stands.
    private drawRoute(r: Renderer): void {
        let sim = this.sim;
        let stamp = sim.version * 8 + sim.wave;
        if (stamp != this.routeFor) {
            this.routeFor = stamp;
            this.route = new Path();
            for (let e = 0; e < sim.entries(); e++) {
                let col = sim.entryCol(e);
                let row = sim.entryRow(e);
                for (let i = 0; i < 80; i++) {
                    let next = sim.nextCell(col, row, 0);
                    if (next < 0) break;
                    let c = next % COLS;
                    let w = next / COLS;
                    for (let k = 1; k <= 3; k++) {
                        let f = <f64>k / 3;
                        circle(this.route, (<f64>col + <f64>(c - col) * f + 0.5) * CELL, (<f64>row + <f64>(w - row) * f + 0.5) * CELL, 1.9);
                    }
                    col = c;
                    row = w;
                    if (abs(col - WELL_COL) <= 1 && abs(row - WELL_ROW) <= 1) break;
                }
            }
        }
        this.stroke(r, this.route, 0x99F8F0DB, 1.6);
        this.paint(r, this.route, 0xCC6A55B5);
    }

    private drawChosen(r: Renderer): void {
        let p = this.selected;
        if (p == null) return;
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(27, 27, <f32>plantX(p), <f32>plantY(p)));
        this.stroke(r, this.dot, PAPER, 0.17);
        this.stroke(r, this.dot, INK, 0.08);
        r.restore();
    }

    private drawBug(r: Renderer, b: Bug): void {
        // Neighbours keep a little apart, so a crowd reads as many bugs.
        if (b.worm) {
            this.drawWorm(r, b);
            return;
        }
        let ox = <f64>(b.quirk % 7) - 3;
        let oy = <f64>(<u32>(b.quirk / 7) % 7) - 3;
        let x = (b.x + 0.5) * CELL + ox * 1.6;
        let y = (b.y + 0.5) * CELL + oy * 1.6;
        let still = this.calmMotion;
        let sway = !still && b.moving ? Math.sin(b.age * 16 + ox) * 0.14 : 0;
        let nod = !still && !b.moving && b.state < BugState.tired ? Math.sin(b.age * 14) * 1.2 : 0;
        let size = 0.95;
        let alpha = 1.0;
        if (b.state >= BugState.tired) {
            alpha = Math.max(0, Math.min(1, b.timer / 0.8));
            if (!still) size *= b.state == BugState.tired ? 0.7 + 0.3 * alpha : 1;
        }
        let tired = 1 - Math.max(0, b.energy) / b.maxEnergy;
        r.save();
        if (alpha < 1) r.modulateOpacity(alpha);
        r.transform(Mat2D.withTranslation(<f32>x, <f32>y));
        r.transform(Mat2D.withRotation(<f32>(b.heading + sway)));
        r.transform(Mat2D.withScaleAndTranslation(<f32>size, <f32>size, <f32>nod, 0));
        this.stroke(r, this.bugBody, 0xFFFFFBEF, 5.5);
        this.stroke(r, this.bugFeelers, INK, 1.3);
        this.stroke(r, this.bugTail, INK, 1.3);
        this.stroke(r, this.bugBody, INK, 2.6);
        // A fresh bug is deep violet; it pales as it tires, band by band.
        this.paint(r, this.bugBody, Color.lerp(0xFF5B49D6, 0xFFE9E4F2, <f32>tired));
        this.stroke(r, this.bugBands, tired > 0.55 ? Color.withAlpha(INK, 190) : 0xCCFFFFFF, 1.1);
        r.restore();
    }

    // Fat, ringed and slow: nothing like a silverfish, even in grey.
    private drawWorm(r: Renderer, b: Bug): void {
        let alpha = b.state >= BugState.tired ? Math.max(0, Math.min(1, b.timer / 0.8)) : 1;
        let tired = 1 - Math.max(0, b.energy) / b.maxEnergy;
        let beat = this.calmMotion ? 0 : b.age * 7;
        r.save();
        if (alpha < 1) r.modulateOpacity(alpha);
        r.transform(Mat2D.withTranslation(<f32>((b.x + 0.5) * CELL), <f32>((b.y + 0.5) * CELL)));
        r.transform(Mat2D.withRotation(<f32>b.heading));
        let body = Color.lerp(0xFFF6C443, 0xFFF3EAD6, <f32>tired);
        for (let pass = 0; pass < 3; pass++) {
            for (let i = 5; i >= 0; i--) {
                let size = i == 0 ? 7.6 : 9.4 - <f64>i * 0.75;
                r.save();
                r.transform(Mat2D.withScaleAndTranslation(<f32>size, <f32>size,
                    <f32>(13 - <f64>i * 6.6 + Math.sin(beat + <f64>i) * 0.9), <f32>(Math.sin(beat * 0.6 + <f64>i * 0.9) * 1.8)));
                if (pass == 0) this.stroke(r, this.dot, 0xFFFFFBEF, 6.5 / size);
                else if (pass == 1) this.stroke(r, this.dot, INK, 3.4 / size);
                else {
                    this.paint(r, this.dot, i == 0 ? 0xFF7A2E22 : body);
                    this.stroke(r, this.dot, INK, 1.1 / size);
                }
                r.restore();
            }
        }
        r.restore();
    }

    private drawPuffs(r: Renderer): void {
        for (let i = 0; i < this.sim.puffs.length; i++) {
            let f = this.sim.puffs[i];
            if (f.age > 0.6) continue;
            let t = f.age / 0.6;
            let x = (f.x + 0.5) * CELL;
            let y = (f.y + 0.5) * CELL;
            let a = <i32>((1 - t) * 255);
            let size = this.calmMotion ? 13.0 : 7 + 12 * t;
            r.save();
            r.transform(Mat2D.withScaleAndTranslation(<f32>size, <f32>size, <f32>x, <f32>y));
            switch (f.type) {
                case 0: this.stroke(r, this.spark, Color.withAlpha(0xFFC93A5B, a), 2.6 / size); break;
                case 1: this.stroke(r, this.spark, Color.withAlpha(0xFF3F7D4E, a), 1.8 / size); break;
                case 2: this.stroke(r, this.dot, Color.withAlpha(VIOLET, a), 2 / size); break;
                case 5:
                    r.transform(Mat2D.withUniformScale(1.5));
                    this.stroke(r, this.dot, Color.withAlpha(0xFFFFFFFF, a), 4 / size);
                    this.stroke(r, this.spark, Color.withAlpha(TEAL, a), 3 / size);
                    break;
                default: this.stroke(r, this.dot, Color.withAlpha(TEAL, a), 2.4 / size);
            }
            r.restore();
        }
        if (this.dragging && this.onPage) {
            r.save();
            r.transform(Mat2D.withScaleAndTranslation(8, 8, <f32>((this.lastX - this.px) / this.zoom),
                <f32>((this.lastY - this.py) / this.zoom - 22)));
            this.stroke(r, this.drop, INK, 0.3);
            this.paint(r, this.drop, TEAL);
            r.restore();
        }
    }

    private drawTray(r: Renderer): void {
        let sim = this.sim;
        this.potted.begin();
        for (let i = 0; i < 4; i++) {
            let b = this.cards[i];
            let on = i == this.picked;
            this.paint(r, this.cardPaths[i], on ? 0xFFFFFAEB : 0x99F8F0DB);
            this.stroke(r, this.cardPaths[i], on ? INK : 0x885B5568, on ? 2.6 : 1.1);
            let small = b.h < 70;
            let k = small ? 0.62 : 0.76;
            let side = this.wide && small;
            this.potted.add(<Kind>i, 4, 2.6, true, side ? b.x + 24 : b.cx, side ? b.cy : b.y + 26, k, 0, false);
            let tx = side ? b.x + b.w - 32 : b.cx;
            this.names[i].draw(r, NAMES[i], tx, b.y + b.h - (side ? b.h / 2 + 8 : 28), 0.5, side ? 58 : b.w - 8);
            this.jobs[i].draw(r, JOBS[i], tx, b.y + b.h - (side ? b.h / 2 - 9 : 12), 0.5, side ? 58 : b.w - 8);
        }
        let sheet = this.leaves;
        if (sheet != null && sheet.width > 0) this.potted.flush(r, sheet);

        let bar = this.inkBar;
        this.paint(r, this.barPath, 0xFFFFFAEB);
        r.save();
        r.clipPath(this.barPath);
        this.barLevel = new Path();
        box(this.barLevel, new Rect(bar.x, bar.y, bar.w * Math.max(0, this.shownInk) / INK_MAX, bar.h), 0);
        this.paint(r, this.barLevel, 0xFF8FD3C6);
        r.restore();
        this.stroke(r, this.barPath, INK, 1.6);
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(7, 7, <f32>(bar.x + 20), <f32>bar.cy));
        this.paint(r, this.drop, TEAL_DEEP);
        r.restore();
        this.inkText!.draw(r, "Ink " + (<i32>Math.round(this.shownInk)).toString(), bar.x + 34, bar.cy, 0, bar.w - 40);

        let calm = sim.phase == Phase.calm;
        this.paint(r, this.goPath, calm ? 0xFF4A3F8C : 0xFF77718A);
        if (calm) {
            // The calm's stretch of growth fills the button; it never forces it.
            r.save();
            r.clipPath(this.goPath);
            this.growLevel = new Path();
            box(this.growLevel, new Rect(this.go.x, this.go.y + this.go.h - 6, this.go.w * sim.settled(), 6), 0);
            this.paint(r, this.growLevel, 0xFF8FD08A);
            r.restore();
        }
        this.stroke(r, this.goPath, INK, 1.6);
        let left = sim.bugsLeft();
        this.goText!.draw(r, calm ? "Let the bugs in" : (left == 1 ? "1 bug left" : left.toString() + " bugs left"),
            this.go.cx, this.go.cy, 0.5, this.go.w - 14);

        if (this.selected != null) {
            this.paint(r, this.snipPath, 0xFFB23A55);
            this.stroke(r, this.snipPath, INK, 1.8);
            this.snipText!.draw(r, "Snip", this.snip.cx, this.snip.cy, 0.5);
        }
    }

    private drawWords(r: Renderer): void {
        let name = "Wave " + (this.sim.wave + 1).toString() + " of " + WAVES.toString();
        if (this.wide) this.title!.draw(r, name, this.hintX, 30, 0.5, this.hintRoom);
        else this.title!.draw(r, name, 16, 20, 0);
        this.motionText!.draw(r, this.calmMotion ? "Motion: less" : "Motion: full",
            this.wide ? this.motion.x : this.motion.x + this.motion.w, this.motion.cy, this.wide ? 0 : 1);
        this.hint!.draw(r, this.noteAge < 2.2 ? this.note : this.advice(), this.hintX, this.hintY, 0.5, this.hintRoom);
    }

    private advice(): string {
        let sim = this.sim;
        if (sim.phase >= Phase.faded) return "";
        if (sim.phase == Phase.wave) {
            for (let i = 0; i < sim.plants.length; i++) {
                if (sim.plants[i].watered && sim.plants[i].stage < 3 && sim.ink >= INK_KEEP + SURGE_COST) return "Drag ink over young plants to make them surge";
            }
            return "Bugs tire as they wander. Pale ones are nearly done.";
        }
        if (this.selected != null) return "Snip to open a gap";
        if (sim.plants.length == 0) return "Pick a seed, then tap the paper";
        let dry = 0;
        for (let i = 0; i < sim.plants.length; i++) if (!sim.plants[i].watered) dry++;
        if (dry > 0 && sim.ink >= INK_KEEP + WATER_COST) return "Drag over the sketches to water them";
        if (dry > 0) return "The well refills after each wave";
        if (sim.spread == 0 && !this.hasRunner() && sim.ink > 40) return "Drag from a plant to grow it onward";
        if (sim.worms() > 0 && sim.settled() < 1) return "A bookworm is coming. It chews through young beds";
        if (sim.settled() < 1) return "Growing. The dots show where bugs will walk";
        if (sim.shortWalk()) return "The dots are short. Bend them with another bed";
        return "A long walk for a bug. Ready when you are";
    }

    private hasRunner(): bool {
        for (let i = 0; i < this.sim.plants.length; i++) if (this.sim.plants[i].from >= 0) return true;
        return false;
    }

    private drawPanel(r: Renderer): void {
        let done = this.sim.phase == Phase.done;
        this.paint(r, this.whole, 0x552A2740);
        this.paint(r, this.panelPath, PAPER);
        this.stroke(r, this.panelPath, INK, 2);
        let cx = this.panel.cx;
        let room = this.panel.w - 36;
        this.headText!.draw(r, done ? "The page is alive" : "The page has faded", cx, this.panel.y + 40, 0.5, room);
        this.bodyText!.draw(r, done ? "Three waves came. Look what you grew." : "The bugs drank the well dry. The roots are fine.",
            cx, this.panel.y + 74, 0.5, room);
        this.paint(r, this.firstPath, 0xFF4A3F8C);
        this.stroke(r, this.firstPath, INK, 1.6);
        this.firstText!.draw(r, done ? "Start a fresh page" : "Try this wave again", cx, this.first.cy, 0.5, room);
        if (done) {
            this.secondText!.draw(r, "Ink left in the well: " + (<i32>Math.round(this.shownInk)).toString(), cx, this.second.cy, 0.5, room);
            return;
        }
        this.stroke(r, this.secondPath, INK, 1.4);
        this.secondText!.draw(r, this.sim.wave + 1 >= WAVES ? "Finish as it is" : "Carry on to the next", cx, this.second.cy, 0.5, room);
    }
}

// Growth in quarter steps.
function lookOf(p: Plant): f64 {
    return Math.floor(p.growth * 4 + 0.001) / 4;
}

// Plants stand a little off the middle of their cell, so beds look grown.
function plantX(p: Plant): f64 {
    return (<f64>p.col + 0.5) * CELL + (<f64>(p.seed % 11) - 5) * 0.7;
}

function plantY(p: Plant): f64 {
    return (<f64>p.row + 0.5) * CELL + (<f64>(<u32>(p.seed / 11) % 11) - 5) * 0.7;
}
