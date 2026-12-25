// How plants look. Every plant is a handful of leaves from Ink Roam's sheet
// (art/leaves.png), each with its own moment to unfold. A whole jungle is one
// mesh drawn many times, so it costs one draw however thick it grows.
// Units are points at a cell size of 40, around the cell's middle.
import { Color } from "rive/color";
import { Image, ImageFilter, ImageSampler, ImageWrap, MeshInstances, TriangleBuffer, VertexBuffer } from "rive/image";
import { Mat2D } from "rive/mat2d";
import { Renderer } from "rive/renderer";
import {
    Blade0, Blade1, Blade2, BladeLine, BladeShade, Clover0, Clover1, CloverLine, CloverShade, Fern0, Fern1, FernLine, FernShade,
    Heart0, Heart1, Heart2, HeartLine, HeartShade, Lance1, Lance2, LanceLine, LanceShade, RECTS, Tooth0, Tooth1, Tooth2,
    ToothLine, ToothShade
} from "./leaf_sheet";
import { Rand, v } from "./shapes";

export const INK: Color = 0xFF2A2740;
export const VIOLET: Color = 0xFF6A55B5;

const VARIANTS: i32 = 6;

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
                    case 1: bramble(a, q); break;
                    case 2: snapper(a, q); break;
                    default: tree(a, q);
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

    private of(kind: i32, seed: u32): Array<Leaf> {
        return this.plants[kind * VARIANTS + <i32>(seed % <u32>VARIANTS)];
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
    add(kind: i32, seed: u32, growth: f64, x: f64, y: f64, size: f64, lean: f64, shadow: bool): void {
        let leaves = this.of(kind, seed);
        let turn = <f64>(seed % 63) / 10;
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
                this.put(a.line, px, py, a.turn + turn, a.long * 0.72 * size, a.middle, sketch * 0.9);
            }
            if (open > 0.02) this.put(a.sprite, px, py, way, a.long * whole * open * size, a.middle, Math.min(1, open * 2));
        }
    }

    flush(r: Renderer, sheet: Image): void {
        if (this.used == 0) return;
        this.batch.resize(this.used);
        r.drawImageMeshInstanced(sheet, this.sampler, this.corners, this.uvs, this.faces, this.batch);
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

// A low mat of clover. The jaws are drawn over it, as they move.
function snapper(a: Array<Leaf>, q: Rand): void {
    for (let i = 0; i < 7; i++) {
        let turn = <f64>i / 7 * Math.PI * 2 + q.between(-0.2, 0.2);
        a.push(new Leaf(i % 2 == 0 ? Clover0 : Clover1, CloverLine, CloverShade,
            Math.cos(turn) * 16, Math.sin(turn) * 15, turn, 17, 0.1 + 0.2 * <f64>i, true));
    }
}

// The fruit tree's crown: ferns under two rings of heart leaves.
function tree(a: Array<Leaf>, q: Rand): void {
    for (let i = 0; i < 10; i++) {
        let turn = <f64>i / 10 * Math.PI * 2 + q.between(-0.1, 0.1);
        a.push(new Leaf(i % 2 == 0 ? Fern0 : Fern1, FernLine, FernShade, Math.cos(turn) * 22, Math.sin(turn) * 18, turn, 36, 0));
    }
    for (let ring = 0; ring < 3; ring++) {
        let n = ring == 0 ? 12 : (ring == 1 ? 9 : 5);
        for (let i = 0; i < n; i++) {
            let turn = <f64>i / <f64>n * Math.PI * 2 + <f64>ring * 0.4 + q.between(-0.12, 0.12);
            let out = ring == 0 ? 22.0 : (ring == 1 ? 11.0 : 1.0);
            a.push(new Leaf(ring == 0 ? Heart0 : (ring == 1 ? Heart1 : Heart2), HeartLine, HeartShade,
                Math.cos(turn) * out, Math.sin(turn) * out * 0.85, turn, ring == 2 ? 20 : 25, 0));
        }
    }
}
