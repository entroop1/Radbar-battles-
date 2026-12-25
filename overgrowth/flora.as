// How each plant looks at each stage. Shapes are built once and drawn with a
// transform. Units are points at a cell size of 40, around the cell's middle.
import { Color } from "rive/color";
import { Mat2D } from "rive/mat2d";
import { Paint, PaintStyle, StrokeCap, StrokeJoin } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import { Kind } from "./sim";
import { circle, halftone, leaf, line, Rand, v } from "./shapes";

export const INK: Color = 0xFF2A2740;
export const PENCIL: Color = 0xFF8A8478;
export const VIOLET: Color = 0xFF6A55B5;

const VARIANTS: i32 = 3;

class Art {
    stem: Path = new Path();
    mass: Path = new Path();
    light: Path = new Path();
    detail: Path = new Path();
    bloom: Path = new Path();
    dots: Path = new Path();
}

class Palette {
    constructor(
        public stem: Color, public mass: Color, public light: Color, public bloom: Color, public dots: Color
    ) {}
}

export class Flora {
    private art: Array<Art> = [];
    private shades: Array<Path> = [];
    private palettes: Array<Palette> = [
        new Palette(0xFF5C7A3A, 0xFF3B7A4C, 0xFF86BC62, 0, 0),
        new Palette(0xFF3E7F7A, 0xFF57AE98, 0xFF8FD0B4, 0, 0),
        new Palette(0xFF9A3F63, 0xFF63703F, 0, 0, 0xFFC93A5B),
        new Palette(0xFF5C7A3A, 0xFF6C9A4C, 0, 0xFFF08A5D, 0xFFFFD35C),
    ];
    private fill: Paint = new Paint();
    private pen: Paint = new Paint()
        ..style = PaintStyle.stroke
        ..join = StrokeJoin.round
        ..cap = StrokeCap.round;

    constructor() {
        for (let kind = 0; kind < 4; kind++) {
            for (let stage = 1; stage <= 3; stage++) {
                for (let i = 0; i < VARIANTS; i++) {
                    let q = new Rand(<u32>(kind * 100 + stage * 10 + i + 3));
                    let a = new Art();
                    switch (kind) {
                        case 0: shrub(a, stage, q); break;
                        case 1: fern(a, stage, q); break;
                        case 2: bramble(a, stage, q); break;
                        default: lure(a, stage, q);
                    }
                    this.art.push(a);
                }
            }
        }
        for (let stage = 1; stage <= 3; stage++) {
            let p = new Path();
            halftone(p, stage == 1 ? 9 : (stage == 2 ? 17 : 25), stage == 1 ? 6 : (stage == 2 ? 11 : 17));
            this.shades.push(p);
        }
    }

    private of(kind: Kind, stage: i32, seed: u32): Art {
        return this.art[(<i32>kind * 3 + max(stage, 1) - 1) * VARIANTS + <i32>(seed % <u32>VARIANTS)];
    }

    private outline(r: Renderer, p: Path, color: Color, wide: f64): void {
        if (p.length == 0) return;
        this.pen.color = color;
        this.pen.thickness = <f32>wide;
        r.drawPath(p, this.pen);
    }

    private paint(r: Renderer, p: Path, color: Color): void {
        if (p.length == 0) return;
        this.fill.color = color;
        r.drawPath(p, this.fill);
    }

    shade(r: Renderer, stage: i32, x: f64, y: f64, scale: f64): void {
        if (stage == 0) return;
        r.save();
        r.transform(Mat2D.withScaleAndTranslation(<f32>scale, <f32>scale, <f32>(x + 6), <f32>(y + 11)));
        this.paint(r, this.shades[stage - 1], Color.withAlpha(VIOLET, 105));
        r.restore();
    }

