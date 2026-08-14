#!/usr/bin/env python3
"""
Generate "nostalgic-web" frame tiles for screenframe.lua.

Early-internet / Web 1.0 nostalgia: GeoCities tiled wallpaper, black
starfield backgrounds, ordered-dithered 256-colour gradients, rainbow <hr>
rules, "under construction" hazard tape, Windows 95 chrome (beveled silver,
navy title bars, message boxes, scrollbars), chunky bitmap type, hit
counters, 88x31 badges, spinning-globe / floppy / envelope pixel icons,
and a light CRT/VHS pass over everything.

Every tile is built from one "recipe" so a 13-tile edge is 13 genuinely
different pictures rather than 13 shuffles of the same motif soup.

    python3 generate.py [--out DIR] [--seed N]

Output: top-N.png, bottom-N.png, left-N.png, right-N.png, corner-*.png
"""

import argparse
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw

# ImageDraw has no antialiasing: draw large, downsample with Lanczos.
SS = 4

H_TILE = (480, 240)   # top / bottom, 2:1
V_TILE = (240, 480)   # left / right, 1:2
CORNER = (240, 240)

# These counts are not arbitrary. screenframe.lua picks tiles with
#   pick(i) = ((i*2654435761 + seed*40503) % 2^31-1) // 97 % n
# which is an LCG stepping by a fixed amount mod n, so for some n the walk
# has a short cycle: at n=13 a long edge lays only 6 distinct tiles and
# visibly loops every 4. Scoring n against the four edge seeds over the tile
# counts a real screen lays gives n=21 for the long edges (no repeat within
# 8 tiles, 13 of any 14 distinct) and n=11 for the short ones (every tile
# distinct up to 7 laid, no repeat within 7 after that).
COUNTS = {"top": 21, "bottom": 21, "left": 11, "right": 11}

# ---------------------------------------------------------------- palette
# Everything is drawn from the 216-colour "web safe" cube (channels are
# multiples of 0x33) plus black and white, which is what a 1996 page had to
# work with. Antialiasing from the Lanczos downscale is the only place
# off-palette colours appear.

BLACK = (0, 0, 0)
WHITE = (255, 255, 255)
SPACE = (0, 0, 51)        # #000033 -- the ground, and theme.lua's fill
NIGHT = (0, 0, 102)       # #000066
SILVER = (204, 204, 204)  # #CCCCCC -- Win95 face
GREY = (153, 153, 153)
GREY_D = (102, 102, 102)
GREY_XD = (51, 51, 51)
NAVY = (0, 0, 153)        # title bar left
AZURE = (51, 153, 255)    # title bar right
RED = (255, 0, 0)
ORANGE = (255, 153, 0)
AMBER = (255, 204, 0)
YELLOW = (255, 255, 0)
LIME = (0, 255, 0)
GREEN = (0, 153, 0)
CYAN = (0, 255, 255)
TEAL = (0, 153, 153)
BLUE = (0, 0, 255)
PURPLE = (153, 0, 255)
MAGENTA = (255, 0, 255)
HOTPINK = (255, 0, 153)

RAINBOW = [RED, ORANGE, YELLOW, LIME, CYAN, BLUE, MAGENTA]
NEON = [MAGENTA, CYAN, LIME, YELLOW, HOTPINK, PURPLE, ORANGE, AZURE]

# Pairs that survive being shrunk to a 60pt band: both ends stay separable.
GRADIENTS = [
    (MAGENTA, BLUE), (CYAN, BLUE), (LIME, TEAL), (YELLOW, RED),
    (MAGENTA, YELLOW), (CYAN, PURPLE), (HOTPINK, PURPLE), (ORANGE, RED),
    (LIME, BLUE), (CYAN, MAGENTA),
]

WORDS = [
    "WELCOME", "HOME", "LINKS", "COOL", "NEW!", "HOT!", "MY PAGE",
    "E-MAIL", "SIGN IT", "SURF", "WEB RING", "CLICK", "GUESTBOOK",
    "HITS", "TOP 10", "56K", "HTML", "MIDI", "GIF", "K-RAD", "CYBER",
    "800X600", "INFO", "FAQ", "CHAT", "AWESOME", "NETSURF", "DIAL UP",
]

# ---------------------------------------------------------------- bitmap font
# 5x7, the shape every shareware sprite editor shipped with.

_F = {
    "A": "01110 10001 10001 11111 10001 10001 10001",
    "B": "11110 10001 10001 11110 10001 10001 11110",
    "C": "01110 10001 10000 10000 10000 10001 01110",
    "D": "11110 10001 10001 10001 10001 10001 11110",
    "E": "11111 10000 10000 11110 10000 10000 11111",
    "F": "11111 10000 10000 11110 10000 10000 10000",
    "G": "01110 10001 10000 10111 10001 10001 01111",
    "H": "10001 10001 10001 11111 10001 10001 10001",
    "I": "11111 00100 00100 00100 00100 00100 11111",
    "J": "00111 00010 00010 00010 00010 10010 01100",
    "K": "10001 10010 10100 11000 10100 10010 10001",
    "L": "10000 10000 10000 10000 10000 10000 11111",
    "M": "10001 11011 10101 10101 10001 10001 10001",
    "N": "10001 11001 10101 10011 10001 10001 10001",
    "O": "01110 10001 10001 10001 10001 10001 01110",
    "P": "11110 10001 10001 11110 10000 10000 10000",
    "Q": "01110 10001 10001 10001 10101 10010 01101",
    "R": "11110 10001 10001 11110 10100 10010 10001",
    "S": "01111 10000 10000 01110 00001 00001 11110",
    "T": "11111 00100 00100 00100 00100 00100 00100",
    "U": "10001 10001 10001 10001 10001 10001 01110",
    "V": "10001 10001 10001 10001 10001 01010 00100",
    "W": "10001 10001 10001 10101 10101 11011 10001",
    "X": "10001 10001 01010 00100 01010 10001 10001",
    "Y": "10001 10001 01010 00100 00100 00100 00100",
    "Z": "11111 00001 00010 00100 01000 10000 11111",
    "0": "01110 10001 10011 10101 11001 10001 01110",
    "1": "00100 01100 00100 00100 00100 00100 01110",
    "2": "01110 10001 00001 00010 00100 01000 11111",
    "3": "11110 00001 00001 01110 00001 00001 11110",
    "4": "00010 00110 01010 10010 11111 00010 00010",
    "5": "11111 10000 11110 00001 00001 10001 01110",
    "6": "00110 01000 10000 11110 10001 10001 01110",
    "7": "11111 00001 00010 00100 01000 01000 01000",
    "8": "01110 10001 10001 01110 10001 10001 01110",
    "9": "01110 10001 10001 01111 00001 00010 01100",
    " ": "00000 00000 00000 00000 00000 00000 00000",
    "!": "00100 00100 00100 00100 00100 00000 00100",
    "?": "01110 10001 00001 00010 00100 00000 00100",
    ".": "00000 00000 00000 00000 00000 00000 00100",
    "-": "00000 00000 00000 11111 00000 00000 00000",
    ":": "00000 00100 00100 00000 00100 00100 00000",
    "@": "01110 10001 10111 10101 10111 10000 01110",
    "*": "00000 10101 01110 11111 01110 10101 00000",
    "/": "00001 00001 00010 00100 01000 10000 10000",
    ">": "01000 00100 00010 00001 00010 00100 01000",
    "<": "00010 00100 01000 10000 01000 00100 00010",
}
FONT = {k: v.split() for k, v in _F.items()}
GLYPH_W, GLYPH_H, GLYPH_SP = 5, 7, 1


def text_width(s, scale):
    n = len(s)
    return n * (GLYPH_W + GLYPH_SP) * scale - GLYPH_SP * scale


def fit_scale(s, maxw, maxh):
    """Largest scale that keeps `s` inside a maxw x maxh box."""
    return max(0.0, min(maxh / GLYPH_H, maxw / max(1, text_width(s, 1))))


def draw_text(d, s, x, y, scale, color, shadow=None, outline=None):
    """Chunky bitmap text. `color` may be a list -> one colour per letter."""
    s = s.upper()

    def blit(dx, dy, col):
        for i, ch in enumerate(s):
            g = FONT.get(ch, FONT[" "])
            c = col[i % len(col)] if isinstance(col, list) else col
            gx = x + i * (GLYPH_W + GLYPH_SP) * scale + dx
            for r, row in enumerate(g):
                run = 0
                for cix in range(GLYPH_W + 1):
                    on = cix < GLYPH_W and row[cix] == "1"
                    if on:
                        run += 1
                    elif run:
                        d.rectangle([gx + (cix - run) * scale, y + r * scale + dy,
                                     gx + cix * scale - 1, y + (r + 1) * scale + dy - 1],
                                    fill=c)
                        run = 0

    if outline:
        for ox in (-scale, 0, scale):
            for oy in (-scale, 0, scale):
                if ox or oy:
                    blit(ox, oy, outline)
    if shadow:
        blit(scale * 1.2, scale * 1.2, shadow)
    blit(0, 0, color)


# ---------------------------------------------------------------- dithering

