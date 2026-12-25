// How plants look. Every plant is a handful of leaves from Ink Roam's sheet
// (art/leaves.png), each with its own moment to unfold. A whole jungle is one
// mesh drawn many times, so it costs one draw however thick it grows.
// Units are points at a cell size of 40, around the cell's middle.
import { Color } from "rive/color";
import { Image, ImageFilter, ImageSampler, ImageWrap, MeshInstances, TriangleBuffer, VertexBuffer } from "rive/image";
import { Mat2D } from "rive/mat2d";
import { Paint, PaintStyle, StrokeCap } from "rive/paint";
import { Path } from "rive/path";
import { Renderer } from "rive/renderer";
import {
    Blade0, Blade1, Blade2, BladeLine, BladeShade, Clover0, Clover1, CloverLine, CloverShade, Daisy0, Daisy1, DaisyLine,
    DaisyShade, Fern0, Fern1, Fern2, FernLine, FernShade, Heart0, Heart1, Heart2, HeartLine, HeartShade,
    Lance1, Lance2, LanceLine, LanceShade, RECTS, Rose0, RoseLine, RoseShade, Tooth0, Tooth1, Tooth2, ToothLine, ToothShade
} from "./leaf_sheet";
import { Rand, v } from "./shapes";
import { Kind } from "./sim";

export const INK: Color = 0xFF2A2740;
export const VIOLET: Color = 0xFF6A55B5;

const VARIANTS: i32 = 6;
const STEMS: StaticArray<Color> = [0xFF4C7A3C, 0xFF2F7F72, 0xFF8E2F56, 0xFF5C8A3C];

// One leaf: which sprite, where it is fixed, where it points and when it opens.
class Leaf {
    constructor(
        public sprite: i32, public line: i32, public shade: i32,
        public x: f64, public y: f64, public turn: f64, public long: f64, public born: f64, public middle: bool = false
    ) {}
}

export class Flora {
    private plants: Array<Array<Leaf>> = [];
    private corners: VertexBuffer = new VertexBuffer();
    private uvs: VertexBuffer = new VertexBuffer();
    private faces: TriangleBuffer = new TriangleBuffer();
    private sampler: ImageSampler = ImageSampler(ImageWrap.clamp, ImageWrap.clamp, ImageFilter.bilinear);
    private stem: Path = new Path();
    private pen: Paint = new Paint()
        ..style = PaintStyle.stroke
        ..cap = StrokeCap.round;

    // The batch being gathered, and how much of it is used.
    private batch: MeshInstances = new MeshInstances(256);
    private used: i32 = 0;

    constructor() {
        for (let kind = 0; kind < 4; kind++) {
            for (let i = 0; i < VARIANTS; i++) {
                let q = new Rand(<u32>(kind * 40 + i * 7 + 3));
                let a: Array<Leaf> = [];
                switch (kind) {
                    case 0: shrub(a, q, i); break;
                    case 1: fern(a, q); break;
                    case 2: bramble(a, q); break;
                    default: lure(a, q, i);
                }
                this.plants.push(a);
            }
        }
        this.corners.add2(v(0, -0.5), v(1, -0.5));
        this.corners.add2(v(1, 0.5), v(0, 0.5));
        this.uvs.add2(v(0, 0), v(1, 0));
        this.uvs.add2(v(1, 1), v(0, 1));
        this.faces.add(0, 1, 2);
        this.faces.add(0, 2, 3);
    }

    private of(kind: Kind, seed: u32): Array<Leaf> {
        return this.plants[<i32>kind * VARIANTS + <i32>(seed % <u32>VARIANTS)];
    }

    begin(): void {
        this.used = 0;
    }