    // Stage 0 is the sketch: pencil when dry, ink with a first wash when wet.
    draw(r: Renderer, kind: Kind, stage: i32, seed: u32, wet: bool, x: f64, y: f64, scale: f64, lean: f64): void {
        let flip = (seed >>> 4) % 2 == 0 ? 1.0 : -1.0;
        r.save();
        r.transform(Mat2D.withTranslation(<f32>x, <f32>y));
        if (lean != 0) r.transform(Mat2D.withRotation(<f32>lean));
        r.transform(Mat2D.withScale(<f32>(scale * flip), <f32>scale));
        let c = this.palettes[kind];
        if (stage == 0) {
            let a = this.of(kind, 2, seed);
            if (wet) {
                this.paint(r, a.mass, Color.withAlpha(c.mass, 70));
                this.paint(r, a.bloom, Color.withAlpha(c.bloom, 90));
            }
            let color = wet ? Color.withAlpha(INK, 190) : Color.withAlpha(PENCIL, 200);
            this.outline(r, a.stem, color, 0.9);
            this.outline(r, a.mass, color, 0.8);
            this.outline(r, a.bloom, color, 0.9);
            this.outline(r, a.dots, color, 0.8);
        } else {
            let a = this.of(kind, stage, seed);
            let thin = kind == Kind.fern;
            // No two plants are mixed from quite the same green.
            let mass = Color.lerp(c.mass, (seed >>> 6) % 2 == 0 ? 0xFF2C6A66 : 0xFF8A9A3C, <f32>((seed >>> 7) % 5) * 0.055);
            this.outline(r, a.mass, INK, thin ? 2.2 : 2.6);
            this.outline(r, a.stem, INK, thin ? 3.6 : 4.6);
            this.paint(r, a.mass, mass);
            this.outline(r, a.stem, c.stem, thin ? 1.7 : 2.4);
            this.paint(r, a.light, c.light);
            this.outline(r, a.detail, Color.withAlpha(INK, 125), 0.7);
            this.outline(r, a.bloom, INK, 2.4);
            this.paint(r, a.bloom, c.bloom);
            this.outline(r, a.dots, INK, 1.8);
            this.paint(r, a.dots, c.dots);
        }
        r.restore();
    }
}

// Two seed leaves on a short stalk; every plant starts from something like it.
function sprout(a: Art, q: Rand, leaves: i32, long: f64, wide: f64): void {
    a.stem.moveTo(v(0, 8));
    a.stem.quadTo(v(q.between(-2, 2), 2), v(0, -1));
    for (let i = 0; i < leaves; i++) {
        let turn = -Math.PI / 2 + (<f64>i - <f64>(leaves - 1) / 2) * 1.05 + q.between(-0.12, 0.12);
        leaf(a.mass, 0, 0, turn, long, wide);
        line(a.detail, Math.cos(turn) * 2, Math.sin(turn) * 2, Math.cos(turn) * long * 0.7, Math.sin(turn) * long * 0.7);
    }
}

// A dome of leaves that closes over its cell at the last stage.
function shrub(a: Art, stage: i32, q: Rand): void {
    if (stage == 1) {
        sprout(a, q, 3, 12, 4.4);
        return;
    }
    let big = stage == 3;
    let r = big ? 17.0 : 10.0;
    let y = big ? -3.0 : -1.0;
    circle(a.mass, 0, y, r);
    let n = big ? 15 : 10;
    for (let i = 0; i < n; i++) {
        let t = <f64>i / n * Math.PI * 2 + q.between(-0.12, 0.12);
        leaf(a.mass, Math.cos(t) * r * 0.75, y + Math.sin(t) * r * 0.75, t + q.between(-0.3, 0.3),
            (big ? 14 : 9.5) * q.between(0.85, 1.15), big ? 4.6 : 3.6);
    }
    // Lit leaves gather up and to the left, away from the shadow.
    let m = big ? 13 : 6;
    for (let i = 0; i < m; i++) {
        let t = <f64>i * 2.4;
        let d = r * 0.85 * Math.sqrt((<f64>i + 0.4) / m);
        let x = Math.cos(t) * d - r * 0.18;
        let ly = y + Math.sin(t) * d - r * 0.22;
        let turn = t + q.between(-0.4, 0.4);
        let long = (big ? 9.5 : 7.5) * q.between(0.85, 1.15);
        leaf(a.light, x, ly, turn, long, big ? 3.9 : 3.2);
        line(a.detail, x + Math.cos(turn) * long * 0.2, ly + Math.sin(turn) * long * 0.2,
            x + Math.cos(turn) * long * 0.8, ly + Math.sin(turn) * long * 0.8);
    }
}