BAYER = [
    [0, 32, 8, 40, 2, 34, 10, 42],
    [48, 16, 56, 24, 50, 18, 58, 26],
    [12, 44, 4, 36, 14, 46, 6, 38],
    [60, 28, 52, 20, 62, 30, 54, 22],
    [3, 35, 11, 43, 1, 33, 9, 41],
    [51, 19, 59, 27, 49, 17, 57, 25],
    [15, 47, 7, 39, 13, 45, 5, 37],
    [63, 31, 55, 23, 61, 29, 53, 21],
]


def dither_rect(d, x0, y0, x1, y1, stops, blk=6 * SS, vertical=False):
    """Ordered-dithered gradient through a list of colour stops.

    This is the look of a 256-colour display faking a smooth ramp, which is
    the single most period-correct texture available.
    """
    if x1 <= x0 or y1 <= y0:
        return
    nx = max(1, int(math.ceil((x1 - x0) / blk)))
    ny = max(1, int(math.ceil((y1 - y0) / blk)))
    n = len(stops) - 1
    for j in range(ny):
        for i in range(nx):
            u = (j / max(1, ny - 1)) if vertical else (i / max(1, nx - 1))
            seg = min(n - 1, int(u * n))
            t = u * n - seg
            thr = (BAYER[j % 8][i % 8] + 0.5) / 64.0
            c = stops[seg + 1] if t > thr else stops[seg]
            ax, ay = x0 + i * blk, y0 + j * blk
            bx = min(x1, x0 + (i + 1) * blk) - 1
            by = min(y1, y0 + (j + 1) * blk) - 1
            if bx >= ax and by >= ay:
                d.rectangle([ax, ay, bx, by], fill=c)


def dither_ellipse(img, cx, cy, r, stops, blk=6 * SS, vertical=False):
    """Dithered gradient clipped to a disc, via a mask."""
    box = (int(cx - r), int(cy - r), int(cx + r), int(cy + r))
    w, h = box[2] - box[0], box[3] - box[1]
    if w <= 0 or h <= 0:
        return
    patch = Image.new("RGBA", (w, h))
    dither_rect(ImageDraw.Draw(patch), 0, 0, w, h, stops, blk, vertical)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, w - 1, h - 1], fill=255)
    img.paste(patch, box[:2], mask)


# ---------------------------------------------------------------- primitives


def bevel(d, x0, y0, x1, y1, face=SILVER, t=None, raised=True):
    """Windows 95 3D border: light top-left, dark bottom-right, black edge."""
    t = t if t is not None else 3 * SS
    hi, lo, edge = (WHITE, GREY_D, GREY_XD) if raised else (GREY_D, WHITE, GREY_XD)
    d.rectangle([x0, y0, x1, y1], fill=face)
    d.rectangle([x0, y0, x1, y0 + t], fill=hi)
    d.rectangle([x0, y0, x0 + t, y1], fill=hi)
    d.rectangle([x0, y1 - t, x1, y1], fill=lo)
    d.rectangle([x1 - t, y0, x1, y1], fill=lo)
    if raised:
        d.rectangle([x0, y1 - t * 0.5, x1, y1], fill=edge)
        d.rectangle([x1 - t * 0.5, y0, x1, y1], fill=edge)


def sparkle(d, cx, cy, r, col, thin=0.16):
    pts = []
    for i in range(8):
        a = i * math.pi / 4
        rr = r if i % 2 == 0 else r * thin
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    d.polygon(pts, fill=col)


def stars(d, w, h, rng, density=1.0, sparkles=True):
    n = int((w * h) / (SS * SS * 2200) * density)
    for _ in range(n):
        x, y = rng.uniform(0, w), rng.uniform(0, h)
        s = rng.choice([1, 1, 1, 2, 2, 3]) * SS
        col = rng.choice([WHITE, WHITE, WHITE, CYAN, AMBER, SILVER])
        d.rectangle([x, y, x + s, y + s], fill=col)
    if sparkles:
        for _ in range(rng.randint(1, 3)):
            x, y = rng.uniform(0, w), rng.uniform(0, h)
            r = rng.uniform(5, 12) * SS
            sparkle(d, x, y, r, rng.choice([WHITE, CYAN, AMBER]))
            d.rectangle([x - SS, y - SS, x + SS, y + SS], fill=WHITE)


def nebula(img, w, h, rng):
    """A soft dithered cloud, bleeding off-tile so it never reads as a box."""
    cx, cy = rng.uniform(0, w), rng.uniform(0, h)
    r = max(w, h) * rng.uniform(0.5, 0.9)
    tint = rng.choice([(51, 0, 102), (0, 51, 102), (102, 0, 102), (0, 51, 51)])
    box = (int(cx - r), int(cy - r), int(cx + r), int(cy + r))
    bw, bh = box[2] - box[0], box[3] - box[1]
    if bw <= 0 or bh <= 0:
        return
    patch = Image.new("RGBA", (bw, bh), tint + (255,))
    mask = Image.new("L", (bw, bh), 0)
    md = ImageDraw.Draw(mask)
    steps = 10
    for i in range(steps):
        rr = (bw / 2) * (1 - i / steps)
        md.ellipse([bw / 2 - rr, bh / 2 - rr, bw / 2 + rr, bh / 2 + rr],
                   fill=int(150 * (i + 1) / steps))
    img.paste(patch, box[:2], mask)


# ---------------------------------------------------------------- pixel icons


def icon_globe(img, d, cx, cy, r, rng):
    """The spinning-world GIF that lived on every 'links' page."""
    dither_ellipse(img, cx, cy, r, [CYAN, AZURE, BLUE], blk=4 * SS, vertical=True)
    d = ImageDraw.Draw(img, "RGBA")
    for _ in range(rng.randint(3, 5)):
        a = rng.uniform(0, 2 * math.pi)
        rr = r * rng.uniform(0.1, 0.55)
        gx, gy = cx + math.cos(a) * r * rng.uniform(0, 0.5), cy + math.sin(a) * r * rng.uniform(0, 0.5)
        d.ellipse([gx - rr, gy - rr * 0.7, gx + rr, gy + rr * 0.7],
                  fill=rng.choice([GREEN, LIME]))
    for k in (-0.55, 0.0, 0.55):
        d.arc([cx - abs(k) * r - 1, cy - r, cx + abs(k) * r + 1, cy + r],
              0, 360, fill=(255, 255, 255, 130), width=int(1.5 * SS))
        d.line([cx - r, cy + k * r, cx + r, cy + k * r], fill=(255, 255, 255, 110),
               width=int(1.5 * SS))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=BLACK, width=int(2 * SS))


def icon_floppy(d, x, y, s, rng):
    """3.5" disk. s = art-pixel size; sprite is 16x16 art pixels."""
    def R(a, b, c, dd, col):
        d.rectangle([x + a * s, y + b * s, x + (a + c) * s - 1, y + (b + dd) * s - 1], fill=col)
    R(0, 0, 16, 16, GREY_XD)
    R(1, 1, 14, 14, rng.choice([NAVY, PURPLE, (51, 51, 153)]))
    R(4, 1, 8, 6, SILVER)          # shutter
    R(9, 2, 2, 4, GREY_D)
    R(3, 9, 10, 6, WHITE)          # label
    R(4, 10, 8, 1, AZURE)
    R(4, 12, 6, 1, GREY)


def icon_envelope(d, x, y, s):
    def R(a, b, c, dd, col):
        d.rectangle([x + a * s, y + b * s, x + (a + c) * s - 1, y + (b + dd) * s - 1], fill=col)
    R(0, 2, 16, 12, GREY_XD)
    R(1, 3, 14, 10, WHITE)
    for i in range(7):
        R(1 + i, 3 + i, 1, 1, GREY)
        R(14 - i, 3 + i, 1, 1, GREY)
    R(7, 9, 2, 1, GREY)


def icon_cd(img, d, cx, cy, r):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=SILVER)
    for i, col in enumerate(RAINBOW):
        a0 = i * 360 / len(RAINBOW)
        d.pieslice([cx - r * 0.94, cy - r * 0.94, cx + r * 0.94, cy + r * 0.94],
                   a0, a0 + 360 / len(RAINBOW), fill=col + (170,))
    d.ellipse([cx - r * 0.3, cy - r * 0.3, cx + r * 0.3, cy + r * 0.3], fill=SILVER)
    d.ellipse([cx - r * 0.13, cy - r * 0.13, cx + r * 0.13, cy + r * 0.13], fill=SPACE)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=GREY_XD, width=int(2 * SS))


def icon_cone(d, x, y, s):
    """Traffic cone, the mascot of the permanently unfinished page."""
    d.polygon([(x + 8 * s, y), (x + 14 * s, y + 13 * s), (x + 2 * s, y + 13 * s)], fill=ORANGE)
    d.polygon([(x + 6.3 * s, y + 5 * s), (x + 9.7 * s, y + 5 * s),
               (x + 10.6 * s, y + 8 * s), (x + 5.4 * s, y + 8 * s)], fill=WHITE)
    d.rectangle([x, y + 13 * s, x + 16 * s, y + 16 * s], fill=ORANGE)
    d.rectangle([x, y + 15 * s, x + 16 * s, y + 16 * s], fill=(204, 102, 0))


