// The vine coaster: draws the page, reads one finger, and runs the rules in sim.as.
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
import { Banana, Kind, Mood, MOTHER, PAGE_COUNT, PAGE_H, PAGE_W, Phase, Piece, Rider, Shout, Sim, SLEEPY, TROOP, Why } from "./sim";

const STEP: f64 = 1.0 / 60.0;
const TAP_SLOP: f64 = 6;
// The page never needs more pixels than this, however dense the screen.
const PIXEL_BUDGET: f64 = 2600000;
const DESK: Color = 0xFFE6D6B4;
const PAPER: Color = 0xFFF8F0DB;
const TEAL: Color = 0xFF14807F;
const FUR: Color = 0xFFB8683A;
const FACE: Color = 0xFFFBE3BE;
const PLUM: Color = 0xFF4A3F8C;

const FIRSTS: StaticArray<string> = ["Banana", "Jungle", "Screaming", "Tangled", "Wobbly", "Thorny", "Midnight", "Dizzy", "Flying", "Mango", "Terrible", "Grand"];
const LASTS: StaticArray<string> = ["Express", "Twister", "Plunge", "Noodle", "Swoop", "Serpent", "Whoops", "Dash", "Comet", "Tumble", "Vine", "Regret"];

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
    // Every page keeps the ride drawn on it.
    book: Array<Sim> = [];
    sim: Sim = new Sim(0);
    names: Array<string> = [];
    flora: Flora = new Flora();
    leaves: Image? = null;
    clock: f64 = 0;
    owed: f64 = 0;
    calmMotion: bool = false;
    luck: Rand = new Rand(<u32>(Math.random() * 100000));

    w: f64 = 390;
    h: f64 = 844;
    density: f64 = 1;
    wide: bool = false;
    px: f64 = 0;
    py: f64 = 0;
    zoom: f64 = 1;
    title: Rect = new Rect();
    motion: Rect = new Rect();
    bar: Rect = new Rect();
    turnPage: Rect = new Rect();
    // Draw, rub out, undo, and the big one: test, open or stop
    tools: Array<Rect> = [new Rect(), new Rect(), new Rect(), new Rect()];
    toolPaths: Array<Path> = [];
    panel: Rect = new Rect();
    first: Rect = new Rect();
    second: Rect = new Rect();
    nameBox: Rect = new Rect();
    hintX: f64 = 0;
    hintY: f64 = 0;
    hintRoom: f64 = 0;

    finger: f64 = -1;
    downX: f64 = 0;
    downY: f64 = 0;
    lastX: f64 = 0;
    lastY: f64 = 0;
    dragging: bool = false;
    rubbing: bool = false;
    working: bool = false;
    note: string = "";
    noteAge: f64 = 9;
    // The card with the ride's marks: up until it is put away.
    card: bool = false;
    cardFor: f64 = 0;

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
    turnPath: Path = new Path();
    panelPath: Path = new Path();
    firstPath: Path = new Path();
    secondPath: Path = new Path();
    banana: Path = new Path();
    jaw: Path = new Path();
    teeth: Path = new Path();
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
    turnText: Label? = null;
    hint: Label? = null;
    barText: Label? = null;
    toolTexts: Array<Label> = [];
    goText: Label? = null;
    headText: Label? = null;
    wordText: Label? = null;
    markTexts: Array<Label> = [];
    markNames: Array<Label> = [];
    firstText: Label? = null;
    secondText: Label? = null;
    speedText: Label? = null;
    warm: Array<Label> = [];
    cold: Array<Label> = [];
    outlines: Array<Label> = [];

    override init(context: Context): bool {
        this.context = context;
        this.leaves = context.image("Leaves");
        let font = context.font("Lora");
        if (font == null) {
            context.log("The vine coaster needs fonts/Lora.ttf");
            return false;
        }
        const soft: Color = 0xFF5B5568;
        this.titleText = new Label(font, 21, INK);
        this.motionText = new Label(font, 13, soft);
        this.turnText = new Label(font, 14, INK);
        this.hint = new Label(font, 15, soft);
        this.barText = new Label(font, 14, INK);
        for (let i = 0; i < 3; i++) this.toolTexts.push(new Label(font, 15, INK));
        this.goText = new Label(font, 17, PAPER);
        this.headText = new Label(font, 24, INK);
        this.wordText = new Label(font, 15, soft);
        for (let i = 0; i < 4; i++) {
            this.markTexts.push(new Label(font, 22, INK));
            this.markNames.push(new Label(font, 12, soft));
        }
        this.firstText = new Label(font, 16, PAPER);
        this.secondText = new Label(font, 16, INK);
        this.speedText = new Label(font, 14, TEAL);
        for (let i = 0; i < 8; i++) {
            this.warm.push(new Label(font, 17, 0xFF0B4F57));
            this.cold.push(new Label(font, 17, 0xFFA3224A));
            this.outlines.push(new Label(font, 17, PAPER));
        }
        for (let i = 0; i < PAGE_COUNT; i++) {
            this.book.push(new Sim(i));
            this.names.push(this.newName());
        }
        this.sim = this.book[0];
        this.shapes();
        this.arrange();
        return true;
    }

    private newName(): string {
        return "The " + FIRSTS[<i32>(this.luck.next() * <f64>FIRSTS.length)] + " " + LASTS[<i32>(this.luck.next() * <f64>LASTS.length)];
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
            let top = 74.0;
            let low = 122.0;
            let room = h - top - low;
            this.zoom = Math.min((w - 14) / PAGE_W, room / PAGE_H);
            this.px = (w - PAGE_W * this.zoom) / 2;
            this.py = top + (room - PAGE_H * this.zoom) / 2;
            let tw = Math.min(w - 24, Math.max(340, PAGE_W * this.zoom));
            let x = (w - tw) / 2;
            this.title = new Rect(x, 8, 120, 28);
            this.motion = new Rect(x + tw - 92, 6, 92, 34);
            this.turnPage = new Rect(x + tw / 2 - 48, 8, 96, 32);
            this.hintX = w / 2;
            this.hintY = 56;
            this.hintRoom = tw;
            this.bar = new Rect(x, h - 114, tw, 32);
            let y = h - 74;
            let g = 7.0;
            let s = (tw - g * 3) * 0.19;
            for (let i = 0; i < 3; i++) this.tools[i] = new Rect(x + <f64>i * (s + g), y, s, 60);
            this.tools[3] = new Rect(x + 3 * (s + g), y, tw - 3 * (s + g), 60);
        } else {
            let side = Math.min(236, w * 0.3);
            this.zoom = Math.min((h - 14) / PAGE_H, (w - side * 2 - 20) / PAGE_W);
            this.px = (w - PAGE_W * this.zoom) / 2;
            this.py = (h - PAGE_H * this.zoom) / 2;
            let x = Math.max(14, this.px - side - 20);
            let sw = this.px - x - 18;
            let right = this.px + PAGE_W * this.zoom + 20;
            let y = Math.max(12, h * 0.14);
            this.title = new Rect(x, y, sw, 28);
            this.hintX = x + sw / 2;
            this.hintY = y + 50;
            this.hintRoom = sw;
            this.turnPage = new Rect(x, y + 74, 100, 36);
            this.motion = new Rect(x, h - 44, 100, 34);
            this.bar = new Rect(right, y, sw, 34);
            let s = (sw - 12) / 3;
            for (let i = 0; i < 3; i++) this.tools[i] = new Rect(right + <f64>i * (s + 6), y + 46, s, 56);
            this.tools[3] = new Rect(right, y + 112, sw, 60);
        }
        this.toolPaths = [];
        for (let i = 0; i < 4; i++) {
            let p = new Path();
            box(p, this.tools[i], 12, <u32>i + 41);
            this.toolPaths.push(p);
        }
        this.barPath = new Path();
        box(this.barPath, this.bar, 10, 22);
        this.turnPath = new Path();
        box(this.turnPath, this.turnPage, 10, 24);
        let pw = Math.min(w - 24, 340);
        // Low on the page, so the ride can still be watched above it.
        let ph = 238.0;
        this.panel = new Rect((w - pw) / 2, h - ph - 10, pw, ph);
        this.nameBox = new Rect(this.panel.x + 10, this.panel.y + 8, pw - 20, 44);
        let half = (pw - 44 - 10) / 2;
        this.first = new Rect(this.panel.x + 22, this.panel.y + ph - 62, half, 46);
        this.second = new Rect(this.panel.x + 32 + half, this.panel.y + ph - 62, half, 46);
        this.panelPath = new Path();
        box(this.panelPath, this.panel, 14, 31);
        this.firstPath = new Path();
        box(this.firstPath, this.first, 12, 32);
        this.secondPath = new Path();
        box(this.secondPath, this.second, 12, 33);
        this.whole = new Path();
        box(this.whole, new Rect(0, 0, w, h), 0);
    }

    // One finger: drag to draw or rub out, tap the buttons

    private pageX(x: f64): f64 { return (x - this.px) / this.zoom; }
    private pageY(y: f64): f64 { return (y - this.py) / this.zoom; }
    private onPage(x: f64, y: f64): bool {
        let a = this.pageX(x);
        let b = this.pageY(y);
        return a > -12 && b > -12 && a < PAGE_W + 12 && b < PAGE_H + 12;
    }

    override pointerDown(event: PointerEvent): void {
        event.hit();
        if (this.finger >= 0) return;
        this.finger = event.id;
        this.downX = this.lastX = event.position.x;
        this.downY = this.lastY = event.position.y;
        this.dragging = false;
        this.working = false;
    }

    override pointerMove(event: PointerEvent): void {
        if (event.id != this.finger) return;
        event.hit();
        let x: f64 = event.position.x;
        let y: f64 = event.position.y;
        let sim = this.sim;
        if (!this.dragging) {
            if (Math.hypot(x - this.downX, y - this.downY) < TAP_SLOP) return;
            this.dragging = true;
            if (this.card || !this.onPage(this.downX, this.downY)) return;
            // Reaching for the vine while a ride runs means wanting to change it.
            if (sim.phase == Phase.open) sim.stop();
            if (sim.phase != Phase.build) return;
            if (this.rubbing) this.working = sim.startRub();
            else {
                this.working = sim.startStroke(this.pageX(this.downX), this.pageY(this.downY));
                if (!this.working) this.say("No vine left. Rub some out");
            }
        }
        if (!this.working) return;
        if (this.rubbing) {
            let n = <i32>Math.ceil(Math.hypot(x - this.lastX, y - this.lastY) / (8 * this.zoom));
            for (let i = 1; i <= n; i++) {
                let t = <f64>i / <f64>n;
                sim.rub(this.pageX(this.lastX + (x - this.lastX) * t), this.pageY(this.lastY + (y - this.lastY) * t));
            }
        } else if (!sim.draw(this.pageX(x), this.pageY(y))) this.say("That is all the vine there is");
        this.lastX = x;
        this.lastY = y;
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
        if (this.working) {
            if (this.rubbing) this.sim.endRub();
            else this.sim.finishStroke();
        }
        this.working = false;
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
        if (this.card) {
            if (this.cardFor < 0.5) return;
            if (this.nameBox.has(x, y)) this.names[sim.page] = this.newName();
            else if (this.first.has(x, y)) this.card = false;
            else if (this.second.has(x, y)) {
                this.card = false;
                sim.stop();
            }
            return;
        }
        if (this.turnPage.has(x, y)) {
            sim.stop();
            this.sim = this.book[(sim.page + 1) % PAGE_COUNT];
            this.painted = 0;
            this.noteAge = 9;
            return;
        }
        if (this.tools[3].has(x, y)) {
            if (sim.phase != Phase.build) sim.stop();
            else if (sim.proven) sim.open();
            else if (!sim.test()) this.say("Start the vine at the flag");
            return;
        }
        if (sim.phase == Phase.test) return;
        if (this.tools[0].has(x, y)) this.rubbing = false;
        else if (this.tools[1].has(x, y)) this.rubbing = true;
        else if (this.tools[2].has(x, y)) {
            sim.stop();
            sim.undo();
        }
    }

    // Time

    override advance(seconds: f64): bool {
        let dt = Math.min(seconds, 0.25);
        this.clock += dt;
        this.noteAge += dt;
        this.cardFor += dt;
        this.owed += dt;
        while (this.owed >= STEP) {
            this.owed -= STEP;
            let was = this.sim.finished;
            this.sim.step(STEP);
            if (this.sim.finished && !was) {
                this.card = true;
                this.cardFor = 0;
                this.letGo();
            }
        }
        return true;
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
        for (let i = 0; i < sim.bananas.length; i++) this.drawBanana(r, sim.bananas[i]);
        this.drawJaws(r, false);
        for (let i = 0; i < TROOP; i++) {
            let m = sim.riders[i];
            if (m.mood == Mood.held) this.drawMonkey(r, m, m.x, m.y, 1);
        }
        this.drawJaws(r, true);
        this.drawHome(r);
        this.drawVines(r);
        this.drawPost(r);
        if (sim.phase == Phase.build) this.drawTrouble(r);
        if (sim.page == 0 && sim.strokes == 0) this.drawLesson(r);
        for (let i = 0; i < TROOP; i++) {
            let m = sim.riders[i];
            if (m.mood != Mood.ride && m.mood != Mood.air && m.mood != Mood.fallen) continue;
            if (m.speed > 120 && m.mood != Mood.fallen && !this.calmMotion) this.drawRush(r, m);
            this.drawMonkey(r, m, m.x, m.y, 1);
        }
        for (let i = 0; i < min(7, sim.shouts.length); i++) this.drawShout(r, i, sim.shouts[i]);
        r.restore();
        this.drawTray(r);
        if (this.card) this.drawCard(r);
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
        let sim = this.sim;
        this.paint(r, this.whole, DESK);
        r.save();
        this.place(r, this.px, this.py, this.zoom, this.zoom);
        r.save();
        r.transform(Mat2D.withTranslation(3, 5));
        this.paint(r, this.sheet, Color.withAlpha(VIOLET, 70));
        r.restore();
        this.paint(r, this.sheet, PAPER);
        // The slope: shade deepening down the page, over map lines.
        r.save();
        r.clipPath(this.sheet);
        for (let i = 1; i < 8; i++) {
            let y = <f64>i * 70;
            let p = new Path();
            let below = new Path();
            for (let k = 0; k <= 37; k++) {
                let x = <f64>k * 10 - 5;
                let at = v(x, y + Math.sin(x * 0.018 + <f64>i * 1.7) * 9 + Math.sin(x * 0.043 + <f64>i) * 4);
                if (k == 0) {
                    p.moveTo(at);
                    below.moveTo(at);
                } else {
                    p.lineTo(at);
                    below.lineTo(at);
                }
            }
            this.stroke(r, p, 0x38A08A5A, 1);
            below.lineTo(v(PAGE_W + 10, PAGE_H + 10));
            below.lineTo(v(-5, PAGE_H + 10));
            below.close();
            this.paint(r, below, 0x0FB98F3E);
        }
        r.restore();
        this.stroke(r, this.fibres, 0x1C7A6A4A, 0.8);
        this.stroke(r, this.sheet, 0x66594F48, 1);
        let image = this.leaves;
        if (image != null && image.width > 0) {
            let flora = this.flora;
            flora.begin();
            for (let pass = 0; pass < 2; pass++) {
                let shadow = pass == 0;
                flora.add(3, 2, 3, sim.treeX, sim.treeY, 1.12, 0, shadow);
                for (let i = 0; i < sim.plants.length; i++) {
                    let p = sim.plants[i];
                    flora.add(<i32>p.kind, p.seed, 3, p.x, p.y, p.kind == Kind.hedge ? 1.2 : 1, 0, shadow);
                }
            }
            flora.flush(r, image);
        }
        for (let i = 0; i < 8; i++) {
            let t = <f64>i / 8 * Math.PI * 2 + 0.3;
            let out = i % 2 == 0 ? 35.0 : 22.0;
            r.save();
            this.place(r, sim.treeX + Math.cos(t) * out, sim.treeY + Math.sin(t) * out * 0.85, 5.6, 5.6);
            this.paint(r, this.dot, 0xFFF98B3C);
            this.stroke(r, this.dot, INK, 0.28);
            r.restore();
        }
        r.restore();
    }

    // The launch post with its flag, and the troop queueing beside it.
    private drawPost(r: Renderer): void {
        let sim = this.sim;
        let x = sim.postX;
        let y = sim.postY;
        let wave = this.calmMotion ? 0 : Math.sin(this.clock * 4) * 2;
        let pole = new Path();
        line(pole, x - 14, y + 4, x - 14, y - 34);
        this.stroke(r, pole, INK, 5);
        this.stroke(r, pole, 0xFFC79A5B, 2.4);
        let flag = new Path();
        flag.moveTo(v(x - 13, y - 34));
        flag.quadTo(v(x - 2, y - 38 + wave), v(x + 9, y - 28 + wave));
        flag.quadTo(v(x - 2, y - 26), v(x - 13, y - 19));
        flag.close();
        this.stroke(r, flag, INK, 2.6);
        this.paint(r, flag, 0xFFF98B3C);
        r.save();
        this.place(r, x, y, 7, 7);
        this.stroke(r, this.dot, PAPER, 0.9);
        this.stroke(r, this.dot, INK, 0.5);
        this.paint(r, this.dot, TEAL);
        r.restore();
        let k = 0;
        for (let i = 0; i < TROOP; i++) {
            let m = sim.riders[i];
            if (m.mood != Mood.waiting) continue;
            let hop = this.calmMotion ? 0 : Math.max(0, Math.sin(this.clock * 4 + <f64>i * 2.1)) * 3;
            this.drawMonkey(r, m, x + 34 + <f64>k * 27, 20 - hop, 0.74);
            k++;
        }
    }

    private drawHome(r: Renderer): void {
        for (let i = 0; i < TROOP; i++) {
            let m = this.sim.riders[i];
            if (m.mood != Mood.home) continue;
            let t = <f64>i / TROOP * Math.PI * 2 - 0.6;
            let cheer = this.calmMotion ? 0 : Math.abs(Math.sin(this.clock * 6 + <f64>i)) * 5;
            this.drawMonkey(r, m, this.sim.treeX + Math.cos(t) * 38, this.sim.treeY + Math.sin(t) * 29 - cheer, 0.8);
        }
    }

    private drawVines(r: Renderer): void {
        let n = this.sim.pieces.length;
        for (let pass = 0; pass < 2; pass++) {
            for (let i = 0; i < n; i++) this.drawVine(r, this.sim.pieces[i], pass, false);
            let k = this.sim.stroke;
            if (k != null) this.drawVine(r, k, pass, true);
        }
    }

    private drawVine(r: Renderer, vine: Piece, pass: i32, fresh: bool): void {
        let n = vine.n;
        if (n < 2) return;
        let p = new Path();
        p.moveTo(v(vine.xs[0], vine.ys[0]));
        for (let i = 1; i < n; i++) p.lineTo(v(vine.xs[i], vine.ys[i]));
        if (pass == 0) {
            r.save();
            r.transform(Mat2D.withTranslation(5, 9));
            this.stroke(r, p, 0x34503E8C, 5);
            r.restore();
            return;
        }
        let buds = new Path();
        // Where the last test pulled hard: an amber run, then red with hatching.
        let hard = new Path();
        let over = new Path();
        let ticks = new Path();
        let anyHard = false;
        let anyOver = false;
        for (let i = 1; i < n; i++) {
            let x = vine.xs[i];
            let y = vine.ys[i];
            let a = vine.load[i];
            if (a > 0.72) {
                let to = a > 1 ? over : hard;
                line(to, vine.xs[i - 1], vine.ys[i - 1], x, y);
                if (a > 1) {
                    anyOver = true;
                    let t = Math.atan2(vine.ys[i] - vine.ys[i - 1], x - vine.xs[i - 1]) + 1.2;
                    line(ticks, x - Math.cos(t) * 7, y - Math.sin(t) * 7, x + Math.cos(t) * 7, y + Math.sin(t) * 7);
                } else anyHard = true;
            } else if (i % 5 == 2 && i < n - 1) {
                let t = Math.atan2(vine.ys[i] - vine.ys[i - 1], x - vine.xs[i - 1]) + (i % 10 < 5 ? 0.9 : -0.9);
                leaf(buds, x, y, t, 11, 4);
            }
        }
        this.stroke(r, p, PAPER, 9);
        this.stroke(r, buds, INK, 2.2);
        this.stroke(r, p, INK, 6.4);
        this.stroke(r, p, fresh ? 0xFF8FD15A : 0xFF6CBB3C, 3.7);
        this.paint(r, buds, 0xFF9BD84E);
        if (anyHard) this.stroke(r, hard, 0xFFF5B22E, 3.7);
        if (anyOver) {
            this.stroke(r, ticks, 0xFFB3263F, 1.8);
            this.stroke(r, over, 0xFFE33B52, 3.7);
        }
        // Loose ends show as buds, so a gap is easy to spot.
        for (let e = 0; e < 2; e++) {
            let k = e == 0 ? 0 : n - 1;
            r.save();
            this.place(r, vine.xs[k], vine.ys[k], 4.6, 4.6);
            this.stroke(r, this.dot, INK, 0.6);
            this.paint(r, this.dot, 0xFFCDEB8B);
            r.restore();
        }
    }

    // A cross where the last test went wrong, and why.
    private drawTrouble(r: Renderer): void {
        let sim = this.sim;
        if (sim.why == Why.none) return;
        let x = sim.whyX;
        let y = sim.whyY;
        let p = new Path();
        line(p, x - 8, y - 8, x + 8, y + 8);
        line(p, x + 8, y - 8, x - 8, y + 8);
        this.stroke(r, p, PAPER, 10);
        this.stroke(r, p, INK, 6.5);
        this.stroke(r, p, 0xFFE33B52, 3.6);
        let words = "Too fast for this bend";
        if (sim.why == Why.slow) words = "Ran out of speed";
        else if (sim.why == Why.short) words = "Nothing to land on";
        else if (sim.why == Why.snapped) words = "Too slow past the trap";
        this.outlined(r, 7, words, Math.max(86, Math.min(PAGE_W - 86, x)), y < 60 ? y + 26 : y - 24, false);
    }

    private drawLesson(r: Renderer): void {
        let sim = this.sim;
        let t = this.calmMotion ? 1 : Math.min(1, (this.clock * 0.35 % 1) * 1.35);
        let p = new Path();
        let x = 0.0;
        let y = 0.0;
        for (let i = 0; i <= <i32>(t * 40); i++) {
            let f = <f64>i / 40;
            x = sim.postX + (sim.treeX - sim.postX) * f * f + Math.sin(f * 9) * 22 * (1 - f);
            y = sim.postY + (sim.treeY - 20 - sim.postY) * f;
            circle(p, x, y, 2.5);
        }
        this.stroke(r, p, PAPER, 3);
        this.paint(r, p, TEAL);
        r.save();
        this.place(r, x, y, 11, 11);
        this.paint(r, this.dot, 0x6614807F);
        this.stroke(r, this.dot, TEAL, 0.2);
        r.restore();
    }

    // Speed lines
    private drawRush(r: Renderer, m: Rider): void {
        let p = m.piece;
        let h = m.mood == Mood.air ? Math.atan2(m.vy, m.vx) : p != null ? p.heading(m.s) + (m.v < 0 ? Math.PI : 0) : 0;
        let far = (m.speed - 100) * 0.4;
        let lines = new Path();
        for (let i = -1; i <= 1; i++) {
            let a = m.x - Math.cos(h) * 18 - Math.sin(h) * <f64>i * 9;
            let b = m.y - m.z + 14 - Math.sin(h) * 18 + Math.cos(h) * <f64>i * 9;
            line(lines, a, b, a - Math.cos(h) * far, b - Math.sin(h) * far);
        }
        this.stroke(r, lines, 0x886A55B5, 1.8);
    }

    private drawBanana(r: Renderer, b: Banana): void {
        let bob = this.calmMotion ? 0 : Math.sin(this.clock * 3 + b.x) * 1.6;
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

    private drawMonkey(r: Renderer, m: Rider, x: f64, y: f64, size: f64): void {
        let still = this.calmMotion;
        let ride = m.mood == Mood.ride;
        let air = m.mood == Mood.air;
        let fell = m.mood == Mood.fallen;
        let scared = m.mood == Mood.held ? true : fell ? true : air ? !m.leapt : ride ? m.strain > 0.02 || m.why == Why.slow : false;
        let beat = still ? 0.6 : this.clock * 7 + <f64>m.index;
        let swing = Math.sin(beat);
        if (m.z > 1) {
            r.save();
            this.place(r, x + m.z * 0.25, y + 11 * size + m.z * 0.25, 8, 3.4);
            this.paint(r, this.dot, 0x44503E8C);
            r.restore();
        }
        let turn = 0.0;
        let lift = m.z;
        if (fell) turn = still ? 0 : m.age * 11;
        else if (ride) {
            // Hanging by both hands: the faster it goes, the further it streams out behind.
            let pull = Math.max(-1.15, Math.min(1.15, m.speed / 150)) * m.facing;
            turn = still ? 0 : pull + Math.sin(m.age * 9) * 0.1;
            lift -= 22;
        } else if (air) turn = still ? 0 : m.facing * (m.leapt ? 0.5 : m.age * 9);
        else if (m.mood == Mood.held) turn = still ? 0 : Math.sin(this.clock * 20) * 0.16;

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
        } else if (m.mood == Mood.held || fell || air || m.mood == Mood.home) {
            line(limbs, -4, 1, -11, -10 + swing * 3);
            line(limbs, 4, 1, 11, -10 - swing * 3);
            line(limbs, -2.5, 9, -4, 13);
            line(limbs, 2.5, 9, 4, 13);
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
        if (m.index == SLEEPY && m.mood == Mood.waiting) this.stroke(r, this.shutEyes, INK, 1.4);
        else this.paint(r, this.eyes, INK);
        if (scared) this.paint(r, this.gasp, 0xFF8E2F3E);
        else this.stroke(r, this.grin, INK, 1.4);
        if (m.index == SLEEPY) {
            this.stroke(r, this.cap, INK, 2.4);
            this.paint(r, this.cap, 0xFF8FC7E8);
        }
        r.restore();
    }

    private outlined(r: Renderer, slot: i32, words: string, x: f64, y: f64, warm: bool): void {
        let back = this.outlines[slot];
        for (let i = 0; i < 4; i++) back.draw(r, words, x + (i % 2 == 0 ? -1.3 : 1.3), y + (i < 2 ? -1.3 : 1.3), 0.5);
        (warm ? this.warm : this.cold)[slot].draw(r, words, x, y, 0.5);
    }

    private drawShout(r: Renderer, slot: i32, s: Shout): void {
        let long = s.thought ? 1.9 : 1.0;
        let t = s.age / long;
        let room = s.thought ? 96.0 : 48.0;
        let x = Math.max(room, Math.min(PAGE_W - room, s.x));
        let y = Math.max(16, s.y - (this.calmMotion ? 8 : (s.thought ? 14 : 22) * t));
        r.save();
        r.modulateOpacity(<f32>Math.min(1, (1 - t) * 4));
        this.outlined(r, slot, s.words, x, y, s.warm);
        r.restore();
        if (s.warm || s.age > 0.3 || this.calmMotion) return;
        r.save();
        let k = 12 + s.age * 60;
        this.place(r, s.x, s.y + 22, k, k);
        this.stroke(r, this.spark, 0xFFC93A5B, 3 / k);
        r.restore();
    }

    private drawTray(r: Renderer): void {
        let sim = this.sim;
        let build = sim.phase == Phase.build;
        this.titleText!.draw(r, "Page " + (sim.page + 1).toString() + " of " + PAGE_COUNT.toString(), this.title.x, this.title.cy, 0);
        this.motionText!.draw(r, this.calmMotion ? "Motion: less" : "Motion: full", this.wide ? this.motion.x : this.motion.x + this.motion.w, this.motion.cy, this.wide ? 0 : 1);
        this.stroke(r, this.turnPath, 0xAA5B5568, 1.2);
        this.turnText!.draw(r, sim.page + 1 < PAGE_COUNT ? "Next page" : "First page", this.turnPage.cx, this.turnPage.cy, 0.5);
        this.hint!.draw(r, this.noteAge < 2.2 ? this.note : this.advice(), this.hintX, this.hintY, 0.5, this.hintRoom);

        let bar = this.bar;
        let share = sim.left / sim.supply;
        this.paint(r, this.barPath, 0xFFFFFAEB);
        r.save();
        r.clipPath(this.barPath);
        let level = new Path();
        box(level, new Rect(bar.x, bar.y, bar.w * share, bar.h), 0);
        this.paint(r, level, 0xFFB5DE86);
        r.restore();
        this.stroke(r, this.barPath, INK, 1.5);
        this.barText!.draw(r, "Vine left: " + (<i32>Math.round(share * 100)).toString() + "%", bar.x + 14, bar.cy, 0);
        if (sim.best > 0) this.speedText!.draw(r, "Best thrill " + tenth(sim.best), bar.x + bar.w - 14, bar.cy, 1);

        for (let i = 0; i < 3; i++) {
            let b = this.tools[i];
            let on = i == 0 ? !this.rubbing : i == 1 ? this.rubbing : false;
            let dim = i == 2 ? !sim.canUndo : false;
            this.paint(r, this.toolPaths[i], on ? 0xFFFFFAEB : 0x99F8F0DB);
            this.stroke(r, this.toolPaths[i], on ? INK : 0x885B5568, on ? 2.8 : 1.1);
            r.save();
            if (dim) r.modulateOpacity(0.4);
            this.drawTool(r, i, b.cx, b.y + b.h * 0.34);
            this.toolTexts[i].draw(r, i == 0 ? "Draw" : i == 1 ? "Rub out" : "Undo", b.cx, b.y + b.h * 0.74, 0.5, b.w - 6);
            r.restore();
        }
        let ready = build ? sim.proven : false;
        let pulse = ready && !this.calmMotion ? 0.5 + 0.5 * Math.sin(this.clock * 5) : 0;
        this.paint(r, this.toolPaths[3], build ? (ready ? Color.lerp(0xFF14807F, 0xFF1FA08F, <f32>pulse) : PLUM) : 0xFF8A4A5C);
        this.stroke(r, this.toolPaths[3], INK, 1.8);
        this.goText!.draw(r, build ? (ready ? "Open the ride!" : "Test ride") : (sim.phase == Phase.test ? "Stop" : "Change the ride"), this.tools[3].cx, this.tools[3].cy, 0.5, this.tools[3].w - 12);
    }

    private drawTool(r: Renderer, i: i32, x: f64, y: f64): void {
        let p = new Path();
        if (i == 0) {
            p.moveTo(v(x - 14, y + 6));
            p.cubicTo(v(x - 6, y - 16), v(x + 4, y + 16), v(x + 14, y - 6));
            this.stroke(r, p, INK, 6);
            this.stroke(r, p, 0xFF6CBB3C, 3.4);
        } else if (i == 1) {
            p.moveTo(v(x - 12, y + 3));
            p.lineTo(v(x + 1, y - 9));
            p.lineTo(v(x + 12, y + 1));
            p.lineTo(v(x - 1, y + 11));
            p.close();
            this.stroke(r, p, INK, 2.6);
            this.paint(r, p, 0xFFF3A0A8);
        } else {
            p.moveTo(v(x + 9, y + 8));
            p.cubicTo(v(x + 15, y - 8), v(x - 2, y - 12), v(x - 10, y - 2));
            p.moveTo(v(x - 11, y - 10));
            p.lineTo(v(x - 11, y - 1));
            p.lineTo(v(x - 2, y - 1));
            this.stroke(r, p, INK, 2.8);
        }
    }

    private advice(): string {
        let sim = this.sim;
        if (this.card) return "";
        if (sim.phase == Phase.test) return "Will it work?";
        if (sim.phase == Phase.open) return sim.finished ? this.names[sim.page] : "Riders home: " + sim.home.toString();
        if (sim.strokes == 0) return sim.page == 0 ? "Draw a vine from the flag to the tree" : sim.page == 1 ? "Hedges cut a vine. Go fast to leap the gap" : "The tree is uphill. You will need a run-up";
        if (sim.starter() == null) return "Start the vine at the flag";
        if (sim.proven) return "It works! Open it, or make it wilder";
        if (sim.why == Why.bend) return "Make that bend wider, or arrive slower";
        if (sim.why == Why.slow) return "Down the page is downhill. Drop further first";
        if (sim.why == Why.short) return "Bring the next vine closer, or go faster";
        if (sim.why == Why.snapped) return "Traps miss fast monkeys";
        return "Down the page is downhill. Send Bean to test it";
    }

    private drawCard(r: Renderer): void {
        let sim = this.sim;
        let b = this.panel;
        this.paint(r, this.panelPath, PAPER);
        this.stroke(r, this.panelPath, INK, 2);
        this.headText!.draw(r, this.names[sim.page], b.cx, b.y + 28, 0.5, b.w - 36);
        this.wordText!.draw(r, this.verdict() + "  (Tap the name to change it)", b.cx, b.y + 58, 0.5, b.w - 36);
        const marks: StaticArray<string> = ["Thrill", "Scare", "Queasy", "Got home"];
        for (let i = 0; i < 4; i++) {
            let x = b.x + b.w * (0.125 + 0.25 * <f64>i);
            let n = i == 0 ? sim.thrill : i == 1 ? sim.scare : sim.queasy;
            this.markTexts[i].draw(r, i == 3 ? sim.home.toString() + "/" + TROOP.toString() : tenth(n), x, b.y + 98, 0.5);
            this.markNames[i].draw(r, marks[i], x, b.y + 122, 0.5);
            let bar = new Path();
            line(bar, x - 28, b.y + 142, x + 28, b.y + 142);
            this.stroke(r, bar, 0xFFE0D1AD, 7);
            let share = i == 3 ? <f64>sim.home / TROOP : n / 10;
            if (share <= 0.01) continue;
            let part = new Path();
            line(part, x - 28, b.y + 142, x - 28 + 56 * share, b.y + 142);
            this.stroke(r, part, i == 0 ? 0xFFF98B3C : i == 1 ? 0xFFD13C58 : i == 2 ? 0xFF7FB34A : TEAL, 7);
        }
        this.paint(r, this.firstPath, PLUM);
        this.stroke(r, this.firstPath, INK, 1.6);
        this.firstText!.draw(r, "Watch it run", this.first.cx, this.first.cy, 0.5, this.first.w - 12);
        this.stroke(r, this.secondPath, INK, 1.4);
        this.secondText!.draw(r, "Make it wilder", this.second.cx, this.second.cy, 0.5, this.second.w - 12);
    }

    private verdict(): string {
        let sim = this.sim;
        if (sim.home < 4) return "A disaster. They loved it.";
        if (sim.queasy > 7.5) return "Bring a bucket.";
        if (sim.thrill < 2.5) return "Gentle. Very gentle.";
        if (sim.thrill < 4.5) return "A good day out.";
        if (sim.thrill < 6.5) return "Properly thrilling!";
        if (sim.thrill < 8.5) return "Wild!";
        return "Legendary!";
    }
}

function tenth(n: f64): string {
    let k = <i32>Math.round(n * 10);
    return (k / 10).toString() + "." + (k % 10).toString();
}