    private put(sprite: i32, x: f64, y: f64, turn: f64, long: f64, middle: bool, opacity: f64): void {
        if (this.used >= this.batch.length) this.batch.resize(this.used * 2 + 64);
        let o = sprite * 4;
        // The sheet is 1280 by 960, so a share of its height is 3/4 of one of its width.
        let tall = long * RECTS[o + 3] * 0.75 / RECTS[o + 2];
        let c = Math.cos(turn);
        let s = Math.sin(turn);
        if (middle) {
            x -= c * long / 2;
            y -= s * long / 2;
        }
        this.batch.set(this.used++,
            Mat2D.values(<f32>(c * long), <f32>(s * long), <f32>(-s * tall), <f32>(c * tall), <f32>x, <f32>y),
            <f32>opacity, 0, v(RECTS[o], RECTS[o + 1]), v(RECTS[o + 2], RECTS[o + 3]));
    }

    // Gathers one plant. `growth` is 0 for a sketch up to 3 for a thicket.
    // Shadows are gathered in a pass of their own, below every leaf.
    add(kind: Kind, seed: u32, growth: f64, wet: bool, x: f64, y: f64, size: f64, lean: f64, shadow: bool): void {
        let leaves = this.of(kind, seed);
        let turn = <f64>(seed % 63) / 10;
        if (kind == Kind.lure) turn = 0;
        // The sketch shows the bush to come, and fades as the colour comes up.
        let sketch = growth <= 0 ? 1.0 : Math.max(0, 1 - growth / 1.1);
        let whole = 0.7 + 0.3 * Math.min(1, growth / 3);
        let c = Math.cos(turn + lean);
        let s = Math.sin(turn + lean);
        for (let i = 0; i < leaves.length; i++) {
            let a = leaves[i];
            let px = x + (a.x * c - a.y * s) * size;
            let py = y + (a.x * s + a.y * c) * size;
            let open = unfold((growth - a.born) / 0.55);
            let way = a.turn + turn + lean + (1 - open) * 0.5;
            if (shadow) {
                if (open > 0.05) this.put(a.shade, px + 4 * size, py + 7 * size, way, a.long * whole * open * size, a.middle, Math.min(1, open));
                continue;
            }
            if (sketch > 0.02 && a.born < 1.9) {
                this.put(a.line, px, py, a.turn + turn, a.long * 0.72 * size, a.middle, sketch * (wet ? 1 : 0.85));
            }
            if (open > 0.02) this.put(a.sprite, px, py, way, a.long * whole * open * size, a.middle, Math.min(1, open * 2));
        }
    }

    flush(r: Renderer, sheet: Image): void {
        if (this.used == 0) return;
        this.batch.resize(this.used);
        r.drawImageMeshInstanced(sheet, this.sampler, this.corners, this.uvs, this.faces, this.batch);
    }

    // The runner a plant came along, drawn as far as it has grown.
    runner(r: Renderer, kind: Kind, x0: f64, y0: f64, x1: f64, y1: f64, seed: u32, growth: f64): void {
        let t = Math.min(1, 0.15 + growth * 1.6);
        let bow = seed % 2 == 0 ? 7.0 : -7.0;
        let dx = x1 - x0;
        let dy = y1 - y0;
        let far = Math.max(1, Math.hypot(dx, dy));
        this.stem = new Path();
        this.stem.moveTo(v(x0, y0));
        for (let i = 1; i <= 6; i++) {
            let f = <f64>i / 6 * t;
            let side = Math.sin(f * Math.PI) * bow;
            this.stem.lineTo(v(x0 + dx * f - dy / far * side, y0 + dy * f + dx / far * side));
        }
        this.pen.color = INK;
        this.pen.thickness = 4.4;
        r.drawPath(this.stem, this.pen);
        this.pen.color = STEMS[kind];
        this.pen.thickness = 2.4;
        r.drawPath(this.stem, this.pen);
    }
}

// 0 to 1 with a small overshoot, like a leaf springing flat.
function unfold(t: f64): f64 {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    let u = t - 1;
    return u * u * (2.2 * u + 1.2) + 1;
}

