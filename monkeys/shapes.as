// Small path builders shared by everything that is drawn. Every closed shape
// winds clockwise, so many can share one path without cutting holes.
import { Path } from "rive/path";
import { Vector } from "rive/vector";

export function v(x: f64, y: f64): Vector {
    return Vector.xy(<f32>x, <f32>y);
}

export class Rand {
    constructor(public state: u32) {
        this.state = state * 2654435761 + 97;
    }

    next(): f64 {
        let r = this.state;
        r ^= r << 13;
        r ^= r >>> 17;
        r ^= r << 5;
        this.state = r;
        return <f64>(r >>> 8) / 16777216.0;
    }

    between(low: f64, high: f64): f64 {
        return low + (high - low) * this.next();
    }
}

export class Rect {
    constructor(public x: f64 = 0, public y: f64 = 0, public w: f64 = 0, public h: f64 = 0) {}

    has(px: f64, py: f64): bool {
        return px >= this.x && py >= this.y && px <= this.x + this.w && py <= this.y + this.h;
    }

    get cx(): f64 {
        return this.x + this.w / 2;
    }

    get cy(): f64 {
        return this.y + this.h / 2;
    }
}

export function circle(p: Path, x: f64, y: f64, r: f64): void {
    ellipse(p, x, y, r, r);
}

export function ellipse(p: Path, x: f64, y: f64, rx: f64, ry: f64): void {
    const k = 0.5523;
    p.moveTo(v(x + rx, y));
    p.cubicTo(v(x + rx, y + ry * k), v(x + rx * k, y + ry), v(x, y + ry));
    p.cubicTo(v(x - rx * k, y + ry), v(x - rx, y + ry * k), v(x - rx, y));
    p.cubicTo(v(x - rx, y - ry * k), v(x - rx * k, y - ry), v(x, y - ry));
    p.cubicTo(v(x + rx * k, y - ry), v(x + rx, y - ry * k), v(x + rx, y));
    p.close();
}

// A pointed leaf from its base at x, y out along `angle`.
export function leaf(p: Path, x: f64, y: f64, angle: f64, long: f64, wide: f64): void {
    let c = Math.cos(angle);
    let s = Math.sin(angle);
    p.moveTo(v(x, y));
    p.cubicTo(
        v(x + c * long * 0.25 + s * wide, y + s * long * 0.25 - c * wide),
        v(x + c * long * 0.7 + s * wide * 0.8, y + s * long * 0.7 - c * wide * 0.8),
        v(x + c * long, y + s * long)
    );
    p.cubicTo(
        v(x + c * long * 0.7 - s * wide * 0.8, y + s * long * 0.7 + c * wide * 0.8),
        v(x + c * long * 0.25 - s * wide, y + s * long * 0.25 + c * wide),
        v(x, y)
    );
    p.close();
}

export function line(p: Path, x1: f64, y1: f64, x2: f64, y2: f64): void {
    p.moveTo(v(x1, y1));
    p.lineTo(v(x2, y2));
}

// A rounded box with corners a pen would make, none quite alike.
export function box(p: Path, b: Rect, r: f64, seed: u32 = 0): void {
    let q = new Rand(seed + 5);
    let j = seed == 0 ? 0 : 1.2;
    let x = b.x;
    let y = b.y;
    let w = b.w;
    let h = b.h;
    p.moveTo(v(x + r, y + q.between(-j, j)));
    p.lineTo(v(x + w - r, y + q.between(-j, j)));
    p.quadTo(v(x + w, y), v(x + w + q.between(-j, j), y + r));
    p.lineTo(v(x + w + q.between(-j, j), y + h - r));
    p.quadTo(v(x + w, y + h), v(x + w - r, y + h + q.between(-j, j)));
    p.lineTo(v(x + r, y + h + q.between(-j, j)));
    p.quadTo(v(x, y + h), v(x + q.between(-j, j), y + h - r));
    p.lineTo(v(x + q.between(-j, j), y + r));
    p.quadTo(v(x, y), v(x + r, y));
    p.close();
}

// Dots that thin out towards the rim, like a printed shadow.
export function halftone(p: Path, rx: f64, ry: f64): void {
    const gap = 3.7;
    let n = <i32>Math.ceil(rx / gap) + 1;
    for (let r = -n; r <= n; r++) {
        for (let c = -n; c <= n; c++) {
            let x = (<f64>c + (r % 2 == 0 ? 0 : 0.5)) * gap;
            let y = <f64>r * gap * 0.86;
            let d = Math.sqrt((x / rx) * (x / rx) + (y / ry) * (y / ry));
            if (d < 1) circle(p, x, y, 1.75 * Math.sqrt(1 - d * 0.8));
        }
    }
}