def icon_barrel(d, x, y, s):
    """Striped road drum. A hard hat was tried here first and read as a
    sunrise once shrunk; the drum's stripes survive the size."""
    w = 12 * s
    d.ellipse([x, y, x + w, y + 3.4 * s], fill=(204, 102, 0))
    d.rectangle([x, y + 1.7 * s, x + w, y + 14.4 * s], fill=ORANGE)
    d.ellipse([x, y + 12.8 * s, x + w, y + 16 * s], fill=(204, 102, 0))
    for by in (4.4, 9.4):
        d.rectangle([x, y + by * s, x + w, y + (by + 2.4) * s], fill=WHITE)
    d.rectangle([x, y + 1.7 * s, x + w, y + 14.4 * s], outline=BLACK, width=int(1.2 * s))
    d.ellipse([x, y, x + w, y + 3.4 * s], outline=BLACK, width=int(1.2 * s))


def icon_warning(d, cx, cy, s):
    d.polygon([(cx, cy - 8 * s), (cx + 9 * s, cy + 7 * s), (cx - 9 * s, cy + 7 * s)], fill=YELLOW)
    d.polygon([(cx, cy - 8 * s), (cx + 9 * s, cy + 7 * s), (cx - 9 * s, cy + 7 * s)],
              outline=BLACK, width=int(1.5 * s))
    d.rectangle([cx - 1.1 * s, cy - 3 * s, cx + 1.1 * s, cy + 2.5 * s], fill=BLACK)
    d.rectangle([cx - 1.1 * s, cy + 4 * s, cx + 1.1 * s, cy + 5.6 * s], fill=BLACK)


def icon_cursor(d, x, y, s):
    pts = [(0, 0), (0, 11), (3, 8), (5, 13), (7, 12), (5, 7), (9, 7)]
    poly = [(x + a * s, y + b * s) for a, b in pts]
    d.polygon(poly, fill=WHITE)
    d.line(poly + [poly[0]], fill=BLACK, width=int(1.2 * s), joint="curve")


def icon_smiley(img, d, cx, cy, r):
    dither_ellipse(img, cx, cy, r, [YELLOW, AMBER, ORANGE], blk=4 * SS, vertical=True)
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=BLACK, width=int(2.5 * SS))
    e = r * 0.16
    for sx in (-0.36, 0.36):
        d.ellipse([cx + sx * r - e, cy - r * 0.3 - e * 1.4,
                   cx + sx * r + e, cy - r * 0.3 + e * 1.4], fill=BLACK)
    d.arc([cx - r * 0.6, cy - r * 0.45, cx + r * 0.6, cy + r * 0.65],
          20, 160, fill=BLACK, width=int(3 * SS))


def icon_flame(d, cx, cy, r, rng):
    """Teardrop with a leaning tip, layered red -> orange -> yellow -> white."""
    lean = rng.uniform(-0.22, 0.22)

    def outline(R):
        pts_r, pts_l = [], []
        n = 20
        for i in range(n + 1):
            u = i / n                                  # 0 = tip, 1 = base
            hw = R * 0.64 * (1 - (1 - u) ** 1.9)
            y = cy - R * 1.25 + u * R * 2.0
            x = (cx + lean * R * math.sin(math.pi * u) * 1.5
                 + R * 0.2 * math.sin(u * math.pi * 1.7) * (1 - u))
            pts_r.append((x + hw, y))
            pts_l.append((x - hw, y))
        return pts_r + pts_l[::-1]

    for col, k in ((RED, 1.0), (ORANGE, 0.68), (YELLOW, 0.42), (WHITE, 0.17)):
        R = r * k
        d.ellipse([cx - R * 0.64, cy + R * 0.05, cx + R * 0.64, cy + R * 1.2], fill=col)
        d.polygon(outline(R), fill=col)


# ---------------------------------------------------------------- recipes
# Each fills the whole tile. (img, w, h, rng) in supersampled pixels.


def r_starfield(img, w, h, rng):
    """The quiet tile: the black-with-stars wallpaper everyone tiled in 1997."""
    nebula(img, w, h, rng)
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, density=3.4)
    # A constellation gives the empty tiles something to be about.
    n = rng.randint(3, 5)
    pts = [(rng.uniform(w * 0.1, w * 0.9), rng.uniform(h * 0.1, h * 0.9)) for _ in range(n)]
    col = rng.choice([CYAN, MAGENTA, AMBER])
    d.line(pts, fill=col + (110,), width=int(1.5 * SS))
    for p in pts:
        sparkle(d, p[0], p[1], min(w, h) * rng.uniform(0.08, 0.15), WHITE)
        sparkle(d, p[0], p[1], min(w, h) * rng.uniform(0.04, 0.07), col)
    for _ in range(rng.randint(2, 4)):
        sparkle(d, rng.uniform(0, w), rng.uniform(0, h),
                min(w, h) * rng.uniform(0.05, 0.1), rng.choice([WHITE, CYAN, MAGENTA]))


def r_rainbow_rule(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.9)
    horiz = w >= h
    stops = RAINBOW[:] if rng.random() < 0.6 else list(reversed(RAINBOW))
    for _ in range(rng.randint(1, 2)):
        th = min(w, h) * rng.uniform(0.24, 0.42)
        if horiz:
            y = rng.uniform(-th * 0.2, h - th * 0.8)
            d.rectangle([-10, y - 2 * SS, w + 10, y + th + 2 * SS], fill=BLACK)
            dither_rect(d, -10, y, w + 10, y + th, stops, blk=5 * SS)
        else:
            x = rng.uniform(-th * 0.2, w - th * 0.8)
            d.rectangle([x - 2 * SS, -10, x + th + 2 * SS, h + 10], fill=BLACK)
            dither_rect(d, x, -10, x + th, h + 10, stops, blk=5 * SS, vertical=True)


def r_marquee(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.2)
    horiz = w >= h
    word = rng.choice(WORDS)
    if horiz:
        bh = h * rng.uniform(0.5, 0.7)
        by = rng.uniform(0, h - bh)
        d.rectangle([-10, by, w + 10, by + bh], fill=BLACK)
        d.rectangle([-10, by, w + 10, by + 2 * SS], fill=rng.choice(NEON))
        d.rectangle([-10, by + bh - 2 * SS, w + 10, by + bh], fill=rng.choice(NEON))
        scale = min(bh * 0.62 / GLYPH_H, w * 1.05 / max(1, text_width(word, 1)))
        tw = text_width(word, scale)
        col = RAINBOW if rng.random() < 0.5 else rng.choice([YELLOW, CYAN, LIME, MAGENTA])
        draw_text(d, word, (w - tw) / 2 + rng.uniform(-w * 0.1, w * 0.1),
                  by + (bh - GLYPH_H * scale) / 2, scale, col, shadow=GREY_XD)
    else:
        letters = rng.choice(["HOME", "LINKS", "COOL", "WEB", "NEW!", "SURF", "MAIL"])
        bw = w * rng.uniform(0.55, 0.8)
        bx = rng.uniform(0, w - bw)
        d.rectangle([bx, -10, bx + bw, h + 10], fill=BLACK)
        d.rectangle([bx, -10, bx + 2 * SS, h + 10], fill=rng.choice(NEON))
        d.rectangle([bx + bw - 2 * SS, -10, bx + bw, h + 10], fill=rng.choice(NEON))
        scale = min(bw * 0.7 / GLYPH_W, h / (len(letters) * (GLYPH_H + 2)))
        step = (GLYPH_H + 2) * scale
        y0 = (h - step * len(letters)) / 2
        for i, ch in enumerate(letters):
            draw_text(d, ch, bx + (bw - GLYPH_W * scale) / 2, y0 + i * step, scale,
                      RAINBOW[i % len(RAINBOW)] if rng.random() < 0.5 else YELLOW,
                      shadow=GREY_XD)


def r_construction(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.7)
    horiz = w >= h
    th = min(w, h) * rng.uniform(0.5, 0.75)
    pitch = min(w, h) * 0.26
    if horiz:
        y = rng.uniform(-th * 0.15, h - th * 0.85)
        d.rectangle([-10, y, w + 10, y + th], fill=BLACK)
        k = -int(th / pitch) - 2
        while k * pitch < w + th + pitch:
            x = k * pitch
            d.polygon([(x, y + th), (x + pitch * 0.55, y + th),
                       (x + pitch * 0.55 + th, y), (x + th, y)], fill=AMBER)
            k += 1
        d.rectangle([-10, y, w + 10, y + 2.5 * SS], fill=BLACK)
        d.rectangle([-10, y + th - 2.5 * SS, w + 10, y + th], fill=BLACK)
    else:
        x = rng.uniform(-th * 0.15, w - th * 0.85)
        d.rectangle([x, -10, x + th, h + 10], fill=BLACK)
        k = -int(th / pitch) - 2
        while k * pitch < h + th + pitch:
            y = k * pitch
            d.polygon([(x, y), (x, y + pitch * 0.55),
                       (x + th, y + pitch * 0.55 + th), (x + th, y + th)], fill=AMBER)
            k += 1
        d.rectangle([x, -10, x + 2.5 * SS, h + 10], fill=BLACK)
        d.rectangle([x + th - 2.5 * SS, -10, x + th, h + 10], fill=BLACK)

    if rng.random() < 0.92:
        s = min(w, h) / 24
        px = rng.uniform(w * 0.06, max(w * 0.07, w - 17 * s))
        py = rng.uniform(-2 * s, max(0, h - 15 * s))
        if rng.random() < 0.55:
            icon_cone(d, px, py, s)
        else:
            icon_barrel(d, px, py, s)