// Broad leaves in three layers. The first out are the small bright ones on top.
function shrub(a: Array<Leaf>, q: Rand, variant: i32): void {
    const sprites: StaticArray<i32> = [Heart0, Tooth0, Lance1, Heart1, Tooth1, Lance2, Heart2, Tooth2, Lance2];
    const lines: StaticArray<i32> = [HeartLine, ToothLine, LanceLine];
    const shades: StaticArray<i32> = [HeartShade, ToothShade, LanceShade];
    let form = variant % 3;
    for (let ring = 0; ring < 3; ring++) {
        let n = ring == 0 ? 7 : (ring == 1 ? 5 : 3);
        for (let i = 0; i < n; i++) {
            let turn = <f64>i / n * Math.PI * 2 + <f64>ring * 0.5 + q.between(-0.2, 0.2);
            let out = ring == 0 ? 7.0 : (ring == 1 ? 3.5 : 0.5);
            let long = (ring == 0 ? 21 : (ring == 1 ? 18 : 14)) * q.between(0.9, 1.12) * (form == 0 ? 1.0 : 1.25);
            let born = ring == 2 ? 0.1 + 0.2 * <f64>i : (ring == 1 ? 0.8 + 0.16 * <f64>i : 1.6 + 0.12 * <f64>i);
            a.push(new Leaf(sprites[ring * 3 + form], lines[form], shades[form],
                Math.cos(turn) * out, Math.sin(turn) * out, turn, long, born));
        }
    }
}

// Long fronds all round, with light showing between them.
function fern(a: Array<Leaf>, q: Rand): void {
    for (let i = 0; i < 9; i++) {
        let top = i > 5;
        let n = top ? 3 : 6;
        let turn = <f64>i / n * Math.PI * 2 + (top ? 0.5 : 0) + q.between(-0.16, 0.16);
        let long = (top ? 22 : 31) * q.between(0.9, 1.08);
        a.push(new Leaf(top ? Fern2 : (i % 2 == 0 ? Fern0 : Fern1), FernLine, FernShade,
            Math.cos(turn), Math.sin(turn), turn, long, top ? 0.1 + 0.22 * <f64>(i - 6) : 0.9 + 0.24 * <f64>i));
    }
}

// Folded red blades, all points: the one plant with no soft edge.
function bramble(a: Array<Leaf>, q: Rand): void {
    for (let i = 0; i < 10; i++) {
        let top = i > 5;
        let n = top ? 4 : 6;
        let turn = <f64>i / n * Math.PI * 2 + (top ? 0.4 : 0) + q.between(-0.14, 0.14);
        let long = (top ? 21 : 29) * q.between(0.9, 1.08);
        a.push(new Leaf(top ? (i % 2 == 0 ? Blade2 : Blade1) : (i % 2 == 0 ? Blade0 : Blade1), BladeLine, BladeShade,
            Math.cos(turn) * 1.5, Math.sin(turn) * 1.5, turn, long, top ? 0.1 + 0.2 * <f64>(i - 6) : 0.95 + 0.22 * <f64>i));
    }
}

// A big flower held over a ring of clover.
function lure(a: Array<Leaf>, q: Rand, variant: i32): void {
    for (let i = 0; i < 6; i++) {
        let turn = <f64>i / 6 * Math.PI * 2 + q.between(-0.2, 0.2);
        let out = i % 2 == 0 ? 13.0 : 11.0;
        a.push(new Leaf(i % 2 == 0 ? Clover0 : Clover1, CloverLine, CloverShade,
            Math.cos(turn) * out, 2 + Math.sin(turn) * out * 0.9, turn, 17, i % 2 == 0 ? 0.1 + 0.1 * <f64>i : 1.2 + 0.2 * <f64>i, true));
    }
    let rose = variant % 3 == 2;
    a.push(new Leaf(rose ? Rose0 : (variant % 3 == 0 ? Daisy0 : Daisy1), rose ? RoseLine : DaisyLine, rose ? RoseShade : DaisyShade,
        0, -2, q.between(-0.4, 0.4), 28, 0.75, true));
    a.push(new Leaf(rose ? Rose0 : Daisy0, rose ? RoseLine : DaisyLine, rose ? RoseShade : DaisyShade,
        11 * (variant % 2 == 0 ? 1 : -1), 9, 0.3, 15, 2.2, true));
}
