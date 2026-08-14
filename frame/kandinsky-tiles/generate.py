#!/usr/bin/env python3
"""
Generate Kandinsky-style frame tiles for screenframe.lua.

Vocabulary and palette follow his Bauhaus period (Composition VIII 1923,
Several Circles 1926, Yellow-Red-Blue 1925): concentric circles, planetary
discs, triangles, arcs and fans, checkerboards, grids, radiating lines,
the "dynamic black line", and scattered dot clusters, all sitting on the
pale halo ground of Composition VIII.

Tiles are cycled by screenframe.lua, so each edge is built from many
distinct images rather than one repeated motif.

    python3 generate.py [--out DIR] [--seed N]

Output: top-N.png, bottom-N.png, left-N.png, right-N.png, corner-*.png
"""

import argparse
import math
import os
import random

from PIL import Image, ImageDraw

# Supersample factor. ImageDraw has no antialiasing, so everything is drawn
# large and downsampled with Lanczos, which gives clean edges.
SS = 4

# Final pixel sizes. Generous enough to stay crisp if the AeroSpace gap grows.
H_TILE = (480, 240)   # top / bottom, 2:1
V_TILE = (240, 480)   # left / right, 1:2
CORNER = (240, 240)

COUNTS = {"top": 12, "bottom": 12, "left": 10, "right": 10}

# ---------------------------------------------------------------- palette

GROUND = (242, 237, 228)
BLACK = (18, 16, 14)

PALETTE = [
    (237, 189, 70),    # cadmium yellow
    (245, 197, 24),    # brighter yellow
    (232, 163, 61),    # ochre yellow
    (201, 53, 43),     # vermilion
    (217, 79, 61),     # warm red
    (13, 55, 144),     # cobalt
    (27, 95, 168),     # lighter blue
    (22, 37, 107),     # deep ultramarine
    (107, 74, 140),    # violet
    (122, 140, 63),    # olive
    (79, 122, 74),     # green
    (166, 134, 95),    # ochre brown
    (224, 199, 153),   # tan
    (194, 194, 179),   # grey
    (82, 58, 38),      # dark brown
]

# The three he treated as primary, used when a motif wants maximum contrast.
PRIMARIES = [(245, 197, 24), (201, 53, 43), (13, 55, 144)]


def rgba(color, alpha=255):
    return tuple(color) + (alpha,)


# ---------------------------------------------------------------- helpers


def rot(cx, cy, x, y, ang):
    """Rotate (x, y) about (cx, cy) by ang radians."""
    s, c = math.sin(ang), math.cos(ang)
    dx, dy = x - cx, y - cy
    return (cx + dx * c - dy * s, cy + dx * s + dy * c)


def poly_tri(cx, cy, r, ang):
    return [rot(cx, cy, cx, cy - r, ang + i * 2 * math.pi / 3) for i in range(3)]


def ground(size, rng):
    """Pale ground with a soft halo, echoing Composition VIII's backdrop."""
    w, h = size
    img = Image.new("RGBA", (w, h), rgba(GROUND))
    d = ImageDraw.Draw(img, "RGBA")
    if rng.random() < 0.5:
        hx, hy = rng.uniform(0, w), rng.uniform(0, h)
        hr = max(w, h) * rng.uniform(0.35, 0.8)
        tint = rng.choice(PALETTE)
        # Concentric translucent rings fake a soft radial wash cheaply.
        steps = 16
        for i in range(steps, 0, -1):
            r = hr * i / steps
            a = int(8 * (1 - i / steps))
            if a <= 0:
                continue
            d.ellipse([hx - r, hy - r, hx + r, hy + r], fill=rgba(tint, a))
    return img


# ---------------------------------------------------------------- motifs
# Each takes (d, w, h, rng) and draws one element somewhere in the box.
# Motifs are allowed to bleed past the edges so tiles don't read as boxes.


def m_concentric(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = min(w, h) * rng.uniform(0.20, 0.50)
    rings = rng.randint(2, 4)
    cols = rng.sample(PALETTE, min(rings, len(PALETTE)))
    for i in range(rings):
        rr = r * (1 - i / rings)
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=rgba(cols[i % len(cols)]))


def m_disc(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = min(w, h) * rng.uniform(0.18, 0.45)
    col = rng.choice(PALETTE)
    alpha = rng.choice([255, 255, 210, 170])
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rgba(col, alpha))
    if rng.random() < 0.4:
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=rgba(BLACK), width=int(3 * SS))