def r_win95_window(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.6)
    horiz = w >= h
    # Bleed off one edge so it reads as a window continuing past the tile.
    if horiz:
        x0 = rng.uniform(-w * 0.25, w * 0.1)
        x1 = x0 + w * rng.uniform(0.8, 1.35)
        y0 = rng.uniform(-h * 0.1, h * 0.12)
        y1 = y0 + h * rng.uniform(0.85, 1.15)
    else:
        x0 = rng.uniform(-w * 0.12, w * 0.06)
        x1 = x0 + w * rng.uniform(0.9, 1.2)
        y0 = rng.uniform(-h * 0.2, h * 0.2)
        y1 = y0 + h * rng.uniform(0.55, 0.9)
    bevel(d, x0, y0, x1, y1, SILVER, t=3 * SS)

    tb = min(h, y1 - y0) * 0.26
    tb = max(tb, min(w, h) * 0.16)
    pad = 5 * SS
    dither_rect(d, x0 + pad, y0 + pad, x1 - pad, y0 + pad + tb,
                [NAVY, AZURE], blk=5 * SS)
    # Buttons first, so the title can be sized to whatever room is left.
    bs = tb * 0.72
    bx = min(x1, w) - pad * 1.5 - bs
    for label in ("X", "O", "_"):
        bevel(d, bx, y0 + pad + (tb - bs) / 2, bx + bs, y0 + pad + (tb + bs) / 2,
              SILVER, t=1.5 * SS)
        draw_text(d, label, bx + bs * 0.28, y0 + pad + (tb - bs * 0.5) / 2,
                  bs * 0.45 / GLYPH_H, BLACK)
        bx -= bs * 1.15
    tx = max(x0 + pad * 2, pad)
    avail = bx + bs * 0.9 - tx
    ts = tb * 0.55 / GLYPH_H
    titles = ["MY HOMEPAGE", "README.TXT", "GUESTBOOK", "INDEX.HTM", "WELCOME",
              "NOTEPAD", "LINKS", "WWW"]
    fits = [t for t in titles if text_width(t, ts) <= avail]
    if fits:
        draw_text(d, rng.choice(fits), tx, y0 + pad + (tb - GLYPH_H * ts) / 2, ts, WHITE)

    cy = y0 + pad + tb + pad
    if y1 - pad - cy > 8 * SS:
        d.rectangle([x0 + pad, cy, x1 - pad, y1 - pad], fill=WHITE)
        # a few lines of "content"
        ly = cy + 4 * SS
        lh = max(3 * SS, (y1 - pad - cy) * 0.13)
        while ly < y1 - pad - lh:
            wdt = (x1 - x0 - pad * 3) * rng.uniform(0.3, 0.95)
            d.rectangle([x0 + pad * 2, ly, x0 + pad * 2 + wdt, ly + lh * 0.55],
                        fill=rng.choice([GREY, GREY, AZURE, MAGENTA]))
            ly += lh * 1.5


def r_dialog(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.8)
    horiz = w >= h
    bw = min(min(w, h) * rng.uniform(1.5, 2.1), w * 1.3) if horiz \
        else w * rng.uniform(0.88, 0.99)
    bh = min(h * 0.9, bw * 0.5) if horiz else min(h * 0.5, bw * 0.66)
    x0 = rng.uniform(-bw * 0.15, max(0, w - bw * 0.85)) if horiz else (w - bw) / 2
    y0 = (h - bh) / 2 + rng.uniform(-h * 0.08, h * 0.08)
    bevel(d, x0, y0, x0 + bw, y0 + bh, SILVER, t=3 * SS)
    pad = 4 * SS
    tb = bh * 0.24
    dither_rect(d, x0 + pad, y0 + pad, x0 + bw - pad, y0 + pad + tb, [NAVY, AZURE], blk=4 * SS)
    draw_text(d, rng.choice(["ERROR", "ALERT", "WARNING", "SYSTEM"]),
              x0 + pad * 2, y0 + pad + (tb - GLYPH_H * (tb * 0.55 / GLYPH_H)) / 2,
              tb * 0.55 / GLYPH_H, WHITE)
    icy = y0 + pad + tb + (bh - tb - pad * 2) * 0.45
    icx = x0 + bw * 0.2
    s = bh / 26
    if rng.random() < 0.6:
        icon_warning(d, icx, icy, s)
    else:
        r = 8 * s
        d.ellipse([icx - r, icy - r, icx + r, icy + r], fill=RED)
        d.line([icx - r * 0.5, icy - r * 0.5, icx + r * 0.5, icy + r * 0.5],
               fill=WHITE, width=int(2 * s))
        d.line([icx - r * 0.5, icy + r * 0.5, icx + r * 0.5, icy - r * 0.5],
               fill=WHITE, width=int(2 * s))
    obw, obh = bw * 0.26, bh * 0.2
    msg = rng.choice(["404", "NO SIGNAL", "GPF", "ABORT?", "OK?", "BUSY"])
    mx = icx + 12 * s
    ms = min(bh * 0.17 / GLYPH_H,
             fit_scale(msg, x0 + bw - pad * 2 - mx, bh * 0.2))
    if ms * GLYPH_H < bh * 0.09:
        msg = rng.choice(["404", "GPF", "OK?"])
        ms = fit_scale(msg, max(1.0, x0 + bw - pad * 2 - mx), bh * 0.2)
    draw_text(d, msg, mx, icy - GLYPH_H * ms / 2 - obh * 0.35, ms, BLACK)
    # OK button
    bevel(d, x0 + bw - pad * 2 - obw, y0 + bh - pad * 2 - obh,
          x0 + bw - pad * 2, y0 + bh - pad * 2, SILVER, t=2 * SS)
    os_ = obh * 0.5 / GLYPH_H
    draw_text(d, "OK", x0 + bw - pad * 2 - obw / 2 - text_width("OK", os_) / 2,
              y0 + bh - pad * 2 - obh / 2 - GLYPH_H * os_ / 2, os_, BLACK)


def r_dither_panel(img, w, h, rng):
    """A slab of 256-colour ramp. It always carries a foreground element --
    a bare gradient reads as a flat colour swatch once shrunk to 60pt."""
    d = ImageDraw.Draw(img, "RGBA")
    a, b = rng.choice(GRADIENTS)
    # Three stops through black or white keep the ends separable at size.
    mid = rng.choice([BLACK, BLACK, WHITE, SPACE])
    stops = rng.choice([[a, mid, b], [a, b, a], [mid, a, b], [a, b, mid]])
    vertical = rng.random() < 0.4
    pad = min(w, h) * rng.uniform(0.0, 0.14)
    dither_rect(d, -10, pad, w + 10, h - pad, stops, blk=rng.choice([5, 7, 9]) * SS,
                vertical=vertical)
    d.rectangle([-10, pad, w + 10, pad + 2.5 * SS], fill=BLACK)
    d.rectangle([-10, h - pad - 2.5 * SS, w + 10, h - pad], fill=BLACK)

    style = rng.random()
    if style < 0.45:
        word = rng.choice(["COOL", "RAD", "WWW", "NEW!", "HOT!", "1996", "SURF", "K-RAD"])
        s = fit_scale(word, w * 0.86, (h - 2 * pad) * 0.56)
        draw_text(d, word, (w - text_width(word, s)) / 2, (h - GLYPH_H * s) / 2, s,
                  WHITE, outline=BLACK)
    elif style < 0.78:
        # Chevrons chasing along the band, like a scrolling marquee arrow.
        step = min(w, h) * 0.36
        cw = step * 0.42
        k = -1
        while k * step < max(w, h) + step:
            if w >= h:
                x, y = k * step, h / 2
                d.polygon([(x, y - cw), (x + cw * 0.9, y), (x, y + cw),
                           (x - cw * 0.45, y + cw), (x + cw * 0.45, y),
                           (x - cw * 0.45, y - cw)], fill=BLACK)
            else:
                x, y = w / 2, k * step
                d.polygon([(x - cw, y), (x, y + cw * 0.9), (x + cw, y),
                           (x + cw, y - cw * 0.45), (x, y + cw * 0.45),
                           (x - cw, y - cw * 0.45)], fill=BLACK)
            k += 1
    for _ in range(rng.randint(3, 6)):
        sparkle(d, rng.uniform(0, w), rng.uniform(pad, h - pad),
                min(w, h) * rng.uniform(0.06, 0.13), WHITE)


