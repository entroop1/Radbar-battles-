#!/usr/bin/env python3
"""Colours Ink Roam's leaf sheet for Overgrowth: living leaves, pencil sketches and dotted shadows.
Writes art/leaves.png and leaf_sheet.as. Change this file and run it again instead of editing those.

  python3 tools/bake_leaves.py <ink-roam-arcade checkout>

The source sheet holds alpha = shape, red = ink line, green = light, blue = glint. The palette and the
shading follow leafInk() and fsPlants() in Ink Roam's lobby.wgsl."""
import pathlib, sys
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = np.asarray(Image.open(pathlib.Path(sys.argv[1]) / "lobby_leaves.png").convert("RGBA")).astype(np.float32) / 255
UNIT, COLS, ROWS = 160, 8, 6

# Where each shape sits in the source, in its 256 px cells: x, y, width, height.
SHAPE = {
    "fern": (0, 0, 2, 1), "blade": (2, 0, 2, 1), "heart": (0, 1, 1, 1), "tooth": (1, 1, 1, .5),
    "lance": (1, 1.5, 1, .5), "ginkgo": (2, 1, 1, 1), "clover": (3, 1, 1, 1), "daisy": (2, 2, 1, 1), "rose": (3, 2, 1, 1),
}
# Ink families: shade, body, light.
FAMILY = {
    "green": ((.06, .29, .25), (.38, .68, .27), (.80, .90, .36)),
    "fresh": ((.05, .27, .18), (.44, .69, .22), (.90, .95, .48)),
    "teal": ((.02, .24, .30), (.16, .60, .56), (.62, .92, .74)),
    "scarlet": ((.40, .04, .13), (.85, .17, .20), (1., .55, .44)),
    "plum": ((.24, .05, .24), (.60, .13, .34), (.98, .50, .50)),
    "amber": ((.50, .24, .05), (.96, .55, .13), (1., .87, .40)),
    "coral": ((.42, .09, .04), (.98, .39, .19), (1., .80, .55)),
}
KEY = np.array((.075, .055, .16), np.float32)
# Name, shape, family, tone. "" bakes the pencil sketch, "shade" the shadow.
SPRITES = [(f"{s}{i}", s, f, t) for s, fams in {
    "fern": (("teal", .34), ("teal", .52), ("fresh", .42)),
    "blade": (("plum", .34), ("scarlet", .42), ("scarlet", .60)),
    "heart": (("green", .24), ("green", .40), ("green", .56)),
    "tooth": (("green", .30), ("fresh", .38), ("green", .62)),
    "lance": (("teal", .30), ("green", .44), ("fresh", .52)),
    "clover": (("green", .34), ("fresh", .44)),
    "ginkgo": (("fresh", .5),),
    "daisy": (("amber", .55), ("coral", .5)),
    "rose": (("coral", .5),),
}.items() for i, (f, t) in enumerate(fams)]
USED = ("fern", "blade", "heart", "tooth", "lance", "clover", "ginkgo", "daisy", "rose")
SPRITES += [(f"{s}Line", s, "", 0) for s in USED] + [(f"{s}Shade", s, "shade", 0) for s in USED]


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


def ink(family, value):
    a, b, c = (np.array(v, np.float32) for v in FAMILY[family])
    return mix(mix(a, b, step(.12, .50, value)), c, step(.46, .86, value))


def bake(shape, family, tone):
    x, y, w, h = (int(v * 256) for v in SHAPE[shape])
    s = SRC[y:y + h, x:x + w]
    line, light, glint, alpha = (s[..., i:i + 1] for i in range(4))
    line = line * (alpha > .02)
    if family == "":
        # Graphite: the outline and veins, with the lightest rub of tone inside.
        rgb = np.broadcast_to(np.array((.40, .38, .37), np.float32), s[..., :3].shape)
        inner = Image.fromarray((alpha[..., 0] * 255).astype(np.uint8))
        soft = np.asarray(inner.resize((w // 8, h // 8), Image.BOX).resize((w, h), Image.BILINEAR)).astype(np.float32)[..., None] / 255
        rim = np.clip((1 - soft) * 2.4, 0, 1) * alpha
        a = np.clip(np.maximum(line * .75, rim * .9) + .07 * alpha + .22 * glint * alpha, 0, 1) * alpha
    elif family == "shade":
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        cell = np.stack(((xx + yy) % 15 - 7.5, (yy - xx) % 15 - 7.5))
        dots = 1 - step(4.4, 6.0, np.sqrt((cell ** 2).sum(0)))[..., None]
        rgb = np.broadcast_to(np.array((.30, .24, .56), np.float32), s[..., :3].shape)
        a = alpha * (.12 + .46 * dots)
    else:
        body = ink(family, np.float32(tone))
        dusk = ink(family, np.float32(0)) * .7
        rgb = mix(dusk, body * 1.12, step(.12, .74, light))
        flower = shape in ("daisy", "rose")
        gleam = np.array((1., .80, .22), np.float32) * (.55 + .6 * light) if flower else body * 1.2 + np.array((.23, .24, .12), np.float32)
        rgb = mix(rgb, gleam, glint * (1. if flower else .6))
        rgb = np.clip(mix(rgb, KEY, line * .88), 0, 1)
        a = alpha
    return np.concatenate((rgb, a), 2)


sheet = np.zeros((ROWS * UNIT, COLS * UNIT, 4), np.float32)
free = [[True] * COLS for _ in range(ROWS * 2)]
rects = {}
for name, shape, family, tone in sorted(SPRITES, key=lambda q: -SHAPE[q[1]][2] * SHAPE[q[1]][3]):
    w, h = SHAPE[shape][2], int(SHAPE[shape][3] * 2)
    at = next((r, c) for r in range(0, ROWS * 2 - h + 1, h) for c in range(0, COLS - w + 1)
              if all(free[r + i][c + j] for i in range(h) for j in range(w)))
    for i in range(h):
        for j in range(w):
            free[at[0] + i][at[1] + j] = False
    px = bake(shape, family, tone)
    px[..., :3] *= px[..., 3:]
    pw, ph = w * UNIT - 4, h * UNIT // 2 - 4
    small = np.stack([np.asarray(Image.fromarray(px[..., i]).resize((pw, ph), Image.LANCZOS)) for i in range(4)], 2)
    small = np.clip(small, 0, 1)
    small[..., :3] = np.where(small[..., 3:] > .004, small[..., :3] / np.maximum(small[..., 3:], .004), 0)
    y, x = at[0] * UNIT // 2 + 2, at[1] * UNIT + 2
    sheet[y:y + ph, x:x + pw] = small
    rects[name] = (x, y, pw, ph)

(ROOT / "art").mkdir(exist_ok=True)
Image.fromarray((np.clip(sheet, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(ROOT / "art/leaves.png", optimize=True)
W, H = COLS * UNIT, ROWS * UNIT
out = ["// Generated by tools/bake_leaves.py from Ink Roam's leaf sheet. Do not edit.",
       "// Four numbers a sprite: left, top, width and height as shares of the sheet.", ""]
names = [q[0] for q in SPRITES]
out += [f"export const {n}: i32 = {i};" for i, n in enumerate(n[0].upper() + n[1:] for n in names)]
out += ["", "export const RECTS: StaticArray<f32> = ["]
out += ["    " + ", ".join(f"{v:.5f}" for v in (x / W, y / H, w / W, h / H)) + "," for x, y, w, h in (rects[n] for n in names)] + ["];", ""]
(ROOT / "leaf_sheet.as").write_text("\n".join(out))
print(len(names), "sprites", (ROOT / "art/leaves.png").stat().st_size, "bytes")