def m_ring(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = min(w, h) * rng.uniform(0.25, 0.6)
    d.ellipse([cx - r, cy - r, cx + r, cy + r],
              outline=rgba(rng.choice(PALETTE + [BLACK])), width=int(rng.uniform(2, 6) * SS))


def m_triangle(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = min(w, h) * rng.uniform(0.25, 0.6)
    pts = poly_tri(cx, cy, r, rng.uniform(0, 2 * math.pi))
    if rng.random() < 0.7:
        d.polygon(pts, fill=rgba(rng.choice(PRIMARIES + PALETTE)))
    else:
        d.polygon(pts, outline=rgba(BLACK), width=int(3 * SS))


def m_checker(d, w, h, rng):
    n = rng.randint(3, 5)
    cell = min(w, h) * rng.uniform(0.14, 0.22)
    x0, y0 = rng.uniform(-cell, w - cell), rng.uniform(-cell, h - cell)
    a, b = rng.choice(PALETTE), rng.choice([BLACK, GROUND])
    for i in range(n):
        for j in range(n):
            col = a if (i + j) % 2 == 0 else b
            d.rectangle([x0 + i * cell, y0 + j * cell,
                         x0 + (i + 1) * cell, y0 + (j + 1) * cell], fill=rgba(col))


def m_fan(d, w, h, rng):
    """Nested arcs, the fan shape recurring through Composition VIII."""
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    start = rng.uniform(0, 360)
    extent = rng.uniform(50, 140)
    col = rng.choice(PALETTE + [BLACK])
    for i in range(rng.randint(3, 6)):
        r = min(w, h) * (0.20 + i * 0.13)
        d.arc([cx - r, cy - r, cx + r, cy + r], start, start + extent,
              fill=rgba(col), width=int(rng.uniform(2, 4) * SS))


def m_pie(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = min(w, h) * rng.uniform(0.3, 0.7)
    start = rng.uniform(0, 360)
    d.pieslice([cx - r, cy - r, cx + r, cy + r], start, start + rng.uniform(60, 180),
               fill=rgba(rng.choice(PALETTE)))


def m_rays(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    n = rng.randint(4, 9)
    base = rng.uniform(0, 2 * math.pi)
    spread = rng.uniform(0.5, 2.2)
    L = max(w, h) * rng.uniform(0.4, 0.9)
    col = rng.choice([BLACK, BLACK, rng.choice(PALETTE)])
    for i in range(n):
        a = base + (i - n / 2) * spread / n
        d.line([cx, cy, cx + L * math.cos(a), cy + L * math.sin(a)],
               fill=rgba(col), width=int(rng.uniform(1.5, 3) * SS))


def m_grid(d, w, h, rng):
    """Fine net, tilted, as in the lattice passages of his Bauhaus work."""
    n = rng.randint(4, 7)
    size = min(w, h) * rng.uniform(0.5, 0.95)
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    ang = rng.uniform(-0.5, 0.5)
    col = rng.choice([BLACK, (82, 58, 38), (13, 55, 144)])
    for i in range(n + 1):
        t = -size / 2 + size * i / n
        p1 = rot(cx, cy, cx + t, cy - size / 2, ang)
        p2 = rot(cx, cy, cx + t, cy + size / 2, ang)
        d.line([p1, p2], fill=rgba(col, 200), width=int(1.2 * SS))
        p3 = rot(cx, cy, cx - size / 2, cy + t, ang)
        p4 = rot(cx, cy, cx + size / 2, cy + t, ang)
        d.line([p3, p4], fill=rgba(col, 200), width=int(1.2 * SS))


def m_wave(d, w, h, rng):
    """The dynamic black line."""
    amp = min(w, h) * rng.uniform(0.12, 0.3)
    freq = rng.uniform(1.0, 2.6)
    phase = rng.uniform(0, 2 * math.pi)
    y0 = rng.uniform(h * 0.25, h * 0.75)
    pts = []
    for i in range(65):
        t = i / 64
        pts.append((t * w, y0 + amp * math.sin(phase + t * freq * 2 * math.pi)))
    d.line(pts, fill=rgba(BLACK), width=int(rng.uniform(2, 4) * SS), joint="curve")


def m_bars(d, w, h, rng):
    n = rng.randint(3, 6)
    ang = rng.uniform(0, math.pi)
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    L = max(w, h) * 0.8
    for i in range(n):
        off = (i - n / 2) * min(w, h) * 0.11
        ox, oy = math.cos(ang + math.pi / 2) * off, math.sin(ang + math.pi / 2) * off
        p1 = (cx + ox - math.cos(ang) * L / 2, cy + oy - math.sin(ang) * L / 2)
        p2 = (cx + ox + math.cos(ang) * L / 2, cy + oy + math.sin(ang) * L / 2)
        d.line([p1, p2], fill=rgba(rng.choice(PALETTE + [BLACK])),
               width=int(rng.uniform(1.5, 5) * SS))


def m_dots(d, w, h, rng):
    for _ in range(rng.randint(4, 11)):
        r = min(w, h) * rng.uniform(0.02, 0.07)
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        d.ellipse([x - r, y - r, x + r, y + r], fill=rgba(rng.choice(PALETTE + [BLACK])))


def m_cross(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    L = min(w, h) * rng.uniform(0.3, 0.7)
    ang = rng.uniform(0, math.pi)
    for a in (ang, ang + math.pi / 2):
        d.line([cx - math.cos(a) * L, cy - math.sin(a) * L,
                cx + math.cos(a) * L, cy + math.sin(a) * L],
               fill=rgba(BLACK), width=int(rng.uniform(2, 4) * SS))


def m_zigzag(d, w, h, rng):
    n = rng.randint(3, 6)
    y0, amp = rng.uniform(h * 0.3, h * 0.7), min(w, h) * rng.uniform(0.15, 0.32)
    pts = [(w * i / n, y0 + (amp if i % 2 else -amp)) for i in range(n + 1)]
    d.line(pts, fill=rgba(rng.choice([BLACK] + PRIMARIES)), width=int(rng.uniform(2, 4) * SS))


def m_halfmoon(d, w, h, rng):
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = min(w, h) * rng.uniform(0.3, 0.65)
    start = rng.choice([0, 90, 180, 270]) + rng.uniform(-25, 25)
    d.chord([cx - r, cy - r, cx + r, cy + r], start, start + 180,
            fill=rgba(rng.choice(PALETTE)))


# Weights are tuned for how the strip reads at ~60pt tall on screen: bold,
# distinct silhouettes carry, and concentric rings are held back because a
# row of bullseyes reads as repetition rather than variety.
MOTIFS = [
    (m_concentric, 0.7), (m_disc, 1.6), (m_ring, 1.0), (m_triangle, 1.7),
    (m_checker, 1.1), (m_fan, 1.2), (m_pie, 1.1), (m_rays, 1.2),
    (m_grid, 0.8), (m_wave, 1.1), (m_bars, 1.2), (m_dots, 1.0),
    (m_cross, 0.7), (m_zigzag, 1.0), (m_halfmoon, 1.3),
]
_FNS = [m for m, _ in MOTIFS]
_WTS = [w for _, w in MOTIFS]


def make_tile(size, rng):
    w, h = size[0] * SS, size[1] * SS
    img = ground((w, h), rng).resize((w, h))
    d = ImageDraw.Draw(img, "RGBA")

    # Weighted toward fewer elements: his compositions breathe, and a wall of
    # busy tiles turns the frame into noise at this scale.
    k = rng.choices([1, 2, 3, 4], weights=[2, 4, 3, 1])[0]
    for fn in rng.choices(_FNS, weights=_WTS, k=k):
        fn(d, w, h, rng)

    # A through-line ties the composition together, as in his linear passages.
    if rng.random() < 0.35:
        d.line([rng.uniform(0, w), rng.uniform(0, h), rng.uniform(0, w), rng.uniform(0, h)],
               fill=rgba(BLACK), width=int(rng.uniform(1.5, 3) * SS))

    return img.resize(size, Image.LANCZOS).convert("RGB")


def make_corner(rng):
    """Corners get a deliberate anchor motif so the frame reads as framed."""
    w, h = CORNER[0] * SS, CORNER[1] * SS
    img = ground((w, h), rng)
    d = ImageDraw.Draw(img, "RGBA")

    style = rng.choice(["concentric", "triangle", "fan", "disc"])
    if style == "concentric":
        m_concentric(d, w, h, rng)
    elif style == "triangle":
        m_triangle(d, w, h, rng)
        m_dots(d, w, h, rng)
    elif style == "fan":
        m_fan(d, w, h, rng)
        m_disc(d, w, h, rng)
    else:
        m_disc(d, w, h, rng)
        m_rays(d, w, h, rng)

    if rng.random() < 0.6:
        m_dots(d, w, h, rng)

    return img.resize(CORNER, Image.LANCZOS).convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.dirname(os.path.abspath(__file__)))
    ap.add_argument("--seed", type=int, default=7)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)

    rng = random.Random(args.seed)
    written = 0

    for edge, count in COUNTS.items():
        size = H_TILE if edge in ("top", "bottom") else V_TILE
        for i in range(1, count + 1):
            make_tile(size, rng).save(os.path.join(args.out, f"{edge}-{i}.png"))
            written += 1

    for name in ("tl", "tr", "bl", "br"):
        make_corner(rng).save(os.path.join(args.out, f"corner-{name}.png"))
        written += 1

    print(f"wrote {written} images to {args.out}")


if __name__ == "__main__":
    main()