def r_globe(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    nebula(img, w, h, rng)
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.6)
    r = min(w, h) * rng.uniform(0.34, 0.46)
    cx, cy = rng.uniform(r * 0.6, w - r * 0.6), h / 2 + rng.uniform(-h * 0.06, h * 0.06)
    icon_globe(img, d, cx, cy, r, rng)
    d = ImageDraw.Draw(img, "RGBA")
    # orbit ring
    d.arc([cx - r * 1.5, cy - r * 0.5, cx + r * 1.5, cy + r * 0.5], 0, 360,
          fill=rng.choice([MAGENTA, CYAN, YELLOW]), width=int(2.5 * SS))
    if rng.random() < 0.7:
        word = rng.choice(["WWW", "WEB", "SURF", "NET"])
        left = w - (cx + r * 1.15) - 4 * SS
        s = fit_scale(word, left, h * 0.32)
        if s > 3.5 * SS:
            draw_text(d, word, cx + r * 1.15, cy - GLYPH_H * s / 2, s, CYAN, shadow=NAVY)


def r_counter(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.0)
    horiz = w >= h
    digits = "".join(rng.choice("0123456789") for _ in range(6 if horiz else 3))
    if horiz:
        bw, bh = w * rng.uniform(0.66, 0.9), h * rng.uniform(0.5, 0.62)
    else:
        bw, bh = w * rng.uniform(0.72, 0.92), h * rng.uniform(0.22, 0.3)
    x0 = (w - bw) / 2 + rng.uniform(-w * 0.06, w * 0.06)
    y0 = (h - bh) / 2 + rng.uniform(-h * 0.12, h * 0.12)
    bevel(d, x0, y0, x0 + bw, y0 + bh, SILVER, t=2.5 * SS, raised=False)
    ix, iy = x0 + 4 * SS, y0 + 4 * SS
    iw, ih = bw - 8 * SS, bh - 8 * SS
    d.rectangle([ix, iy, ix + iw, iy + ih], fill=BLACK)
    s = min(ih * 0.66 / GLYPH_H, iw / (len(digits) * (GLYPH_W + GLYPH_SP) + 1))
    tw = text_width(digits, s)
    col = rng.choice([LIME, AMBER, CYAN])
    dx = ix + (iw - tw) / 2
    dy = iy + (ih - GLYPH_H * s) / 2
    # cell separators, like an odometer
    for i in range(1, len(digits)):
        cxs = dx + i * (GLYPH_W + GLYPH_SP) * s - GLYPH_SP * s / 2
        d.rectangle([cxs, iy, cxs + s * 0.4, iy + ih], fill=GREY_XD)
    draw_text(d, digits, dx, dy, s, col)
    lbl = "HITS" if horiz else "HIT"
    ls = min(h * 0.16, bh * 0.4) / GLYPH_H
    if y0 + bh + 3 * SS + GLYPH_H * ls * 1.25 < h:
        draw_text(d, lbl, x0 + (bw - text_width(lbl, ls)) / 2, y0 + bh + 3 * SS, ls,
                  YELLOW, shadow=GREY_XD)
    elif y0 - 4 * SS - GLYPH_H * ls * 1.25 > 0:
        draw_text(d, lbl, x0 + (bw - text_width(lbl, ls)) / 2,
                  y0 - 4 * SS - GLYPH_H * ls * 1.2, ls, YELLOW, shadow=GREY_XD)


def r_badges(img, w, h, rng):
    """The 88x31 button collection at the bottom of every personal page."""
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.7)
    horiz = w >= h
    # Two across on a wide tile, not four: at a 60pt band a 88x31 badge only
    # holds legible type if it is ~a third of the tile height.
    n = 2 if horiz else rng.randint(4, 5)
    bw = (w / 2) * 0.9 if horiz else w * 0.86      # drawn badge width
    bh = bw * 31 / 88                              # the canonical button ratio
    gap = (h - n * bh) / (n + 1) if not horiz else 0
    vocab = ["COOL", "LINK", "WEB", "HTML", "NEW", "TOP", "GIF", "56K", "MIDI", "HITS"]
    words = rng.sample(vocab, n)
    for i in range(n):
        if horiz:
            x0 = i * (w / 2) + (w / 2 - bw) / 2 + rng.uniform(-w * 0.02, w * 0.02)
            y0 = (h - bh) / 2 + rng.uniform(-h * 0.16, h * 0.16)
        else:
            x0 = (w - bw) / 2 + rng.uniform(-w * 0.05, w * 0.05)
            y0 = gap + i * (bh + gap)
        a, b = rng.choice(GRADIENTS)
        d.rectangle([x0 - 2.5 * SS, y0 - 2.5 * SS, x0 + bw + 2.5 * SS, y0 + bh + 2.5 * SS],
                    fill=BLACK)
        dither_rect(d, x0, y0, x0 + bw, y0 + bh, [a, b], blk=4 * SS,
                    vertical=rng.random() < 0.5)
        word = words[i]
        s = min(bh * 0.46 / GLYPH_H, bw * 0.8 / max(1, text_width(word, 1)))
        draw_text(d, word, x0 + (bw - text_width(word, s)) / 2,
                  y0 + (bh - GLYPH_H * s) / 2, s, WHITE, outline=BLACK)


def r_icons(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    nebula(img, w, h, rng)
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.3)
    horiz = w >= h
    kinds = rng.sample(["floppy", "envelope", "cd", "cursor", "globe"], 3 if horiz else 2)
    n = len(kinds)
    for i, k in enumerate(kinds):
        if horiz:
            cx = w * (i + 0.5) / n + rng.uniform(-w * 0.05, w * 0.05)
            cy = h * 0.5 + rng.uniform(-h * 0.12, h * 0.12)
        else:
            cx = w * 0.5 + rng.uniform(-w * 0.1, w * 0.1)
            cy = h * (i + 0.5) / n + rng.uniform(-h * 0.05, h * 0.05)
        r = min(w, h) * 0.34
        s = r * 2 / 16
        if k == "floppy":
            icon_floppy(d, cx - r, cy - r, s, rng)
        elif k == "envelope":
            icon_envelope(d, cx - r, cy - r, s)
        elif k == "cd":
            icon_cd(img, d, cx, cy, r)
        elif k == "cursor":
            icon_cursor(d, cx - r * 0.5, cy - r, s * 1.5)
        else:
            icon_globe(img, d, cx, cy, r * 0.95, rng)
            d = ImageDraw.Draw(img, "RGBA")


def r_grid_horizon(img, w, h, rng):
    """Perspective wireframe with a dithered sun -- the 'cyberspace' banner."""
    d = ImageDraw.Draw(img, "RGBA")
    hz = h * rng.uniform(0.42, 0.58)
    dither_rect(d, -10, -10, w + 10, hz, [(51, 0, 102), SPACE], blk=6 * SS, vertical=True)
    stars(d, w, hz, rng, 1.4, sparkles=False)
    sr = min(w, h) * rng.uniform(0.24, 0.34)
    sx = rng.uniform(w * 0.2, w * 0.8)
    dither_ellipse(img, sx, hz - sr * 0.1, sr, [YELLOW, ORANGE, MAGENTA], blk=5 * SS,
                   vertical=True)
    d = ImageDraw.Draw(img, "RGBA")
    for i in range(4):
        yy = hz - sr * 0.1 + sr * (0.05 + i * 0.22)
        d.rectangle([sx - sr, yy, sx + sr, yy + sr * (0.05 + i * 0.02)], fill=SPACE)
    d.rectangle([-10, hz, w + 10, h + 10], fill=BLACK)
    d.rectangle([-10, hz - 1.5 * SS, w + 10, hz + 1.5 * SS], fill=CYAN)
    gcol = rng.choice([MAGENTA, CYAN, LIME])
    vp = w * 0.5
    for k in range(-14, 15):
        d.line([vp + k * w * 0.09, hz, vp + k * w * 0.75, h + 10], fill=gcol,
               width=int(1.6 * SS))
    yy, step = hz, (h - hz) * 0.055
    while yy < h + 10:
        d.line([-10, yy, w + 10, yy], fill=gcol, width=int(1.6 * SS))
        yy += step
        step *= 1.42


def r_flame(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.8)
    horiz = w >= h
    n = 2 if horiz else 1
    for i in range(n):
        r = min(w, h) * rng.uniform(0.36, 0.5)
        cx = w * (i + 0.5) / n + rng.uniform(-w * 0.08, w * 0.08)
        cy = h * rng.uniform(0.55, 0.72)
        icon_flame(d, cx, cy, r, rng)
    word = rng.choice(["HOT!", "NEW!", "FIRE"])
    s = min(h * 0.3 / GLYPH_H, w * 0.5 / max(1, text_width(word, 1)))
    draw_text(d, word, w * 0.5 - text_width(word, s) / 2 + rng.uniform(-w * 0.2, w * 0.2),
              h * rng.uniform(0.04, 0.14), s, YELLOW, outline=RED)


