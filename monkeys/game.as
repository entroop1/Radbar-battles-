// Monkey run: draws the page, reads one finger, and runs the rules in sim.as.
import { Canvas } from "rive/canvas";
import { Color } from "rive/color";
import { PointerEvent } from "rive/events";
import { Context, Layout } from "rive/host";
import { Image, ImageFilter, ImageSampler, ImageWrap } from "rive/image";
import { Mat2D } from "rive/mat2d";
import { BlendMode, Paint, PaintStyle, StrokeCap, StrokeJoin } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Font, Text, TextRunStyle } from "rive/text";
import { Flora, INK, VIOLET } from "./flora";
import { box, circle, ellipse, leaf, line, Rand, Rect, v } from "./shapes";
import {
    Banana, CELL, INK_MAX, Kind, Monkey, MOTHER, Mood, NAMES, PAGE_COUNT, PAGE_H, PAGE_W, Phase, Plant, Sim, SLEEPY,
    TICKLES, TREE_X, TREE_Y, TROOP, Vine
} from "./sim";

const STEP: f64 = 1.0 / 60.0;
const TAP_SLOP: f64 = 9;
// The page never needs more pixels than this, however dense the screen.
const PIXEL_BUDGET: f64 = 2600000;
const DESK: Color = 0xFFE6D6B4;
const PAPER: Color = 0xFFF8F0DB;
const TEAL: Color = 0xFF14807F;
const FUR: Color = 0xFFB8683A;
const FACE: Color = 0xFFFBE3BE;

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
    sim: Sim = new Sim(0, <u32>(Math.random() * 100000));
    // One for the painted page and one for what moves, as a batch of leaves
    // must not change once it is drawn in a frame.
    flora: Flora = new Flora();
    moving: Flora = new Flora();
    leaves: Image? = null;
    clock: f64 = 0;
    owed: f64 = 0;
    calmMotion: bool = false;

    w: f64 = 390;
    h: f64 = 844;
    density: f64 = 1;
    wide: bool = false;
    px: f64 = 0;
    py: f64 = 0;
    zoom: f64 = 1;
    title: Rect = new Rect();
    motion: Rect = new Rect();
    troop: Rect = new Rect();
    sun: Rect = new Rect();
    inkBar: Rect = new Rect();
    again: Rect = new Rect();
    panel: Rect = new Rect();
    first: Rect = new Rect();
    second: Rect = new Rect();
    hintX: f64 = 0;
    hintY: f64 = 0;
    hintRoom: f64 = 0;

    finger: f64 = -1;
    downX: f64 = 0;
    downY: f64 = 0;
    dragging: bool = false;
    vine: Vine? = null;
    dry: f64 = 9;
    shownInk: f64 = INK_MAX;
    overFor: f64 = 0;

    page: Canvas? = null;
    painted: u32 = 0;
    sampler: ImageSampler = ImageSampler(ImageWrap.clamp, ImageWrap.clamp, ImageFilter.bilinear);

    fill: Paint = new Paint();
    pen: Paint = new Paint()
        ..style = PaintStyle.stroke
        ..join = StrokeJoin.round
        ..cap = StrokeCap.round;

    sheet: Path = new Path();
    fibres: Path = new Path();
    dot: Path = new Path();
    spark: Path = new Path();
    drop: Path = new Path();
    whole: Path = new Path();
    barPath: Path = new Path();
    againPath: Path = new Path();
    panelPath: Path = new Path();
    firstPath: Path = new Path();
    secondPath: Path = new Path();
    banana: Path = new Path();
    jaw: Path = new Path();
    teeth: Path = new Path();
    // A monkey, seen from the front.
    trunk: Path = new Path();
    head: Path = new Path();
    face: Path = new Path();
    eyes: Path = new Path();
    shutEyes: Path = new Path();
    grin: Path = new Path();
    gasp: Path = new Path();
    cap: Path = new Path();

    titleText: Label? = null;
    motionText: Label? = null;
    hint: Label? = null;
    inkText: Label? = null;
    againText: Label? = null;
    headText: Label? = null;
    bodyText: Label? = null;
    noteText: Label? = null;
    firstText: Label? = null;
    secondText: Label? = null;
    warm: Array<Label> = [];
    cold: Array<Label> = [];
    outlines: Array<Label> = [];

    override init(context: Context): bool {
        this.context = context;
        this.leaves = context.image("Leaves");
        let font = context.font("Lora");
        if (font == null) {
            context.log("The monkey run needs fonts/Lora.ttf");
            return false;
        }
        const soft: Color = 0xFF5B5568;
        this.titleText = new Label(font, 21, INK);
        this.motionText = new Label(font, 13, soft);
        this.hint = new Label(font, 15, soft);
        this.inkText = new Label(font, 15, INK);
        this.againText = new Label(font, 15, INK);
        this.headText = new Label(font, 25, INK);
        this.bodyText = new Label(font, 15, soft);
        this.noteText = new Label(font, 15, soft);
        this.firstText = new Label(font, 17, PAPER);
        this.secondText = new Label(font, 16, INK);
        for (let i = 0; i < 8; i++) {
            this.warm.push(new Label(font, 17, 0xFF0B4F57));
            this.cold.push(new Label(font, 17, 0xFFA3224A));
            this.outlines.push(new Label(font, 17, PAPER));
        }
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

    private shapes(): void {
        let q = new Rand(11);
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
        circle(this.dot, 0, 0, 1);
        leaf(this.drop, 0, -1.4, Math.PI / 2, 2.6, 0.95);
        for (let i = 0; i < 7; i++) {
            let t = <f64>i / 7 * Math.PI * 2;
            line(this.spark, Math.cos(t) * 0.6, Math.sin(t) * 0.6, Math.cos(t), Math.sin(t));
        }
        // Two bananas on one stalk.
        for (let s = 0.0; s < 2; s++) {
            this.banana.moveTo(v(-3 + s * 4, -8));
            this.banana.lineTo(v(-1 + s * 4, -9));
            this.banana.cubicTo(v(8 + s * 4, 2), v(1 + s * 6, 9), v(-7 + s * 6, 8));
            this.banana.cubicTo(v(1 + s * 4, 4), v(1 + s * 4, -3), v(-3 + s * 4, -8));
            this.banana.close();
        }
        // Half a snapper, hinged along the top and 1 unit across.
        this.jaw.moveTo(v(1, 0));
        this.jaw.cubicTo(v(1.05, 0.75), v(0.5, 1), v(0, 1));
        this.jaw.cubicTo(v(-0.5, 1), v(-1.05, 0.75), v(-1, 0));
        this.jaw.close();
        for (let i = 0; i < 6; i++) {
            let t = (<f64>i + 0.5) / 6 * Math.PI;
            let a = t - 0.17;
            let b = t + 0.17;
            this.teeth.moveTo(v(Math.cos(a) * 0.95, Math.sin(a) * 0.95));
            this.teeth.lineTo(v(Math.cos(t) * 1.36, Math.sin(t) * 1.36));
            this.teeth.lineTo(v(Math.cos(b) * 0.95, Math.sin(b) * 0.95));
            this.teeth.close();
        }
        ellipse(this.trunk, 0, 4, 5.6, 6.8);
        circle(this.head, -8.6, -8.5, 3.9);
        circle(this.head, 8.6, -8.5, 3.9);
        ellipse(this.head, 0, -9.5, 8.8, 8.2);
        circle(this.face, -8.8, -8.4, 1.9);
        circle(this.face, 8.8, -8.4, 1.9);
        circle(this.face, -2.9, -10.6, 3.6);
        circle(this.face, 2.9, -10.6, 3.6);
        ellipse(this.face, 0, -6.4, 5.8, 4.1);
        ellipse(this.eyes, -2.8, -10.4, 1.25, 1.7);
        ellipse(this.eyes, 2.8, -10.4, 1.25, 1.7);
        for (let s = -1.0; s <= 1; s += 2) {
            this.shutEyes.moveTo(v(2.9 * s - 1.7, -10.4));
            this.shutEyes.quadTo(v(2.9 * s, -8.8), v(2.9 * s + 1.7, -10.4));
        }
        this.grin.moveTo(v(-3.2, -6.4));
        this.grin.quadTo(v(0, -2.8), v(3.2, -6.4));
        ellipse(this.gasp, 0, -5.2, 1.9, 2.4);
        // The sleeper's night cap.
        this.cap.moveTo(v(-7.6, -13.4));
        this.cap.cubicTo(v(-4, -21), v(6, -24), v(12, -14));
        this.cap.cubicTo(v(8, -17), v(7, -16), v(7.4, -13.2));
        this.cap.cubicTo(v(3, -16), v(-3, -16), v(-7.6, -13.4));
        this.cap.close();
    }

    private arrange(): void {
        let w = this.w;
        let h = this.h;
        this.wide = w > h;
        if (!this.wide) {
            let top = 104.0;
            let low = 84.0;
            let room = h - top - low;
            this.zoom = Math.min((w - 14) / PAGE_W, room / PAGE_H);
            this.px = (w - PAGE_W * this.zoom) / 2;
            this.py = top + (room - PAGE_H * this.zoom) / 2;
            let tw = Math.min(w - 28, Math.max(340, PAGE_W * this.zoom));
            let x = (w - tw) / 2;
            this.title = new Rect(x, 6, 120, 30);
            this.motion = new Rect(x + tw - 100, 4, 100, 34);
            this.troop = new Rect(x, 40, tw, 26);
            this.sun = new Rect(x + 8, 84, tw - 16, 10);
            this.hintX = w / 2;
            this.hintY = h - 66;
            this.hintRoom = tw;
            this.inkBar = new Rect(x, h - 50, tw - 104, 42);
            this.again = new Rect(x + tw - 94, h - 50, 94, 42);
        } else {
            let side = Math.min(236, w * 0.3);
            this.zoom = Math.min((h - 14) / PAGE_H, (w - side * 2 - 20) / PAGE_W);
            this.px = (w - PAGE_W * this.zoom) / 2;
            this.py = (h - PAGE_H * this.zoom) / 2;
            let x = Math.max(14, this.px - side - 20);
            let sw = this.px - x - 18;
            let right = this.px + PAGE_W * this.zoom + 20;
            let y = Math.max(12, h * 0.16);
            this.title = new Rect(x, y, sw, 30);
            this.troop = new Rect(x, y + 42, sw, 26);
            this.sun = new Rect(x + 8, y + 92, sw - 16, 10);
            this.motion = new Rect(x, h - 44, 100, 34);
            this.hintX = right + sw / 2;
            this.hintY = y + 14;
            this.hintRoom = sw;
            this.inkBar = new Rect(right, y + 40, sw, 44);
            this.again = new Rect(right, y + 94, sw, 44);
        }
        this.barPath = new Path();
        box(this.barPath, this.inkBar, 12, 22);
        this.againPath = new Path();
        box(this.againPath, this.again, 12, 23);
        let pw = Math.min(w - 32, 330);
        this.panel = new Rect((w - pw) / 2, Math.max(8, h * 0.44 - 124), pw, 248);
        this.first = new Rect(this.panel.x + 22, this.panel.y + 130, pw - 44, 46);
        this.second = new Rect(this.panel.x + 22, this.panel.y + 186, pw - 44, 44);
        this.panelPath = new Path();
        box(this.panelPath, this.panel, 14, 31);
        this.firstPath = new Path();
        box(this.firstPath, this.first, 12, 32);
        this.secondPath = new Path();
        box(this.secondPath, this.second, 12, 33);
        this.whole = new Path();
        box(this.whole, new Rect(0, 0, w, h), 0);
    }

    // One finger: drag to draw a vine, tap to poke the jungle

    private pageX(x: f64): f64 { return (x - this.px) / this.zoom; }
    private pageY(y: f64): f64 { return (y - this.py) / this.zoom; }
    private inX(x: f64): f64 { return Math.max(6, Math.min(PAGE_W - 6, this.pageX(x))); }
    private inY(y: f64): f64 { return Math.max(4, Math.min(PAGE_H - 6, this.pageY(y))); }

    override pointerDown(event: PointerEvent): void {
        event.hit();
        if (this.finger >= 0) return;
        this.finger = event.id;
        this.downX = event.position.x;
        this.downY = event.position.y;
        this.dragging = false;
        this.vine = null;
    }

    override pointerMove(event: PointerEvent): void {
        if (event.id != this.finger) return;
        event.hit();
        let x: f64 = event.position.x;
        let y: f64 = event.position.y;
        if (!this.dragging) {
            if (Math.hypot(x - this.downX, y - this.downY) < TAP_SLOP) return;
            this.dragging = true;
            let a = this.pageX(this.downX);
            let b = this.pageY(this.downY);
            if (a > -20 && a < PAGE_W + 20 && b > -40 && b < PAGE_H + 20) {
                this.vine = this.sim.startVine(this.inX(this.downX), this.inY(this.downY));
                if (this.vine == null && this.sim.phase == Phase.play) this.dry = 0;
            }
        }
        let vine = this.vine;
        if (vine == null) return;
        if (!this.sim.extend(vine, this.inX(x), this.inY(y))) {
            this.vine = null;
            this.dry = 0;
        }
    }

    override pointerUp(event: PointerEvent): void {
        if (event.id != this.finger) return;
        event.hit();
        let tapped = !this.dragging;
        this.letGo();
        if (tapped) this.tap(this.downX, this.downY);
    }

    override pointerExit(event: PointerEvent): void {
        if (event.id == this.finger) this.letGo();
    }

    private letGo(): void {
        this.finger = -1;
        this.dragging = false;
        let vine = this.vine;
        if (vine != null) this.sim.finish(vine);
        this.vine = null;
    }

    private tap(x: f64, y: f64): void {
        if (this.motion.has(x, y)) {
            this.calmMotion = !this.calmMotion;
            return;
        }
        let sim = this.sim;
        if (sim.phase == Phase.ready) {
            if (this.first.has(x, y)) sim.begin();
            return;
        }
        if (sim.phase == Phase.over) {
            // A tap still landing from play must not skip the ending.
            if (this.overFor < 0.9) return;
            let done = sim.home() >= TROOP - 2;
            if (this.first.has(x, y)) this.turnTo(done ? sim.page + 1 : sim.page);
            else if (this.second.has(x, y)) this.turnTo(done ? sim.page : sim.page + 1);
            return;
        }
        if (this.again.has(x, y)) {
            this.turnTo(sim.page);
            return;
        }
        sim.tap(this.pageX(x), this.pageY(y));
    }

    private turnTo(page: i32): void {
        this.sim = new Sim(page % PAGE_COUNT, <u32>(Math.random() * 100000));
        this.sim.begin();
        this.painted = 0;
        this.overFor = 0;
        this.shownInk = INK_MAX;
        this.vine = null;
    }

    // Time

    override advance(seconds: f64): bool {
        let dt = Math.min(seconds, 0.25);
        this.clock += dt;
        this.dry += dt;
        this.owed += dt;
        while (this.owed >= STEP) {
            this.owed -= STEP;
            this.sim.step(STEP);
        }
        this.shownInk += (this.sim.ink - this.shownInk) * Math.min(1, dt * 12);
        if (this.sim.phase == Phase.over) this.overFor += dt;
        return true;
    }

    private lively(p: Plant): bool {
        return p.growth < 3 || p.parted > 0 || (!this.calmMotion && p.hit < 0.5);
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
        } else this.paintPage(r);

        let sim = this.sim;
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(<f32>this.zoom, <f32>this.zoom, <f32>this.px, <f32>this.py));
        this.drawPlants(r, this.moving, true);
        for (let i = 0; i < sim.bananas.length; i++) this.drawBanana(r, sim.bananas[i]);
        this.drawJaws(r, false);
        this.drawDusk(r);
        this.drawMonkeys(r, false);
        this.drawJaws(r, true);
        for (let i = 0; i < sim.vines.length; i++) this.drawVine(r, sim.vines[i]);
        if (sim.phase == Phase.play && sim.page == 0 && sim.drawn == 0) this.drawLesson(r);
        // Riders hang below their vine, and flyers pass over everything.
        this.drawMonkeys(r, true);
        this.drawShouts(r);
        r.restore();

        this.drawFrame(r);
        if (sim.phase == Phase.ready || (sim.phase == Phase.over && this.overFor > 0.7)) this.drawPanel(r);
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

    private place(r: Renderer, x: f64, y: f64, sx: f64, sy: f64): void {
        r.transform(Mat2D.withScaleAndTranslation(<f32>sx, <f32>sy, <f32>x, <f32>y));
    }

    private keepPage(): void {
        let sheet = this.leaves;
        let mark: u32 = (sheet != null && sheet.width > 0 ? 17 : 23) + <u32>this.sim.page * 7919;
        let plants = this.sim.plants;
        for (let i = 0; i < plants.length; i++) {
            if (!this.lively(plants[i])) mark = mark * 31 + <u32>plants[i].index * 2654435761 + plants[i].seed;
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
        } else if (page.width != cw || page.height != ch) page.resize(cw, ch);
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
        this.place(r, this.px, this.py, this.zoom, this.zoom);
        r.save();
        r.transform(Mat2D.withTranslation(3, 5));
        this.paint(r, this.sheet, Color.withAlpha(VIOLET, 70));
        r.restore();
        this.paint(r, this.sheet, PAPER);
        this.stroke(r, this.fibres, 0x1C7A6A4A, 0.8);
        this.stroke(r, this.sheet, 0x66594F48, 1);
        // The torn edge the troop climbs in by.
        let p = new Path();
        p.moveTo(v(TREE_X - 66, -4));
        p.lineTo(v(TREE_X + 66, -4));
        for (let i = 0; i <= 12; i++) p.lineTo(v(TREE_X + 66 - <f64>i * 11, i % 2 == 0 ? 5 : 11));
        p.close();
        this.paint(r, p, 0xFF4A4168);
        this.stroke(r, p, INK, 1.2);
        this.drawPlants(r, this.flora, false);
        // Fruit in the tree
        for (let i = 0; i < 8; i++) {
            let t = <f64>i / 8 * Math.PI * 2 + 0.3;
            let out = i % 2 == 0 ? 35.0 : 22.0;
            r.save();
            this.place(r, TREE_X + Math.cos(t) * out, TREE_Y + Math.sin(t) * out * 0.85, 5.6, 5.6);
            this.paint(r, this.dot, 0xFFF98B3C);
            this.stroke(r, this.dot, INK, 0.28);
            r.restore();
        }
        r.restore();
    }

    private drawPlants(r: Renderer, flora: Flora, moving: bool): void {
        let sheet = this.leaves;
        if (sheet == null || sheet.width == 0) return;
        let plants = this.sim.plants;
        flora.begin();
        for (let pass = 0; pass < 2; pass++) {
            let shadow = pass == 0;
            if (!moving) flora.add(3, 2, 3, TREE_X, TREE_Y, 1.12, 0, shadow);
            for (let i = 0; i < plants.length; i++) {
                let p = plants[i];
                if (this.lively(p) != moving) continue;
                let lean = !this.calmMotion && p.hit < 0.5 ? Math.sin(p.hit * 34) * 0.14 * (1 - p.hit * 2) : 0;
                // A parted thicket shrinks right down, so the way through is plain.
                let open = Math.max(0, Math.min(1, Math.min(p.parted * 4, p.hit * 7)));
                let size = (p.kind == Kind.thicket ? 1.08 : 1) * (1 - 0.62 * open);
                flora.add(<i32>p.kind, p.seed, p.growth, p.x + <f64>(<i32>(p.seed % 7) - 3), p.y + <f64>(<i32>(p.seed / 7 % 7) - 3), size, lean, shadow);
            }
        }
        flora.flush(r, sheet);
    }

    private drawBanana(r: Renderer, b: Banana): void {
        let bob = this.calmMotion ? 0 : Math.sin(b.age * 3 + b.x) * 1.6;
        r.save();
        this.place(r, b.x, b.y + bob, 1.15, 1.15);
        this.stroke(r, this.banana, PAPER, 6);
        this.stroke(r, this.banana, INK, 2.8);
        this.paint(r, this.banana, 0xFFFFD447);
        r.restore();
    }

    // Two toothed halves. Whoever is caught sits between them.
    private drawJaws(r: Renderer, front: bool): void {
        for (let i = 0; i < this.sim.plants.length; i++) {
            let p = this.sim.plants[i];
            if (p.kind != Kind.snapper) continue;
            let full = p.prey != null;
            let gape = full ? 0.35 : p.gape;
            let shake = !this.calmMotion && full ? Math.sin(this.clock * 22) * 1.4 : 0;
            let breathe = this.calmMotion ? 0 : Math.sin(this.clock * 2.4 + p.x) * 0.05;
            let tall = 5 + 12 * (gape + breathe * gape);
            r.save();
            this.place(r, p.x + shake, p.y + (front ? 3 : -1), 17, front ? tall : -tall);
            this.stroke(r, this.teeth, INK, 0.12);
            this.paint(r, this.teeth, 0xFFFFF7E0);
            this.stroke(r, this.jaw, INK, 0.2);
            this.paint(r, this.jaw, gape > 0.5 ? 0xFFE2476F : 0xFF6FA84A);
            r.restore();
        }
    }

    // The light goes gold, then violet, as the sun sets.
    private drawDusk(r: Renderer): void {
        let late = Math.max(0, 1 - this.sim.daylight / 0.3);
        if (late > 0.01) this.paint(r, this.sheet, Color.withAlpha(Color.lerp(0xFFF2A65A, 0xFF5A3F92, <f32>late), <i32>(late * 84)));
    }

    private drawVine(r: Renderer, vine: Vine): void {
        let n = vine.xs.length;
        if (n < 2) return;
        let left = vine.left;
        let fade = Math.min(1, left / 0.35);
        // The last second and a half it shivers and browns.
        let old = vine.open ? 0 : Math.max(0, 1 - left / 1.6);
        let shiver = this.calmMotion ? 0 : old * Math.sin(this.clock * 42) * 1.3;
        let p = new Path();
        let buds = new Path();
        p.moveTo(v(vine.xs[0], vine.ys[0] - 16));
        for (let i = 1; i < n; i++) {
            let x = vine.xs[i] + (i % 2 == 0 ? shiver : -shiver);
            let y = vine.ys[i] - 16;
            p.lineTo(v(x, y));
            if (i % 4 != 2) continue;
            let t = Math.atan2(vine.ys[i] - vine.ys[i - 1], vine.xs[i] - vine.xs[i - 1]) + (i % 8 < 4 ? 0.9 : -0.9);
            leaf(buds, x, y, t, 12, 4.2);
        }
        r.save();
        if (fade < 1) r.modulateOpacity(fade);
        r.save();
        r.transform(Mat2D.withTranslation(4, 20));
        this.stroke(r, p, 0x38503E8C, 5);
        r.restore();
        this.stroke(r, p, PAPER, 9.5);
        this.stroke(r, buds, INK, 2.2);
        this.stroke(r, p, INK, 6.6);
        this.stroke(r, p, Color.lerp(0xFF6CBB3C, 0xFFB08A4A, <f32>old), 3.8);
        this.paint(r, buds, Color.lerp(0xFF9BD84E, 0xFFC9A862, <f32>old));
        r.restore();
    }

    // Before the first vine: a dashed stroke over the thorns, and a finger's dot.
    private drawLesson(r: Renderer): void {
        let t = this.calmMotion ? 1 : Math.min(1, (this.clock * 0.55 % 1) * 1.4);
        let p = new Path();
        for (let y = 118.0; y < 118 + 112 * t; y += 11) circle(p, TREE_X + Math.sin(y * 0.03) * 10, y, 2.6);
        this.stroke(r, p, PAPER, 3);
        this.paint(r, p, TEAL);
        r.save();
        this.place(r, TREE_X + Math.sin((118 + 112 * t) * 0.03) * 10, 118 + 112 * t, 11, 11);
        this.paint(r, this.dot, 0x6614807F);
        this.stroke(r, this.dot, TEAL, 0.2);
        r.restore();
    }

    private drawMonkeys(r: Renderer, over: bool): void {
        let a = this.sim.monkeys;
        // Lowest on the page is nearest, so it is drawn last.
        let order: Array<Monkey> = [];
        for (let i = 0; i < a.length; i++) {
            let m = a[i];
            if (m.mood == Mood.waiting && m.y > -30 && m.spills == 0 && this.sim.phase != Phase.ready && m.timer > 1.2) continue;
            let up = m.mood == Mood.ride ? true : m.mood == Mood.flung;
            if (up != over) continue;
            let k = order.length;
            order.push(m);
            while (k > 0 && order[k - 1].y > m.y) {
                order[k] = order[k - 1];
                k--;
            }
            order[k] = m;
        }
        for (let i = 0; i < order.length; i++) {
            let m = order[i];
            if (m.mood == Mood.waiting) continue;
            if (m.mood == Mood.home) {
                let t = <f64>m.index / TROOP * Math.PI * 2 - 0.6;
                let cheer = this.calmMotion ? 0 : Math.abs(Math.sin(this.clock * (this.sim.phase == Phase.over ? 8 : 3) + <f64>m.index)) * (this.sim.phase == Phase.over ? 7 : 2);
                this.drawMonkey(r, m, TREE_X + Math.cos(t) * 40, TREE_Y + Math.sin(t) * 31 - cheer, 0.86);
            } else this.drawMonkey(r, m, m.x, m.y, 1);
        }
    }

    private drawMonkey(r: Renderer, m: Monkey, x: f64, y: f64, size: f64): void {
        let still = this.calmMotion;
        let ride = m.mood == Mood.ride;
        let run = m.mood == Mood.run;
        let beat = still ? 0.6 : m.age * (m.stuck ? 5 : 13) + <f64>m.index;
        let swing = Math.sin(beat);
        if (m.z > 1 || run) {
            r.save();
            this.place(r, x + m.z * 0.25, y + 11 * size + m.z * 0.25, 8, 3.4);
            this.paint(r, this.dot, 0x44503E8C);
            r.restore();
        }
        let turn = 0.0;
        let lift = m.z;
        if (m.mood == Mood.flung) turn = still ? 0 : m.age * 11;
        else if (ride) {
            // Hanging from the vine by both hands, legs trailing.
            turn = still ? 0 : Math.sin(m.age * 7 + <f64>m.index) * 0.3 - m.facing * 0.12;
            lift -= 22;
        } else if (run) {
            turn = still ? 0 : swing * 0.09;
            lift += still ? 0 : Math.abs(swing) * 3.4;
        } else if (m.mood == Mood.held) turn = still ? 0 : Math.sin(this.clock * 20) * 0.16;
        else if (m.mood == Mood.nap) turn = 0.5;

        r.save();
        r.transform(Mat2D.withTranslation(<f32>x, <f32>(y - lift)));
        // A rider swings about its hands.
        if (ride) r.transform(Mat2D.withTranslation(0, -22));
        if (turn != 0) r.transform(Mat2D.withRotation(<f32>turn));
        if (ride) r.transform(Mat2D.withTranslation(0, 22));
        this.place(r, 0, 0, size * m.facing, size);

        let limbs = new Path();
        // Tail
        limbs.moveTo(v(-4, 8));
        limbs.cubicTo(v(-14, 11), v(-16, 0 + swing * 2), v(-11, -1 + swing * 2));
        if (ride) {
            line(limbs, -3.5, 1, -5, -21);
            line(limbs, 3.5, 1, 5, -21);
            limbs.moveTo(v(-2, 9));
            limbs.quadTo(v(-6, 13), v(-5 + swing * 3, 17));
            limbs.moveTo(v(2, 9));
            limbs.quadTo(v(3, 14), v(1 + swing * 3, 18));
        } else if (m.mood == Mood.held || m.mood == Mood.flung || m.mood == Mood.home) {
            line(limbs, -4, 1, -11, -10 + swing * 3);
            line(limbs, 4, 1, 11, -10 - swing * 3);
            line(limbs, -2.5, 9, -4, 13);
            line(limbs, 2.5, 9, 4, 13);
        } else if (m.stuck || m.mood == Mood.eat) {
            // One hand to the mouth, or scratching its head.
            limbs.moveTo(v(4, 1));
            limbs.quadTo(v(13, -3), v(m.stuck ? 8.5 : 4, m.stuck ? -14 : -5));
            line(limbs, -4, 1, -8, 6);
            line(limbs, -2.5, 9, -3, 13);
            line(limbs, 2.5, 9, 3, 13);
        } else {
            line(limbs, -4, 1, -9, 4 + swing * 4);
            line(limbs, 4, 1, 9, 4 - swing * 4);
            line(limbs, -2.5, 9, -3.5, 12.5 + swing * 2.4);
            line(limbs, 2.5, 9, 3.5, 12.5 - swing * 2.4);
        }
        // Paper edge, ink line, colour: each layer under the next.
        this.stroke(r, limbs, PAPER, 8.4);
        this.stroke(r, this.trunk, PAPER, 6);
        this.stroke(r, this.head, PAPER, 6);
        this.stroke(r, limbs, INK, 5.4);
        this.stroke(r, limbs, FUR, 2.9);
        this.stroke(r, this.trunk, INK, 2.8);
        let tone = <f32>(<f64>(m.index * 3 % 5) * 0.11);
        this.paint(r, this.trunk, Color.lerp(FUR, 0xFF8A4526, tone));
        if (m.index == MOTHER) {
            // The baby holds on to her front.
            r.save();
            this.place(r, 1.5, 8.5, 0.5, 0.5);
            this.stroke(r, this.head, INK, 4);
            this.paint(r, this.head, 0xFFD98A4E);
            this.paint(r, this.face, FACE);
            this.paint(r, this.eyes, INK);
            r.restore();
        }
        this.stroke(r, this.head, INK, 2.8);
        this.paint(r, this.head, Color.lerp(FUR, 0xFF8A4526, tone));
        this.paint(r, this.face, FACE);
        let scared = m.mood == Mood.held || m.mood == Mood.flung;
        if (m.mood == Mood.nap) this.stroke(r, this.shutEyes, INK, 1.4);
        else this.paint(r, this.eyes, INK);
        if (scared) this.paint(r, this.gasp, 0xFF8E2F3E);
        else this.stroke(r, this.grin, INK, 1.4);
        if (m.index == SLEEPY) {
            this.stroke(r, this.cap, INK, 2.4);
            this.paint(r, this.cap, 0xFF8FC7E8);
        }
        r.restore();

        if (m.mood == Mood.nap) this.outlined(r, 7, "z z", x + 14, y - 26, false);
        if (m.mood == Mood.held) {
            // How many more tickles, as open rings that fill.
            let p = this.sim.plantAt(<i32>(x / CELL), <i32>(y / CELL));
            for (let i = 0; i < TICKLES; i++) {
                r.save();
                this.place(r, x + <f64>(i - 1) * 9, y + 27, 3.2, 3.2);
                this.paint(r, this.dot, p != null && i < p.tickled ? TEAL : PAPER);
                this.stroke(r, this.dot, INK, 0.45);
                r.restore();
            }
        }
    }

    private outlined(r: Renderer, slot: i32, words: string, x: f64, y: f64, warm: bool): void {
        let back = this.outlines[slot];
        for (let i = 0; i < 4; i++) back.draw(r, words, x + (i % 2 == 0 ? -1.3 : 1.3), y + (i < 2 ? -1.3 : 1.3), 0.5);
        (warm ? this.warm : this.cold)[slot].draw(r, words, x, y, 0.5);
    }

    private drawShouts(r: Renderer): void {
        let a = this.sim.shouts;
        for (let i = 0; i < min(a.length, 7); i++) {
            let s = a[i];
            let t = s.age / 1.1;
            r.save();
            r.modulateOpacity(<f32>Math.min(1, (1 - t) * 3));
            let x = Math.max(44, Math.min(PAGE_W - 44, s.x));
            this.outlined(r, i, s.words, x, Math.max(16, s.y - (this.calmMotion ? 8 : 24 * t)), s.warm);
            r.restore();
            if (!s.warm && s.age < 0.35 && !this.calmMotion) {
                r.save();
                let k = 12 + s.age * 60;
                this.place(r, s.x, s.y + 22, k, k);
                this.stroke(r, this.spark, 0xFFC93A5B, 3 / k);
                r.restore();
            }
        }
    }

    private drawFrame(r: Renderer): void {
        let sim = this.sim;
        this.titleText!.draw(r, "Page " + (sim.page + 1).toString() + " of " + PAGE_COUNT.toString(), this.title.x, this.title.cy, 0);
        this.motionText!.draw(r, this.calmMotion ? "Motion: less" : "Motion: full", this.wide ? this.motion.x : this.motion.x + this.motion.w, this.motion.cy, this.wide ? 0 : 1);

        // The troop: a face fills in as each one gets home.
        let home = sim.home();
        let gap = Math.min(31, this.troop.w / <f64>TROOP);
        let start = this.troop.cx - gap * <f64>(TROOP - 1) / 2;
        for (let i = 0; i < TROOP; i++) {
            let k = Math.min(1, gap / 31);
            r.save();
            this.place(r, start + <f64>i * gap, this.troop.cy + 9 * k, k, k);
            if (i < home) {
                this.stroke(r, this.head, INK, 2.6);
                this.paint(r, this.head, FUR);
                this.paint(r, this.face, FACE);
                this.paint(r, this.eyes, INK);
                this.stroke(r, this.grin, INK, 1.4);
            } else {
                this.stroke(r, this.head, 0x99655C70, 1.8);
                this.paint(r, this.head, 0xFFDCCBA8);
            }
            r.restore();
        }

        // The sun crosses the sky; when it lands the round is over.
        let s = this.sun;
        let track = new Path();
        line(track, s.x, s.cy, s.x + s.w, s.cy);
        this.stroke(r, track, 0xFFC9B68E, 4);
        let at = s.x + s.w * (1 - sim.daylight);
        let gone = new Path();
        line(gone, s.x, s.cy, at, s.cy);
        this.stroke(r, gone, 0xFFE99A3C, 4);
        r.save();
        this.place(r, at, s.cy, 8, 8);
        let last = !this.calmMotion && sim.phase == Phase.play && sim.daylight < 0.17 ? 1 + 0.18 * Math.sin(this.clock * 9) : 1;
        this.place(r, 0, 0, last, last);
        this.stroke(r, this.dot, INK, 0.5);
        this.paint(r, this.dot, Color.lerp(0xFFE2604A, 0xFFFFC23D, <f32>sim.daylight));
        r.restore();

        let bar = this.inkBar;
        let thirsty = this.dry < 0.5;
        this.paint(r, this.barPath, 0xFFFFFAEB);
        r.save();
        r.clipPath(this.barPath);
        let level = new Path();
        box(level, new Rect(bar.x, bar.y, bar.w * Math.max(0, this.shownInk) / INK_MAX, bar.h), 0);
        this.paint(r, level, 0xFF8FD3C6);
        r.restore();
        this.stroke(r, this.barPath, thirsty ? 0xFFC93A5B : INK, thirsty ? 3 : 1.6);
        r.save();
        this.place(r, bar.x + 20, bar.cy, 7, 7);
        this.paint(r, this.drop, 0xFF0B4F57);
        r.restore();
        this.inkText!.draw(r, thirsty ? "Let the ink refill" : "Vine ink", bar.x + 34, bar.cy, 0, bar.w - 40);
        this.stroke(r, this.againPath, INK, 1.4);
        this.againText!.draw(r, "Restart", this.again.cx, this.again.cy, 0.5);
        this.hint!.draw(r, this.advice(), this.hintX, this.hintY, 0.5, this.hintRoom);
    }

    private advice(): string {
        let sim = this.sim;
        if (sim.phase != Phase.play) return "";
        if (sim.drawn == 0 && sim.page == 0) return "Drag a vine from the monkeys over the thorns";
        for (let i = 0; i < TROOP; i++) if (sim.monkeys[i].mood == Mood.held) return "Caught! Tap the trap fast, or draw a vine through it";
        let stuck = 0;
        for (let i = 0; i < TROOP; i++) if (sim.monkeys[i].stuck && sim.monkeys[i].mood == Mood.run) stuck++;
        if (stuck > 1 && sim.parts < 2) return "Tap a thicket to part it, or swing right over";
        if (sim.daylight < 0.17) return "The sun is nearly down!";
        if (sim.page == 1 && sim.time < 9) return "Tap an open trap to make it shut";
        return "Keep drawing. Vines wither in a few seconds";
    }

    private drawPanel(r: Renderer): void {
        let sim = this.sim;
        let ready = sim.phase == Phase.ready;
        let home = sim.home();
        this.paint(r, this.whole, 0x4A2A2740);
        this.paint(r, this.panelPath, PAPER);
        this.stroke(r, this.panelPath, INK, 2);
        let cx = this.panel.cx;
        let y = this.panel.y;
        let room = this.panel.w - 36;
        this.headText!.draw(r, ready ? "Get the monkeys home" : (home == TROOP ? "Everyone is home!" : home.toString() + " of " + TROOP.toString() + " got home"), cx, y + 36, 0.5, room);
        this.bodyText!.draw(r, ready ? "They run. They never look." : this.camping(home), cx, y + 72, 0.5, room);
        this.noteText!.draw(r, ready ? "Drag to draw a vine they can swing on." : "Bananas: " + sim.eaten.toString() + "   Swings: " + this.swings().toString() + "   Spills: " + this.spills().toString(), cx, y + 100, 0.5, room);
        this.paint(r, this.firstPath, 0xFF4A3F8C);
        this.stroke(r, this.firstPath, INK, 1.6);
        let last = sim.page + 1 >= PAGE_COUNT;
        let next = last ? "Back to the first page" : "Next page";
        let done = home >= TROOP - 2;
        this.firstText!.draw(r, ready ? "Let them loose" : (done ? next : "Try again"), cx, this.first.cy, 0.5, room);
        if (ready) {
            // The troop, itching to go.
            for (let i = 0; i < 5; i++) {
                let hop = this.calmMotion ? 0 : Math.abs(Math.sin(this.clock * 5 + <f64>i * 1.3)) * 7;
                this.drawMonkey(r, sim.monkeys[i], cx + <f64>(i - 2) * 48, y + 220 - hop, 1.15);
            }
            return;
        }
        this.stroke(r, this.secondPath, INK, 1.4);
        this.secondText!.draw(r, done ? "Play this page again" : next, cx, this.second.cy, 0.5, room);
    }

    private camping(home: i32): string {
        if (home == TROOP) return "All " + TROOP.toString() + " before sunset. What a troop.";
        let words = "";
        let n = 0;
        for (let i = 0; i < TROOP; i++) {
            if (this.sim.monkeys[i].mood == Mood.home) continue;
            n++;
            if (n <= 2) words += (n == 2 ? (TROOP - home == 2 ? " and " : ", ") : "") + NAMES[i];
        }
        if (n > 2) words += " and " + (n - 2).toString() + " more";
        return words + (n == 1 ? " is" : " are") + " camping out tonight.";
    }

    private swings(): i32 {
        let n = 0;
        for (let i = 0; i < TROOP; i++) n += this.sim.monkeys[i].swings;
        return n;
    }

    private spills(): i32 {
        let n = 0;
        for (let i = 0; i < TROOP; i++) n += this.sim.monkeys[i].spills;
        return n;
    }
}