// Long arching fronds, open enough to walk under.
function fern(a: Art, stage: i32, q: Rand): void {
    let n = stage == 1 ? 3 : (stage == 2 ? 6 : 8);
    let reach = stage == 1 ? 12.0 : (stage == 2 ? 18.0 : 26.0);
    let pairs = stage == 1 ? 3 : (stage == 2 ? 4 : 5);
    for (let i = 0; i < n; i++) {
        let t = stage == 1 ? -Math.PI / 2 + (<f64>i - 1) * 0.8 : <f64>i / n * Math.PI * 2 + q.between(-0.12, 0.12);
        let long = reach * q.between(0.9, 1.05);
        let bend = q.between(0.25, 0.45) * (i % 2 == 0 ? 1 : -1);
        let px = 0.0;
        let py = 0.0;
        a.stem.moveTo(v(0, 0));
        for (let k = 1; k <= pairs; k++) {
            let f = <f64>k / pairs;
            let turn = t + bend * f;
            // Leaflets sit on the frond and shorten towards its tip.
            let size = (stage == 1 ? 5.5 : (stage == 2 ? 7.5 : 9.5)) * (1.05 - f * 0.6);
            if (k > 1 || stage == 1) {
                leaf(a.mass, px, py, turn + 0.95, size, size * 0.3);
                leaf(a.mass, px, py, turn - 0.95, size, size * 0.3);
                leaf(a.light, px, py, turn - 0.95, size * 0.8, size * 0.13);
            }
            px += Math.cos(turn) * long / pairs;
            py += Math.sin(turn) * long / pairs;
            a.stem.lineTo(v(px, py));
            if (k == pairs) leaf(a.mass, px - Math.cos(turn) * 2, py - Math.sin(turn) * 2, turn, size * 1.7, size * 0.42);
        }
    }
}

// Looping canes with thorns: all lines and points where the others are leaves.
function bramble(a: Art, stage: i32, q: Rand): void {
    let n = stage == 1 ? 2 : (stage == 2 ? 4 : 6);
    let reach = stage == 1 ? 10.0 : (stage == 2 ? 17.0 : 25.0);
    for (let i = 0; i < n; i++) {
        let t = stage == 1 ? -Math.PI / 2 + (<f64>i - 0.5) * 1.3 : <f64>i / n * Math.PI * 2 + q.between(-0.2, 0.2);
        let curl = i % 2 == 0 ? 1.0 : -1.0;
        let long = reach * q.between(0.9, 1.08);
        let x0 = Math.cos(t + Math.PI) * reach * 0.28;
        let y0 = Math.sin(t + Math.PI) * reach * 0.28;
        let cx = Math.cos(t - curl * 0.75) * long * 0.95;
        let cy = Math.sin(t - curl * 0.75) * long * 0.95;
        let x1 = Math.cos(t + curl * 0.3) * long;
        let y1 = Math.sin(t + curl * 0.3) * long;
        a.stem.moveTo(v(x0, y0));
        a.stem.quadTo(v(cx, cy), v(x1, y1));
        let thorns = stage + 2;
        for (let k = 1; k <= thorns; k++) {
            let f = <f64>k / (thorns + 0.4);
            let g = 1 - f;
            let px = g * g * x0 + 2 * g * f * cx + f * f * x1;
            let py = g * g * y0 + 2 * g * f * cy + f * f * y1;
            let turn = Math.atan2(g * (cy - y0) + f * (y1 - cy), g * (cx - x0) + f * (x1 - cx));
            leaf(a.dots, px, py, turn + (k % 2 == 0 ? 1.3 : -1.3), 5.4, 1.2);
        }
        if (stage > 1) leaf(a.mass, x1, y1, t + curl * 1.3, 8, 3);
    }
}

// One big flower over a few broad leaves.
function lure(a: Art, stage: i32, q: Rand): void {
    if (stage == 1) {
        sprout(a, q, 2, 10, 3.6);
        leaf(a.bloom, 0, 0, -Math.PI / 2, 10, 4);
        return;
    }
    let big = stage == 3;
    let n = big ? 6 : 4;
    for (let i = 0; i < n; i++) {
        let t = <f64>i / n * Math.PI * 2 + 0.4 + q.between(-0.15, 0.15);
        let long = big ? 24.0 : 16.0;
        leaf(a.mass, 0, 2, t, long, big ? 6 : 4.4);
        line(a.detail, 0, 2, Math.cos(t) * long * 0.8, 2 + Math.sin(t) * long * 0.8);
    }
    let petals = big ? 8 : 6;
    for (let i = 0; i < petals; i++) {
        let t = <f64>i / petals * Math.PI * 2 + q.between(-0.08, 0.08);
        leaf(a.bloom, Math.cos(t) * 2, -3 + Math.sin(t) * 2, t, big ? 15 : 10, big ? 6 : 4.6);
    }
    circle(a.dots, 0, -3, big ? 5 : 3.6);
}