def r_wallpaper(img, w, h, rng):
    """A swatch of tiled background, the kind that came with the free host."""
    d = ImageDraw.Draw(img, "RGBA")
    kind = rng.choice(["check", "plaid", "brick", "dots", "zig"])
    a, b = rng.choice([(TEAL, SPACE), (PURPLE, (51, 0, 102)), (NAVY, SPACE),
                       (GREY_XD, BLACK), ((0, 102, 102), (0, 51, 51)),
                       ((102, 0, 51), (51, 0, 51))])
    cell = min(w, h) * rng.uniform(0.16, 0.3)
    d.rectangle([-10, -10, w + 10, h + 10], fill=b)
    if kind == "check":
        for j in range(int(h / cell) + 2):
            for i in range(int(w / cell) + 2):
                if (i + j) % 2 == 0:
                    d.rectangle([i * cell, j * cell, (i + 1) * cell, (j + 1) * cell], fill=a)
    elif kind == "plaid":
        for i in range(int(w / cell) + 2):
            d.rectangle([i * cell, -10, i * cell + cell * 0.35, h + 10], fill=a)
        for j in range(int(h / cell) + 2):
            d.rectangle([-10, j * cell, w + 10, j * cell + cell * 0.35], fill=a + (150,))
    elif kind == "brick":
        bhh = cell * 0.62
        for j in range(int(h / bhh) + 2):
            off = 0 if j % 2 == 0 else cell
            for i in range(-1, int(w / (cell * 2)) + 2):
                d.rectangle([off + i * cell * 2 + 2 * SS, j * bhh + 2 * SS,
                             off + (i + 1) * cell * 2 - 2 * SS, (j + 1) * bhh - 2 * SS],
                            fill=a)
    elif kind == "dots":
        for j in range(int(h / cell) + 2):
            for i in range(int(w / cell) + 2):
                cx = i * cell + (cell / 2 if j % 2 else 0)
                d.ellipse([cx - cell * 0.24, j * cell - cell * 0.24,
                           cx + cell * 0.24, j * cell + cell * 0.24], fill=a)
    else:
        for j in range(int(h / cell) + 3):
            pts = []
            for i in range(int(w / cell) + 3):
                pts.append((i * cell, j * cell + (0 if i % 2 else cell * 0.4)))
            d.line(pts, fill=a, width=int(2.5 * SS))
    # a row of the gradient "bullet" spheres that marked every list item
    n = rng.randint(3, 5) if w >= h else rng.randint(4, 6)
    r = min(w, h) * 0.15
    for i in range(n):
        if w >= h:
            cx, cy = w * (i + 0.5) / n, h * 0.5 + rng.uniform(-h * 0.1, h * 0.1)
        else:
            cx, cy = w * 0.5 + rng.uniform(-w * 0.1, w * 0.1), h * (i + 0.5) / n
        col = RAINBOW[(i * 2) % len(RAINBOW)]
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=BLACK)
        d.ellipse([cx - r * 0.88, cy - r * 0.88, cx + r * 0.88, cy + r * 0.88], fill=col)
        d.ellipse([cx - r * 0.42, cy - r * 0.55, cx + r * 0.1, cy - r * 0.1], fill=WHITE)


def r_comet(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    nebula(img, w, h, rng)
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.8)
    for j in range(rng.randint(2, 3)):
        a = rng.uniform(0, 2 * math.pi)
        cx, cy = rng.uniform(w * 0.15, w * 0.85), rng.uniform(h * 0.15, h * 0.85)
        big = (j == 0)
        L = max(w, h) * (rng.uniform(1.0, 1.5) if big else rng.uniform(0.4, 0.7))
        col = rng.choice([CYAN, MAGENTA, YELLOW, WHITE])
        n = 40
        for i in range(n):
            t = i / n
            x = cx - math.cos(a) * L * t
            y = cy - math.sin(a) * L * t
            rr = min(w, h) * (0.13 if big else 0.06) * (1 - t) ** 0.8
            if rr > 0.5:
                d.ellipse([x - rr, y - rr, x + rr, y + rr],
                          fill=col + (int(240 * (1 - t) ** 0.7),))
        k = 0.42 if big else 0.2
        sparkle(d, cx, cy, min(w, h) * k, WHITE)
        sparkle(d, cx, cy, min(w, h) * k * 0.62, col)
        d.ellipse([cx - min(w, h) * k * 0.12, cy - min(w, h) * k * 0.12,
                   cx + min(w, h) * k * 0.12, cy + min(w, h) * k * 0.12], fill=WHITE)


def r_progress(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.7)
    horiz = w >= h
    if horiz:
        bw, bh = w * rng.uniform(0.8, 1.05), h * rng.uniform(0.34, 0.44)
    else:
        bw, bh = w * rng.uniform(0.86, 1.0), h * rng.uniform(0.16, 0.22)
    x0 = (w - bw) / 2
    y0 = h * rng.uniform(0.44, 0.58)
    word = rng.choice(["LOADING", "PLEASE WAIT", "DOWNLOADING", "CONNECTING"])
    s = min((y0 - h * 0.06) * 0.9 / GLYPH_H, w * 0.95 / max(1, text_width(word, 1)))
    draw_text(d, word, (w - text_width(word, s)) / 2, y0 - GLYPH_H * s - 4 * SS, s,
              CYAN, shadow=NAVY)
    bevel(d, x0, y0, x0 + bw, y0 + bh, BLACK, t=2.5 * SS, raised=False)
    ix, iy = x0 + 4 * SS, y0 + 4 * SS
    iw, ih = bw - 8 * SS, bh - 8 * SS
    frac = rng.uniform(0.25, 0.85)
    blkw = ih * 0.55
    x = ix
    while x + blkw < ix + iw * frac:
        d.rectangle([x, iy, x + blkw * 0.78, iy + ih], fill=NAVY)
        x += blkw
    pct = f"{int(frac * 100)}%"
    ps = min(h * 0.16, ih * 0.9) / GLYPH_H
    if y0 + bh + GLYPH_H * ps < h:
        draw_text(d, pct, (w - text_width(pct, ps)) / 2, y0 + bh + 3 * SS, ps, WHITE)


def _tool_button(d, x0, y0, s, rng):
    bevel(d, x0, y0, x0 + s, y0 + s, SILVER, t=2 * SS)
    kind = rng.random()
    ix, iy, k = x0 + s * 0.5, y0 + s * 0.5, s * 0.3
    if kind < 0.3:
        gl = rng.choice(["<", ">", "X", "?", "@", "H", "E"])
        gs = s * 0.44 / GLYPH_H
        draw_text(d, gl, ix - text_width(gl, gs) / 2, iy - GLYPH_H * gs / 2, gs,
                  rng.choice([BLACK, NAVY, GREEN, RED]))
    elif kind < 0.55:                                   # coloured disc
        d.ellipse([ix - k, iy - k, ix + k, iy + k], fill=rng.choice(RAINBOW))
        d.ellipse([ix - k, iy - k, ix + k, iy + k], outline=BLACK, width=int(1.5 * SS))
    elif kind < 0.78:                                   # tiny page icon
        d.rectangle([ix - k * 0.7, iy - k, ix + k * 0.7, iy + k], fill=WHITE)
        d.rectangle([ix - k * 0.7, iy - k, ix + k * 0.7, iy + k], outline=BLACK,
                    width=int(1.2 * SS))
        for m in range(3):
            d.rectangle([ix - k * 0.45, iy - k * 0.5 + m * k * 0.45,
                         ix + k * 0.45, iy - k * 0.36 + m * k * 0.45], fill=AZURE)
    else:                                               # home / arrow triangle
        d.polygon([(ix, iy - k), (ix + k, iy + k * 0.7), (ix - k, iy + k * 0.7)],
                  fill=rng.choice([NAVY, GREEN, RED, MAGENTA]))


def r_chrome_strip(img, w, h, rng):
    """A slab of raw OS furniture: a toolbar, or a scrollbar with its arrows."""
    d = ImageDraw.Draw(img, "RGBA")
    horiz = w >= h
    d.rectangle([-10, -10, w + 10, h + 10], fill=SPACE)
    if horiz:
        bh = h * rng.uniform(0.7, 0.94)
        y0 = (h - bh) / 2
        bevel(d, -10, y0, w + 10, y0 + bh, SILVER, t=3 * SS)
        bs = bh * 0.68
        x = 6 * SS
        while x < w:
            if rng.random() < 0.16:                     # groove separator
                d.rectangle([x, y0 + bh * 0.15, x + 1.5 * SS, y0 + bh * 0.85], fill=GREY_D)
                d.rectangle([x + 1.5 * SS, y0 + bh * 0.15, x + 3 * SS, y0 + bh * 0.85],
                            fill=WHITE)
                x += 9 * SS
                continue
            _tool_button(d, x, y0 + (bh - bs) / 2, bs, rng)
            x += bs * 1.22
    else:
        # Scrollbar down one side, tool buttons stacked beside it.
        sbw = w * 0.34
        on_left = rng.random() < 0.5
        sx = 3 * SS if on_left else w - sbw - 3 * SS
        bx = sx + sbw + 6 * SS if on_left else 3 * SS
        bw = w - sbw - 15 * SS

        bevel(d, bx, -10, bx + bw, h + 10, SILVER, t=3 * SS)
        bs = bw * 0.74
        y = 8 * SS
        while y < h:
            _tool_button(d, bx + (bw - bs) / 2, y, bs, rng)
            y += bs * 1.3

        # trough: a 50% checker of grey on white, the Win95 desktop dither
        cell = 4 * SS
        d.rectangle([sx, -10, sx + sbw, h + 10], fill=WHITE)
        for j in range(int((h + 20) / cell) + 1):
            for i in range(int(sbw / cell) + 1):
                if (i + j) % 2 == 0:
                    d.rectangle([sx + i * cell, -10 + j * cell,
                                 sx + (i + 1) * cell - 1, -10 + (j + 1) * cell - 1],
                                fill=GREY)
        d.rectangle([sx, -10, sx + sbw, h + 10], outline=GREY_XD, width=int(1.5 * SS))
        # arrow buttons top and bottom
        for ay, up in ((0.0, True), (h - sbw, False)):
            bevel(d, sx, ay, sx + sbw, ay + sbw, SILVER, t=2.5 * SS)
            cxx, cyy, k = sx + sbw / 2, ay + sbw / 2, sbw * 0.22
            if up:
                d.polygon([(cxx, cyy - k), (cxx + k, cyy + k * 0.8),
                           (cxx - k, cyy + k * 0.8)], fill=BLACK)
            else:
                d.polygon([(cxx, cyy + k), (cxx + k, cyy - k * 0.8),
                           (cxx - k, cyy - k * 0.8)], fill=BLACK)
        th = h * rng.uniform(0.26, 0.42)
        ty = rng.uniform(sbw + 4 * SS, max(sbw + 5 * SS, h - sbw - th - 4 * SS))
        bevel(d, sx, ty, sx + sbw, ty + th, SILVER, t=3 * SS)
        for k in (-1, 0, 1):
            yy = ty + th / 2 + k * 6 * SS
            d.rectangle([sx + sbw * 0.24, yy, sx + sbw * 0.76, yy + 1.5 * SS], fill=GREY_D)
            d.rectangle([sx + sbw * 0.24, yy + 1.5 * SS, sx + sbw * 0.76, yy + 3 * SS],
                        fill=WHITE)


def r_bigglyph(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    nebula(img, w, h, rng)
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.1)
    horiz = w >= h
    word = rng.choice(["@", "WWW", "E-MAIL", "HTTP", "1996", "56K", "HTML"]) if horiz \
        else rng.choice(["@", "!", "?", "56K", "WEB", "WWW", "NEW"])
    s = fit_scale(word, w * 0.9, h * 0.78)
    x = (w - text_width(word, s)) / 2 + rng.uniform(-w * 0.04, w * 0.04)
    y = (h - GLYPH_H * s) / 2
    bright = [MAGENTA, CYAN, LIME, YELLOW, HOTPINK, ORANGE, AZURE, WHITE]
    cols = [rng.choice(bright) for _ in word]
    draw_text(d, word, x, y, s, [BLACK] * len(word))  # shadow slab
    draw_text(d, word, x - s * 0.9, y - s * 0.9, s, cols)
    for _ in range(rng.randint(2, 4)):
        sparkle(d, rng.uniform(0, w), rng.uniform(0, h), rng.uniform(8, 18) * SS, WHITE)


def r_smiley(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.0)
    horiz = w >= h
    n = 2 if horiz and rng.random() < 0.5 else 1
    for i in range(n):
        r = min(w, h) * (0.34 if n == 1 else 0.3)
        cx = w * (i + 0.5) / n + rng.uniform(-w * 0.05, w * 0.05)
        cy = h * 0.5 + rng.uniform(-h * 0.08, h * 0.08)
        icon_smiley(img, d, cx, cy, r)
        d = ImageDraw.Draw(img, "RGBA")
    for _ in range(rng.randint(3, 6)):
        sparkle(d, rng.uniform(0, w), rng.uniform(0, h), rng.uniform(6, 16) * SS,
                rng.choice([CYAN, MAGENTA, WHITE]))


def r_glitch(img, w, h, rng):
    """Tape damage: displaced colour bars, dropout, a bit of shouted text."""
    d = ImageDraw.Draw(img, "RGBA")
    dither_rect(d, -10, -10, w + 10, h + 10,
                [rng.choice([(51, 0, 102), (0, 51, 102)]), SPACE], blk=8 * SS, vertical=True)
    stars(d, w, h, rng, 0.6, sparkles=False)
    # SMPTE-ish colour bars, chopped
    bars = [WHITE, YELLOW, CYAN, LIME, MAGENTA, RED, BLUE]
    bh = h * rng.uniform(0.3, 0.55)
    by = rng.uniform(0, h - bh)
    n = len(bars)
    for i, c in enumerate(bars):
        d.rectangle([w * i / n, by, w * (i + 1) / n, by + bh], fill=c)
    # tape dropout slices through the bars
    for _ in range(rng.randint(2, 5)):
        sy = rng.uniform(by, by + bh)
        sh = rng.uniform(2, 7) * SS
        off = rng.uniform(-w * 0.25, w * 0.25)
        d.rectangle([-10, sy, w + 10, sy + sh], fill=SPACE)
        d.rectangle([off, sy, off + w * 0.4, sy + sh], fill=rng.choice([WHITE, CYAN]))
    word = rng.choice(["NO SIGNAL", "REC", "PLAY", "TRACKING", "PAUSE"])
    s = min(h * 0.22 / GLYPH_H, w * 0.8 / max(1, text_width(word, 1)))
    draw_text(d, word, rng.uniform(0, max(1, w - text_width(word, s))),
              rng.uniform(0, max(1, h - GLYPH_H * s)), s, WHITE, shadow=BLACK)


def r_starburst(img, w, h, rng):
    """The 'NEW!' explosion badge."""
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.9)
    cx, cy = w * 0.5 + rng.uniform(-w * 0.12, w * 0.12), h * 0.5
    R = min(w, h) * rng.uniform(0.46, 0.58)
    spikes = rng.choice([10, 12, 14])
    for scale_, col in ((1.0, BLACK), (0.92, rng.choice([RED, MAGENTA, ORANGE]))):
        pts = []
        for i in range(spikes * 2):
            a = i * math.pi / spikes + 0.2
            rr = R * scale_ * (1.0 if i % 2 == 0 else 0.58)
            pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
        d.polygon(pts, fill=col)
    word = rng.choice(["NEW!", "HOT!", "FREE", "WOW!", "COOL"])
    s = min(R * 0.9 / GLYPH_H, R * 1.5 / max(1, text_width(word, 1)))
    draw_text(d, word, cx - text_width(word, s) / 2, cy - GLYPH_H * s / 2, s, YELLOW,
              outline=BLACK)
    for _ in range(rng.randint(2, 4)):
        sparkle(d, rng.uniform(0, w), rng.uniform(0, h), rng.uniform(8, 18) * SS, WHITE)


def r_link_chain(img, w, h, rng):
    """Beveled nav buttons with arrows -- the web ring strip."""
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 0.8)
    horiz = w >= h
    labels = ["<", "HOME", ">"] if horiz else ["<", "^", ">"]
    n = len(labels)
    for i, lab in enumerate(labels):
        if horiz:
            bw = w / n * 0.86
            bh = h * rng.uniform(0.52, 0.66)
            x0 = w * i / n + (w / n - bw) / 2
            y0 = (h - bh) / 2
        else:
            bw = w * 0.8
            bh = h / n * 0.7
            x0 = (w - bw) / 2
            y0 = h * i / n + (h / n - bh) / 2
        a, b = rng.choice(GRADIENTS)
        d.rectangle([x0 - 2.5 * SS, y0 - 2.5 * SS, x0 + bw + 2.5 * SS, y0 + bh + 2.5 * SS],
                    fill=BLACK)
        bevel(d, x0, y0, x0 + bw, y0 + bh, SILVER, t=3 * SS)
        dither_rect(d, x0 + 5 * SS, y0 + 5 * SS, x0 + bw - 5 * SS, y0 + bh - 5 * SS,
                    [a, b], blk=4 * SS, vertical=True)
        s = min((bh - 12 * SS) * 0.8 / GLYPH_H,
                (bw - 12 * SS) * 0.9 / max(1, text_width(lab, 1)))
        draw_text(d, lab, x0 + bw / 2 - text_width(lab, s) / 2,
                  y0 + bh / 2 - GLYPH_H * s / 2, s, WHITE, outline=BLACK)


def r_email_shout(img, w, h, rng):
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.0)
    horiz = w >= h
    r = min(w, h) * 0.34
    if horiz:
        cx = w * rng.uniform(0.16, 0.24)
        cy = h * 0.5
        icon_envelope(d, cx - r, cy - r * 0.9, r * 2 / 16)
        tx = cx + r * 1.25
        word = rng.choice(["E-MAIL ME", "MAIL ME", "SIGN IT", "SAY HI"])
        s = fit_scale(word, w - tx - 14 * SS, h * 0.4)
        draw_text(d, word, tx, cy - GLYPH_H * s / 2, s,
                  rng.choice([YELLOW, CYAN, LIME]), shadow=GREY_XD)
    else:
        cx, cy = w * 0.5, h * 0.24
        icon_envelope(d, cx - r, cy - r * 0.9, r * 2 / 16)
        letters = "MAIL"
        y0 = cy + r * 1.25
        step_h = (h - y0 - 6 * SS) / len(letters)
        s = min(w * 0.42 / GLYPH_W, step_h / (GLYPH_H + 2))
        step = (GLYPH_H + 2) * s
        for i, ch in enumerate(letters):
            draw_text(d, ch, cx - GLYPH_W * s / 2, y0 + i * step, s,
                      RAINBOW[i % len(RAINBOW)], shadow=GREY_XD)
    for _ in range(rng.randint(2, 4)):
        sparkle(d, rng.uniform(0, w), rng.uniform(0, h), rng.uniform(6, 14) * SS, WHITE)


RECIPES = [
    r_starfield, r_rainbow_rule, r_marquee, r_construction, r_win95_window,
    r_dialog, r_dither_panel, r_globe, r_counter, r_badges, r_icons,
    r_grid_horizon, r_flame, r_wallpaper, r_comet, r_progress, r_chrome_strip,
    r_bigglyph, r_smiley, r_glitch, r_starburst, r_link_chain, r_email_shout,
]

# ---------------------------------------------------------------- CRT pass


def scanlines(img, strength=0.14, period=6):
    """Horizontal raster lines. The period divides 240 and 480 exactly, so
    the texture stays continuous where tiles butt together."""
    w, h = img.size
    veil = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(veil)
    a = int(255 * strength)
    for y in range(0, h, period):
        d.rectangle([0, y, w, y + period // 3], fill=(0, 0, 0, a))
    return Image.alpha_composite(img.convert("RGBA"), veil)


def chroma_split(img, dx=1):
    """Cheap NTSC fringe: shove red and blue apart by a pixel. Offsets wrap,
    so tile edges stay filled and seams stay invisible."""
    r, g, b = img.convert("RGB").split()
    r = ImageChops.offset(r, -dx, 0)
    b = ImageChops.offset(b, dx, 0)
    return Image.merge("RGB", (r, g, b)).convert("RGBA")


def tape_damage(img, rng):
    """Displace a couple of horizontal slices, as if the tracking is off."""
    w, h = img.size
    out = img.copy()
    for _ in range(rng.randint(1, 3)):
        y0 = rng.randrange(0, h - 6)
        sh = rng.randint(3, 10)
        band = out.crop((0, y0, w, min(h, y0 + sh)))
        band = ImageChops.offset(band, rng.choice([-1, 1]) * rng.randint(4, 22), 0)
        out.paste(band, (0, y0))
    if rng.random() < 0.5:
        d = ImageDraw.Draw(out, "RGBA")
        y = rng.randrange(0, h - 2)
        d.rectangle([0, y, w, y + rng.randint(1, 2)], fill=(255, 255, 255, 110))
    return out


# ---------------------------------------------------------------- assembly


def render(size, recipe, rng, glitchy=False):
    w, h = size[0] * SS, size[1] * SS
    img = Image.new("RGBA", (w, h), SPACE + (255,))
    recipe(img, w, h, rng)
    out = img.resize(size, Image.LANCZOS)
    if glitchy:
        out = tape_damage(out, rng)
    out = scanlines(out)
    if rng.random() < 0.55:
        out = chroma_split(out, dx=1)
    return out.convert("RGB")


class Deck:
    """Deals recipes from reshuffled full passes of the set.

    Sampling independently per edge left whole recipes unused by chance;
    dealing from a deck guarantees every motif shows up, and that no edge
    repeats one until the rest have had a turn.
    """

    def __init__(self, rng):
        self.rng = rng
        self.pile = []

    def deal(self, n):
        out, held = [], []
        while len(out) < n:
            if not self.pile:
                self.pile = RECIPES[:]
                self.rng.shuffle(self.pile)
            card = self.pile.pop()
            # A pass boundary inside an edge could otherwise hand it the same
            # recipe twice; set those aside for the next edge instead.
            if card in out and len(out) < len(RECIPES):
                held.append(card)
                continue
            out.append(card)
        self.pile = held + self.pile
        return out


def make_corner(which, rng):
    """Corners are fixed anchors, so the frame reads as deliberately framed."""
    w, h = CORNER[0] * SS, CORNER[1] * SS
    img = Image.new("RGBA", (w, h), SPACE + (255,))
    d = ImageDraw.Draw(img, "RGBA")
    stars(d, w, h, rng, 1.2)

    if which == "tl":
        # A window's own top-left corner, bleeding down and right.
        bevel(d, 8 * SS, 10 * SS, w + 40 * SS, h + 40 * SS, SILVER, t=3 * SS)
        tb = 46 * SS
        dither_rect(d, 13 * SS, 15 * SS, w + 20 * SS, 15 * SS + tb, [NAVY, AZURE], blk=5 * SS)
        ts = tb * 0.5 / GLYPH_H
        draw_text(d, "MY PAGE", 20 * SS, 15 * SS + (tb - GLYPH_H * ts) / 2, ts, WHITE)
        cy0 = 15 * SS + tb + 8 * SS
        d.rectangle([13 * SS, cy0, w + 20 * SS, h + 20 * SS], fill=WHITE)
        # page content: a rainbow rule and a few lines of "text"
        dither_rect(d, 20 * SS, cy0 + 12 * SS, w + 10 * SS, cy0 + 26 * SS,
                    RAINBOW, blk=4 * SS)
        for i, lw in enumerate((150, 190, 110)):
            d.rectangle([20 * SS, cy0 + (38 + i * 18) * SS,
                         (20 + lw) * SS, cy0 + (46 + i * 18) * SS],
                        fill=[GREY, AZURE, GREY][i])
        icon_globe(img, d, 62 * SS, 186 * SS, 50 * SS, rng)
    elif which == "tr":
        th = 150 * SS
        d.rectangle([-10, 40 * SS, w + 10, 40 * SS + th], fill=BLACK)
        pitch = 62 * SS
        k = -4
        while k * pitch < w + th + pitch:
            x = k * pitch
            d.polygon([(x, 40 * SS + th), (x + pitch * 0.55, 40 * SS + th),
                       (x + pitch * 0.55 + th, 40 * SS), (x + th, 40 * SS)], fill=AMBER)
            k += 1
        d.rectangle([-10, 40 * SS, w + 10, 43 * SS], fill=BLACK)
        d.rectangle([-10, 40 * SS + th - 3 * SS, w + 10, 40 * SS + th], fill=BLACK)
        icon_cone(d, 150 * SS, 92 * SS, 5.2 * SS)
        icon_barrel(d, 24 * SS, 96 * SS, 4.4 * SS)
    elif which == "bl":
        digits = "".join(rng.choice("0123456789") for _ in range(4))
        bw, bh = 190 * SS, 66 * SS
        x0, y0 = 26 * SS, 108 * SS
        bevel(d, x0, y0, x0 + bw, y0 + bh, SILVER, t=2.5 * SS, raised=False)
        d.rectangle([x0 + 5 * SS, y0 + 5 * SS, x0 + bw - 5 * SS, y0 + bh - 5 * SS], fill=BLACK)
        s = (bh - 22 * SS) / GLYPH_H
        tw = text_width(digits, s)
        draw_text(d, digits, x0 + (bw - tw) / 2, y0 + (bh - GLYPH_H * s) / 2, s, LIME)
        ls = 20 * SS / GLYPH_H
        draw_text(d, "HITS", x0 + (bw - text_width("HITS", ls)) / 2, y0 - 26 * SS, ls,
                  YELLOW, shadow=GREY_XD)
        for i, c in enumerate(RAINBOW):
            d.rectangle([-10 + i * (w + 20) / len(RAINBOW), 10 * SS,
                         -10 + (i + 1) * (w + 20) / len(RAINBOW), 34 * SS], fill=c)
    else:  # br
        icon_cd(img, d, 72 * SS, 74 * SS, 52 * SS)
        d = ImageDraw.Draw(img, "RGBA")
        icon_floppy(d, 132 * SS, 30 * SS, 5.6 * SS, rng)
        bw, bh = 190 * SS, 62 * SS
        x0, y0 = 25 * SS, 150 * SS
        d.rectangle([x0 - 3 * SS, y0 - 3 * SS, x0 + bw + 3 * SS, y0 + bh + 3 * SS], fill=BLACK)
        dither_rect(d, x0, y0, x0 + bw, y0 + bh, [MAGENTA, BLUE], blk=5 * SS)
        s = 26 * SS / GLYPH_H
        draw_text(d, "800X600", x0 + (bw - text_width("800X600", s)) / 2,
                  y0 + (bh - GLYPH_H * s) / 2, s, WHITE, outline=BLACK)

    out = img.resize(CORNER, Image.LANCZOS)
    out = scanlines(out)
    return out.convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.dirname(os.path.abspath(__file__)))
    ap.add_argument("--seed", type=int, default=1996)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)

    rng = random.Random(args.seed)
    deck = Deck(rng)
    written = 0

    for edge in ("top", "bottom", "left", "right"):
        count = COUNTS[edge]
        size = H_TILE if edge in ("top", "bottom") else V_TILE
        picks = deck.deal(count)
        for i, recipe in enumerate(picks, 1):
            glitchy = rng.random() < 0.3
            img = render(size, recipe, rng, glitchy)
            img.save(os.path.join(args.out, f"{edge}-{i}.png"))
            written += 1

    for name in ("tl", "tr", "bl", "br"):
        make_corner(name, rng).save(os.path.join(args.out, f"corner-{name}.png"))
        written += 1

    print(f"wrote {written} images to {args.out}")


if __name__ == "__main__":
    main()
