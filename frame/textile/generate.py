#!/usr/bin/env python3
"""
Generate "textile" frame tiles for screenframe.lua.

A library of cloths: knitted charts (Fair Isle, Nordic, kilim, argyle,
houndstooth) drawn on a stitch grid, and printed / dyed / stitched cloths
(night sky, scattered squares, sashiko, mudcloth, ikat, gingham) drawn as
continuous fields with sub-cell motif placement. The families differ in
DENSITY and RHYTHM, not just motif, so the frame can be dense and banded one
day and sparse and scattered the next.

    python3 generate.py [--out DIR] [--seed N] [--chart NAME] [--colourway NAME]
    python3 generate.py --list                # families + colourways
    python3 generate.py --all [--root DIR]    # every shipped family, one folder each

Why this can be tiled in any order
----------------------------------
screenframe.lua deals tiles from reshuffled decks (`tileSequence`), so tile 17
may be variant 3 and tile 18 variant 11, and adjacent tiles are always
different variants. For the band to read as one piece of yardage rather than
12 unrelated swatches, two rules hold for every family:

  1. GEOMETRY IS SHARED AND PERIODIC. Every variant draws the same pattern in
     the same phase, and the pattern is exactly periodic with PERIOD cells
     along the band. An edge tile is exactly two repeats, a corner exactly
     one, so the rhythm continues across every seam. Grid families snap to the
     stitch grid; scattered families place motifs at arbitrary sub-cell
     positions but from a point set defined once over [0, PERIOD) and stamped
     at u + k*PERIOD, with the k = -1 and k = reps copies drawn too so a motif
     straddling a seam is drawn identically by both tiles.
  2. COLOUR IS ANCHORED AT THE SEAMS. Everything variant-specific is faded in
     by bloom(u / LONG), a raised cosine with ONE full wave per tile. It is
     zero at both tile edges, and because its period (one tile) is an exact
     multiple of the geometry period (half a tile), a motif drawn at u by one
     tile and at u + LONG by its neighbour gets the *same* colour. Variant-
     independent base colours therefore meet variant-independent base colours
     at every joint, whichever two variants land there.

Corners are mitred: the band reflected about its 45 degree diagonal, i.e.
field(depth = min(r,c), along = max(r,c)). For grid families that is
chart[min][max]; for painted families it is the square one-repeat band pasted
over its own transpose through a triangular mask, which is the same thing at
pixel resolution. A corner is exactly one repeat, so the phase continues into
the adjacent edge tiles.

Output: top-N.png, bottom-N.png, left-N.png, right-N.png, corner-*.png,
plus a theme.lua whose fill matches the colourway's ground.
"""

import argparse
import colorsys
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw

# ---------------------------------------------------------------- geometry

SS = 4            # supersample; ImageDraw has no antialiasing
CELL = 15         # final px per stitch cell
BAND = 16         # cells across the depth of the band
PERIOD = 16       # cells along the band per pattern repeat
LONG = 32         # cells along the band in one edge tile (= 2 repeats)

H_TILE = (LONG * CELL, BAND * CELL)   # 480 x 240, aspect 2:1
V_TILE = (BAND * CELL, LONG * CELL)   # 240 x 480, aspect 1:2
CORNER = (BAND * CELL, BAND * CELL)   # 240 x 240

U = CELL * SS     # supersampled px per cell

COUNTS = {"top": 12, "bottom": 12, "left": 12, "right": 12}

# Edge-dependent offset into the accent list, so the four sides of the frame
# are in the same cloth but not marching in lockstep.
EDGE_OFFSET = {"top": 0, "bottom": 3, "left": 1, "right": 4}


# ---------------------------------------------------------------- colour

def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def shade(c, f):
    return tuple(max(0, min(255, int(round(v * f)))) for v in c)


def lighten(c, t):
    return mix(c, (255, 255, 255), t)


def darken(c, t):
    return mix(c, (0, 0, 0), t)


def complement(c, turn=0.5, sat=1.0):
    """Opposite side of the wheel, kept at a wearable saturation."""
    h, l, s = colorsys.rgb_to_hls(*[v / 255 for v in c])
    r, g, b = colorsys.hls_to_rgb((h + turn) % 1.0, l, min(1.0, s * sat))
    return (int(r * 255), int(g * 255), int(b * 255))


def rgba(c, a=255):
    return tuple(c) + (int(max(0, min(255, a))),)


def clamp(x, lo, hi):
    return lo if x < lo else (hi if x > hi else x)


def smoothstep(e0, e1, x):
    if e1 == e0:
        return 0.0 if x < e0 else 1.0
    t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def band_of(v, lo, hi, soft):
    """1 inside [lo, hi], falling off over `soft` cells on each side."""
    return smoothstep(lo - soft, lo + soft, v) * (1.0 - smoothstep(hi - soft, hi + soft, v))


def wrap_delta(x, p=PERIOD):
    """Shortest signed distance on a circle of circumference p."""
    return ((x + p * 0.5) % p) - p * 0.5


# ---------------------------------------------------------------- charts
# '.' ground   'a' main yarn   'b' secondary yarn   'c' accent / heart
#
# Every chart is 16 rows (band depth, row 0 = outer edge) x 16 cols (one
# repeat along the band). Charts are mirror-symmetric on both axes so the
# mitred corners and the flipped bottom/right edges stay coherent.

FAIRISLE = (
    "................",
    "aaaaaaaaaaaaaaaa",
    "................",
    ".bb..cc..cc..bb.",
    ".......aa.......",
    "......a..a......",
    "b....a....a....b",
    ".b..a..cc..a..b.",
    ".b..a..cc..a..b.",
    "b....a....a....b",
    "......a..a......",
    ".......aa.......",
    ".bb..cc..cc..bb.",
    "................",
    "aaaaaaaaaaaaaaaa",
    "................",
)

NORDIC = (
    "................",
    ".bb..cc..cc..bb.",
    "aaaaaaaaaaaaaaaa",
    "................",
    ".......aa.......",
    "....a..aa..a....",
    ".....a.aa.a.....",
    "b.....acca.....b",
    "b.....acca.....b",
    ".....a.aa.a.....",
    "....a..aa..a....",
    ".......aa.......",
    "................",
    "aaaaaaaaaaaaaaaa",
    ".bb..cc..cc..bb.",
    "................",
)

KILIM = (
    "a......aa......a",
    "...aa......aa...",
    "..a..a....a..a..",
    ".a....a..a....a.",
    "................",
    ".......bb.......",
    "a.....b..b.....a",
    "a....b.cc.b....a",
    "a....b.cc.b....a",
    "a.....b..b.....a",
    ".......bb.......",
    "................",
    ".a....a..a....a.",
    "..a..a....a..a..",
    "...aa......aa...",
    "a......aa......a",
)


def _lattice():
    """Diamond net (argyle / dot-and-diamond lattice), built by formula.

    Outline where |r-7.5| + |c-7.5| == 8 gives a diamond whose vertices land
    exactly on the cell boundaries of the repeat, so the net runs unbroken
    from tile to tile. A smaller diamond at 4 and a 2x2 heart fill it out.
    """
    rows = []
    for r in range(BAND):
        line = ""
        for c in range(PERIOD):
            d = abs(r - 7.5) + abs(c - 7.5)
            if d == 8:
                line += "a"
            elif d == 4:
                line += "b"
            elif d == 1:
                line += "c"
            else:
                line += "."
        rows.append(line)
    return tuple(rows)


LATTICE = _lattice()


def _houndstooth():
    """Classic 4-thread houndstooth, on a 4-cell repeat.

    The dogtooth is a 4x4 checkerboard sheared by its own diagonal: solid
    2x2 blocks on one diagonal, plus the barbs that make the tooth. 4 divides
    both BAND and PERIOD, so it is exactly periodic in both directions and
    survives the mitre and the flips unchanged. Dense, allover, monochrome --
    the opposite rhythm to a banded Fair Isle.
    """
    unit = (
        "aa..",
        "aa..",
        "..aa",
        "..aa",
    )
    rows = []
    for r in range(BAND):
        line = ""
        for c in range(PERIOD):
            # base check
            sym = unit[r % 4][c % 4]
            # barbs: the diagonal spurs that turn a check into a dogtooth
            if sym == "." and (r % 4, c % 4) in ((0, 3), (1, 2), (2, 1), (3, 0)):
                sym = "a"
            if sym == "a" and (r % 4, c % 4) in ((0, 0), (2, 2)):
                sym = "b"
            line += sym
        rows.append(line)
    return tuple(rows)


HOUNDSTOOTH = _houndstooth()


def _zigzag(c, span=8):
    """0 .. span-1 .. 0 over 2*span columns. Continuous across the repeat."""
    k = c % (2 * span)
    return k if k < span else (2 * span - 1 - k)


def _herringbone():
    """Broken twill: a 2/2 diagonal that reverses every 4 columns.

    The reversal is what makes it a herringbone rather than a plain twill, and
    the reversal points sit on a 4-column grid that divides the repeat, so
    the chevron is unbroken from tile to tile.
    """
    rows = []
    for r in range(BAND):
        line = ""
        for c in range(PERIOD):
            k = _zigzag(c, 4)
            sym = "a" if (r + k) % 4 < 2 else "."
            if c % 4 == 0:                  # the pick line at each reversal
                sym = "b" if sym == "." else sym
            line += sym
        rows.append(line)
    return tuple(rows)


HERRINGBONE = _herringbone()


def _birdseye():
    """Dobby birdseye: one tiny spot every four stitches, nothing else.

    The sparsest of the grid families, and the quietest -- an allover pinhead
    texture with no bands, no motif and no direction.
    """
    rows = []
    for r in range(BAND):
        line = ""
        for c in range(PERIOD):
            if r % 4 == 0 and c % 4 == 0:
                line += "a"
            elif r % 4 == 2 and c % 4 == 2:
                line += "b"
            else:
                line += "."
        rows.append(line)
    return tuple(rows)


BIRDSEYE = _birdseye()


def _chevron():
    """Bold flatweave zigzag: wide stripes marching up and down the band.

    Two yarns and ground, never the `c` role. `c` is anchored on a colour that
    CHANGES with the variant, which is only safe for a motif drawn well away
    from the tile edge; a chevron runs right through the edge, so putting `c`
    in it puts a different colour on each side of every joint. Measured, that
    mistake cost 12/255 of mean-colour step across a seam -- four times the
    shipped Fair Isle -- and it was plainly visible.
    """
    rows = []
    for r in range(BAND):
        line = ""
        for c in range(PERIOD):
            k = (r + _zigzag(c)) % 6
            line += "a" if k < 2 else ("b" if k in (3, 5) else ".")
        rows.append(line)
    return tuple(rows)


CHEVRON = _chevron()


def _sampler():
    """Cross-stitch sampler: little X's between dashed rules, on even linen."""
    g = [["." for _ in range(PERIOD)] for _ in range(BAND)]
    for c in range(0, PERIOD, 2):
        g[1][c] = "a"
        g[BAND - 2][c] = "a"
    for r0 in (5, 10):
        for c0 in (3, 12):
            for dr, dc in ((-1, -1), (-1, 1), (0, 0), (1, -1), (1, 1)):
                g[r0 + dr][c0 + dc] = "c"
        for c0 in (7, 8):
            g[r0][c0] = "b"
    for r in range(BAND):
        for c in range(PERIOD):
            if abs(r - 7.5) + abs(c - 7.5) == 2:
                g[r][c] = "b"
    return tuple("".join(row) for row in g)


SAMPLER = _sampler()


# ---------------------------------------------------------------- colourways
# Each is a yarn box: a ground, a dark/light "ink" that anchors every seam,
# a set of accents the tiles bloom toward, and (optionally) `motifs` -- the
# variant-INDEPENDENT colours the painted families give their motifs, which is
# what lets a scattered family keep its identity (green and yellow squares,
# white stars) while still drifting in colour along the band.

COLOURWAYS = {
    # Nordic sweater: undyed cream, indigo ink, dyed-wool accents.
    "fjord": dict(
        ground="#EFE8DA", ink="#22375B",
        accents=["#B14434", "#C98F2E", "#6F8C68", "#2F6F79", "#6E4A6B", "#A6572C"],
    ),
    # Anatolian flatweave: madder, saffron and indigo on undyed wool.
    "kilim": dict(
        ground="#E4DAC7", ink="#34302B",
        accents=["#A83A2C", "#D0912B", "#2B4470", "#6B7238", "#BC6136", "#8C5A6E"],
        motifs=["#A83A2C", "#D0912B", "#2B4470", "#6B7238", "#BC6136", "#8C5A6E"],
    ),
    # Batik / resist dye: cream motifs on a deep indigo ground.
    "indigo": dict(
        ground="#1C2E4A", ink="#E7E0CE",
        accents=["#9FBBD8", "#5C86AE", "#2E6F72", "#C9A96A", "#D9CDB4", "#7E6E9C"],
    ),
    # Heathered lambswool: oatmeal ground, charcoal ink, muted country shades.
    "heath": dict(
        ground="#DAD3C5", ink="#43433E",
        accents=["#77804E", "#A5643C", "#6E86A0", "#7A5A6E", "#9A8A4E", "#4F6B5C"],
    ),
    # Printed cotton shirting: soft ground, slate ink, sorbet accents.
    "sorbet": dict(
        ground="#F2ECE3", ink="#4C6B7A",
        accents=["#DE8C93", "#E8A45C", "#79B39B", "#A292BE", "#E0C267", "#C97F6A"],
    ),
    # Star quilt / indigo night: near-black navy, everything else is starlight.
    "midnight": dict(
        ground="#0E1729", ink="#DCE6F5",
        accents=["#9CC0E8", "#6E8FC4", "#C9A45C", "#8E7FB8", "#5FA3A8", "#D8C9A8"],
        motifs=["#F4F7FC", "#DEEAF8", "#BFD6F0", "#F2E0B4", "#CFC0E8", "#A9C6E0"],
    ),
    # Sprigged cotton: paper-white ground, garden greens and yellows.
    "orchard": dict(
        ground="#F8F6EF", ink="#5F6E4C",
        accents=["#6E9B4F", "#B8C24A", "#D8C24E", "#4E7F52", "#94B24C", "#E0CE63"],
        motifs=["#5C8B42", "#7EA84D", "#A9BE47", "#CAB73B", "#E3CD55", "#3E6B3C"],
    ),
    # Sashiko: indigo cotton, ecru cotton thread.
    "sashiko": dict(
        ground="#1A3350", ink="#F2EDDF",
        accents=["#BFD2E4", "#E8DFC6", "#9FBBD0", "#D7C9A8", "#AFC4D8", "#EFE6D2"],
        motifs=["#F2EDDF", "#E6DFCC", "#DCE6EE"],
    ),
    # Bogolanfini: fermented-mud brown, chalky white marks, ochre and rust.
    "mud": dict(
        ground="#33241C", ink="#EDE3CE",
        accents=["#C89B54", "#B4653A", "#8A8452", "#D9C39A", "#9C5B44", "#C2A96E"],
        motifs=["#EDE3CE", "#E2D3B6", "#D8C7A6"],
    ),
    # Picnic gingham: bleached cotton, one dyed yarn, three tones.
    "picnic": dict(
        ground="#F6F2E9", ink="#3E4C5A",
        accents=["#C0463F", "#3F6FA0", "#5C8248", "#B8823A", "#7A5480", "#3F8A86"],
        motifs=["#C0463F", "#3F6FA0", "#5C8248", "#B8823A", "#7A5480", "#3F8A86"],
    ),
    # Highland sett: black ground, bottle green, navy, one red overcheck.
    "highland": dict(
        ground="#1B1F1C", ink="#DED6C4",
        accents=["#2F5638", "#1F3352", "#8E2A24", "#B79A46", "#4E6E56", "#6B3A46"],
        # K (ground black), A (green), B (navy), C (red overcheck)
        motifs=["#171A18", "#2C5236", "#1E3150", "#9C2D26", "#B79A46", "#4E6E56"],
    ),
    # Bed ticking: unbleached linen with two indigo stripes.
    "ticking": dict(
        ground="#EDE6D6", ink="#2B3E5C",
        accents=["#39537A", "#7C8FA8", "#A8562F", "#5E6E52", "#8A7A5C", "#4E4A6B"],
        motifs=["#2E4468", "#8A2F27", "#4E5F45"],
    ),
    # Terrazzo: pale cement with chips of everything.
    "terrazzo": dict(
        ground="#EDE9E1", ink="#4A4740",
        accents=["#C1553F", "#3F7A8C", "#7E9A4E", "#D0A23C", "#7A5F8C", "#B0705A"],
        motifs=["#C25742", "#3E7B8E", "#7E9A4E", "#D3A63E", "#7C6090", "#3B3A36"],
    ),
    # Ajrakh block print: madder and indigo over a resist white.
    "ajrakh": dict(
        ground="#8C2F26", ink="#F2EADA",
        accents=["#1E3B63", "#E8DCC4", "#C4703A", "#2E5F55", "#6B2740", "#D8B45C"],
        motifs=["#F2EADA", "#1E3B63", "#D8B45C", "#2E5F55"],
    ),
    # Donegal tweed: peat-brown heather with neps of everything bright.
    "donegal": dict(
        ground="#6E6A5E", ink="#2E2C27",
        accents=["#A8412F", "#3F6E7A", "#8A9A48", "#D6A63C", "#6B4A78", "#C87A4A"],
        motifs=["#B4472F", "#3F6E7A", "#8DA24A", "#DCAA3C", "#6B4A78", "#EFE7D4"],
    ),
    # Waxed batik: turmeric and soga brown, cracked with dark indigo.
    "wax": dict(
        ground="#C79A3E", ink="#26201A",
        accents=["#8A5A2B", "#2E3E52", "#B4632F", "#6B7A3E", "#9C4630", "#D8BB72"],
        motifs=["#8B4F26", "#2E3E52", "#D8BB72"],
    ),
    # Big cat: sun-bleached tan, black rosettes, a warmer under-spot.
    "savannah": dict(
        ground="#D6B478", ink="#241A12",
        accents=["#8A5F2E", "#C08A3E", "#5E4326", "#A87A46", "#7A5C36", "#D8BC8A"],
        motifs=["#241A12", "#B0894C", "#6E4C28"],
    ),
    # Bandana: turkey red ground, cream and indigo boteh.
    "bandana": dict(
        ground="#A5352C", ink="#F0E7D4",
        accents=["#E8DCC2", "#1F3A5C", "#D8B45C", "#2E5F4A", "#C4643C", "#7A3050"],
        motifs=["#F2EAD8", "#1F3A5C", "#E0C36A", "#2E5F4A"],
    ),
    # Whitework: white on white, all of the interest in the tone.
    "whitework": dict(
        ground="#F4F1E8", ink="#8E938F",
        accents=["#DCDCD2", "#E4DED0", "#D2D8D6", "#E8E2D2", "#D8D4C6", "#E0E4DE"],
    ),
    # Kantha: unbleached cotton quilted with whatever thread was to hand.
    "kantha": dict(
        ground="#E9E0CC", ink="#463E34",
        accents=["#B03A2E", "#2E6E8E", "#D89A2A", "#4E7A3E", "#7A4A78", "#C4552E"],
        motifs=["#AE3A2E", "#2E6E8E", "#D2952A", "#4E7A3E", "#7A4A78", "#38506B"],
    ),
    # Turkey-red sampler on even-weave linen.
    "sampler": dict(
        ground="#EDE4CE", ink="#5A4636",
        accents=["#A83228", "#2E5A6E", "#6B7A3A", "#8C5A2E", "#6B3A52", "#3F6B5A"],
    ),
}


def resolve(cw):
    """Turn a colourway spec into RGB tuples."""
    return dict(
        ground=hexc(cw["ground"]),
        ink=hexc(cw["ink"]),
        accents=[hexc(a) for a in cw["accents"]],
        motifs=[hexc(m) for m in cw.get("motifs", cw["accents"])],
    )


def variant_roles(cw, k, offset):
    """Anchor / accent / amplitude for each chart symbol in variant k.

    The anchor is what the colour returns to at both tile edges, so it is the
    same for every variant. The accent is what the middle of the tile blooms
    to, and it walks the accent list -- that is the colourway shift.
    """
    acc = cw["accents"]
    n = len(acc)
    ground, ink = cw["ground"], cw["ink"]

    # The main accent can only cycle with the length of the yarn box, so the
    # variants past the first pass are told apart by their PAIRING instead:
    # lap 0 pairs each accent with the one two along, lap 1 with the one three
    # along. Twelve variants, twelve genuinely different colourways.
    lap = k // n
    main = acc[(k + offset) % n]
    pair = acc[(k + offset + 2 + lap) % n]

    # Every third variant drops the yarn box and pairs the accent with its
    # true complement, which gives the band an occasional sharp colourway
    # rather than a uniform drift around the wheel.
    if (k + offset + lap) % 3 == 2:
        pair = mix(complement(main, sat=0.75), ground, 0.15)

    # Not every stripe in a piece of cloth is dyed to full strength.
    amp = 0.86 + 0.14 * (((k * 5) % 7) / 6)

    return {
        # Main yarn: rules and motif outlines. Anchored on the ink, so every
        # seam in the whole frame is the same dark line.
        "a": (ink, main, 0.92 * amp),
        # Secondary: seed dots and the small motif that straddles the seam.
        # Its anchor must also be variant-independent, because half of that
        # motif is drawn by the tile on the other side of the joint.
        "b": (mix(ink, ground, 0.52), pair, 0.78 * amp),
        # Heart of the big motif. Only ever drawn mid-tile, so it can carry a
        # variant-specific colour: the complement of the blooming accent,
        # which is what makes each lozenge a two-colour pairing.
        "c": (pair, lighten(pair, 0.40), 0.55 * amp),
    }


def bloom(t):
    """Raised cosine: 0 at both tile edges, 1 in the middle. Seam-safe.

    One full wave spans one tile (two pattern repeats), not one repeat: a
    slower wave keeps several stitches of pure anchor colour on each side of
    every joint, which is what makes the seam disappear.

    Crucially the wave has period 1 in tile units while the geometry has
    period 1/2, so bloom(u/LONG) == bloom((u + LONG)/LONG): the same motif
    drawn near the right edge of one tile and near the left edge of the next
    gets exactly the same colour.
    """
    return 0.5 - 0.5 * math.cos(2 * math.pi * t)


def ground_at(cw, depth):
    """A whisper of shading across the band depth: darker at the outer edge.

    Depends only on depth, never on position along the band, so it cannot
    create a seam.
    """
    f = 0.972 + 0.048 * (clamp(depth, 0, BAND - 1) / (BAND - 1))
    return shade(cw["ground"], f)


# ---------------------------------------------------------------- drawing

def draw_cell(d, x, y, col, rng, marl):
    """One stitch: a barely-rounded block plus a couple of marled strokes."""
    s = CELL * SS
    r = int(s * 0.14)
    # 1px bleed so neighbouring stitches in a solid run join up cleanly.
    d.rounded_rectangle([x - 1, y - 1, x + s, y + s], radius=r, fill=rgba(col))

    # Marl: short diagonal flecks of a sibling shade. After the 4x downscale
    # these read as plied yarn rather than as marks.
    for _ in range(rng.choice((0, 0, 1, 1, 2))):
        fx = x + rng.uniform(0.12, 0.62) * s
        fy = y + rng.uniform(0.12, 0.72) * s
        ln = rng.uniform(0.25, 0.45) * s
        a = rng.uniform(-0.9, -0.5)
        d.line([fx, fy, fx + ln * math.cos(a), fy + ln * math.sin(a)],
               fill=rgba(marl, rng.randint(22, 46)),
               width=max(1, int(s * 0.17)))


def weave_grain(d, w, h):
    """Faint course/wale lines on the cell grid: the cloth's tooth."""
    s = CELL * SS
    # Lines are drawn on the leading edge of each cell only, never on the
    # trailing edge of the tile: a joint would otherwise get the line twice,
    # once from each tile, and show as a faint bright rung every repeat.
    for i in range(int(h / s)):                 # courses (across the band)
        y = i * s
        d.line([0, y, w, y], fill=(0, 0, 0, 16), width=max(1, int(s * 0.05)))
    for i in range(int(w / s)):                 # wales (along the band)
        x = i * s
        d.line([x, 0, x, h], fill=(255, 255, 255, 14), width=max(1, int(s * 0.05)))
        d.line([x + s * 0.5, 0, x + s * 0.5, h],
               fill=(0, 0, 0, 9), width=max(1, int(s * 0.05)))


def linen_grain(d, w, h, light=9, dark=11, pitch=20):
    """Fine warp/weft grain for the woven and printed families.

    `pitch` is in supersampled px and divides U (60) exactly, so the grain is
    in phase across every seam and every tile size.
    """
    for x in range(0, int(w), pitch):
        d.line([x, 0, x, h], fill=(255, 255, 255, light), width=1)
        d.line([x + pitch // 2, 0, x + pitch // 2, h], fill=(0, 0, 0, dark), width=1)
    for y in range(0, int(h), pitch):
        d.line([0, y, w, y], fill=(0, 0, 0, dark), width=1)
        d.line([0, y + pitch // 2, w, y + pitch // 2], fill=(255, 255, 255, light), width=1)


def heather(img, rng, strength=9):
    """Fine gaussian tooth over the whole tile, applied at final size."""
    noise = Image.effect_noise(img.size, strength).convert("RGB")
    return ImageChops.soft_light(img, noise)


def render_band(chart, cw, roles, long_cells, rng, phase=0):
    """Render a chart band tile: long_cells along the length, BAND deep.

    Returns an image with the band's OUTER edge along the top.
    """
    w, h = long_cells * CELL * SS, BAND * CELL * SS
    img = Image.new("RGBA", (w, h), rgba(cw["ground"]))
    d = ImageDraw.Draw(img, "RGBA")
    s = CELL * SS

    # Ground first, one row of stitches at a time so the depth shading and the
    # marl texture cover the whole cloth, not just the motifs.
    for r in range(BAND):
        g = ground_at(cw, r)
        marl_g = mix(g, cw["ink"], 0.16)
        for i in range(long_cells):
            draw_cell(d, i * s, r * s, g, rng, marl_g)

    for i in range(long_cells):
        t = (i + phase + 0.5) / long_cells
        b = bloom(t)
        col = {}
        for sym, (anchor, accent, amp) in roles.items():
            col[sym] = mix(anchor, accent, b * amp)
        for r in range(BAND):
            sym = chart[r][(i + phase) % PERIOD]
            if sym == ".":
                continue
            c = col[sym]
            draw_cell(d, i * s, r * s, c, rng, mix(c, cw["ground"], 0.35))

    weave_grain(d, w, h)
    return img


def render_corner(chart, cw, roles, rng):
    """Mitred corner: the band reflected about its 45 degree diagonal."""
    n = BAND
    w = n * CELL * SS
    img = Image.new("RGBA", (w, w), rgba(cw["ground"]))
    d = ImageDraw.Draw(img, "RGBA")
    s = CELL * SS

    for r in range(n):
        for c in range(n):
            depth, along = min(r, c), max(r, c)
            g = ground_at(cw, depth)
            draw_cell(d, c * s, r * s, g, rng, mix(g, cw["ink"], 0.16))

    for r in range(n):
        for c in range(n):
            depth, along = min(r, c), max(r, c)
            sym = chart[depth][along]
            if sym == ".":
                continue
            anchor, accent, amp = roles[sym]
            col = mix(anchor, accent, bloom((along + 0.5) / n) * amp)
            draw_cell(d, c * s, r * s, col, rng, mix(col, cw["ground"], 0.35))

    weave_grain(d, w, w)
    return img


# ---------------------------------------------------------------- painted families
#
# The grid families above snap every motif to a stitch. That is right for
# knitwear and wrong for a star field, so the families below draw into a
# continuous band instead. The seam contract is unchanged: the pattern is
# exactly periodic over PERIOD cells along the band, and everything
# variant-specific is faded in by bloom(u / bloom_period).


REPEAT = LONG     # painted families repeat over a whole tile, not half of one


def stamp_offsets(long_cells, u0, period=REPEAT):
    """Offsets covering [u0, u0+long_cells] plus one repeat of overhang each side.

    The overhanging copies are what make a motif that straddles a seam get
    drawn -- as its right half by the tile on the left, and as its left half by
    the tile on the right, from identical coordinates.
    """
    k0 = int(math.floor((u0 - period) / period))
    k1 = int(math.ceil((u0 + long_cells + period) / period))
    return [k * period for k in range(k0, k1 + 1)]


def motif_rng(*key):
    """Deterministic RNG keyed on pattern coordinates, never on the tile.

    Any jitter must come from here rather than from the per-tile rng, or the
    two halves of a seam-straddling motif would disagree.
    """
    return random.Random("|".join(str(k) for k in key))


_CACHE = {}


def cached(key, build):
    if key not in _CACHE:
        _CACHE[key] = build()
    return _CACHE[key]


def soft_field(long_cells, fn, res=8, band_cells=BAND, u0=0.0,
               resample=Image.BICUBIC):
    """A low-resolution RGBA field, bicubic-upscaled to supersampled size.

    `fn` is called with ABSOLUTE band coordinates (u0 .. u0+long_cells), so a
    field written as a function of u alone is automatically in phase in every
    tile and in the corner.

    This is how the dye effects (milky band, ikat feathering, indigo
    mottling) get their softness cheaply. The field is evaluated over one
    cell of padding on every side and cropped back, so the resampler's edge
    clamping never touches a pixel that has to match across a seam.
    """
    pad = 1
    w = (long_cells + 2 * pad) * res
    h = (band_cells + 2 * pad) * res
    px = []
    for j in range(h):
        v = (j + 0.5) / res - pad
        for i in range(w):
            u = (i + 0.5) / res - pad + u0
            px.append(fn(u, v))
    im = Image.new("RGBA", (w, h))
    im.putdata(px)
    big = im.resize(((long_cells + 2 * pad) * U, (band_cells + 2 * pad) * U),
                    resample)
    o = pad * U
    return big.crop((o, o, o + long_cells * U, o + band_cells * U)).convert("RGB")


def dot(d, u, v, r, col, alpha=255):
    d.ellipse([(u - r) * U, (v - r) * U, (u + r) * U, (v + r) * U], fill=rgba(col, alpha))


def glow(d, u, v, r, col, a0=13, steps=7):
    """Soft radial halo, built from nested discs of equal low alpha.

    A single translucent disc has a hard edge and reads as a ring or a button
    at this scale -- which is exactly how the first pass of the star field
    failed. Stacking discs of shrinking radius gives a falloff instead.
    """
    for i in range(steps):
        rr = r * (1.0 - i / steps)
        d.ellipse([(u - rr) * U, (v - rr) * U, (u + rr) * U, (v + rr) * U],
                  fill=rgba(col, a0))


def square(d, u, v, r, col, alpha=255, rot=0.0):
    """An axis-aligned or slightly-tilted square of half-width r cells."""
    pts = []
    for a in (0.25, 0.75, 1.25, 1.75):
        ang = math.pi * a + rot
        pts.append(((u + r * math.sqrt(2) * math.cos(ang)) * U,
                    (v + r * math.sqrt(2) * math.sin(ang)) * U))
    d.polygon(pts, fill=rgba(col, alpha))


def diamond(d, u, v, r, col, alpha=255):
    d.polygon([((u) * U, (v - r) * U), ((u + r) * U, v * U),
               (u * U, (v + r) * U), ((u - r) * U, v * U)], fill=rgba(col, alpha))


def spark(d, u, v, r, col, alpha=255, arms=4, thin=0.17, rot=0.0):
    pts = []
    for i in range(arms * 2):
        a = math.pi * i / arms + rot
        rad = r if i % 2 == 0 else r * thin
        pts.append(((u + rad * math.cos(a)) * U, (v + rad * math.sin(a)) * U))
    d.polygon(pts, fill=rgba(col, alpha))


def stroke(d, p0, p1, col, w, alpha=255, cap=True):
    d.line([p0[0] * U, p0[1] * U, p1[0] * U, p1[1] * U],
           fill=rgba(col, alpha), width=max(1, int(w * U)))
    if cap:
        r = w * 0.5
        for p in (p0, p1):
            d.ellipse([(p[0] - r) * U, (p[1] - r) * U, (p[0] + r) * U, (p[1] + r) * U],
                      fill=rgba(col, alpha))


# ---- night sky ------------------------------------------------------------

def _nightsky_field():
    """One repeat of stars, drawn once and stamped everywhere.

    Positions are continuous, not snapped to the stitch grid -- that is the
    whole point of the family -- but they live in [0, REPEAT) x [0, BAND) and
    every tile stamps the identical set, so a star at u = 0.2 is drawn by the
    tile on the left as its right-hand overhang and by the tile on the right
    as its own first star, from the same numbers.
    """
    rng = random.Random("nightsky-v12")
    stars = []

    # Stratified placement. Pure uniform sampling clumps and, worse, leaves
    # whole bands of the depth empty, so the few bright stars end up looking
    # like a marching row. An 8 x 4 jittered grid keeps the sky evenly
    # peppered while still looking unplanned.
    COLS, ROWS = 8, 4
    boxes = []
    for cx in range(COLS):
        for cy in range(ROWS):
            for _ in range(rng.choice((0, 1, 1, 1, 2))):
                boxes.append((
                    (cx + rng.uniform(0.06, 0.94)) * (REPEAT / COLS),
                    clamp((cy + rng.uniform(0.06, 0.94)) * (BAND / ROWS),
                          0.8, BAND - 0.8),
                ))
    rng.shuffle(boxes)
    for i, (u, v) in enumerate(boxes):
        if i < 4:                       # the named stars, one per quarter-ish
            r, br, kind = rng.uniform(0.40, 0.56), rng.uniform(0.90, 1.00), "spark"
        elif i < 12:
            r, br, kind = rng.uniform(0.24, 0.33), rng.uniform(0.52, 0.76), "dot"
        else:
            r, br, kind = rng.uniform(0.14, 0.22), rng.uniform(0.20, 0.46), "dot"
        stars.append(dict(u=u, v=v, r=r, br=br, kind=kind,
                          tint=rng.choice((0, 0, 0, 1, 1, 2, 3, 4)),
                          rot=rng.uniform(0, math.pi)))

    # Two open clusters: loose knots of pinpricks, the way the Pleiades read.
    for _ in range(2):
        cu, cv = rng.uniform(0, REPEAT), rng.uniform(3.0, BAND - 3.0)
        for _ in range(rng.randint(5, 7)):
            stars.append(dict(u=cu + rng.gauss(0, 1.05),
                              v=clamp(cv + rng.gauss(0, 0.80), 0.8, BAND - 0.8),
                              r=rng.uniform(0.12, 0.19), br=rng.uniform(0.24, 0.55),
                              kind="dot", tint=rng.choice((0, 1, 5)), rot=0.0))

    # Constellations. Chains are stored UNWRAPPED -- each hop is the shortest
    # way round the repeat -- so a chain that crosses the repeat boundary is
    # one straight run of segments, drawn correctly by the stamp on each side.
    bright = [i for i, s in enumerate(stars) if s["br"] >= 0.66]
    chains, used = [], set()
    for _ in range(3):
        pool = [i for i in bright if i not in used]
        if len(pool) < 3:
            break
        cur = rng.choice(pool)
        used.add(cur)
        chain = [cur]
        for _ in range(rng.randint(2, 4)):
            best, bd = None, 1e9
            for j in bright:
                if j in used:
                    continue
                du = wrap_delta(stars[j]["u"] - stars[cur]["u"], REPEAT)
                dv = stars[j]["v"] - stars[cur]["v"]
                dd = du * du + dv * dv
                if dd < bd:
                    bd, best = dd, j
            if best is None or bd > 40:
                break
            used.add(best)
            chain.append(best)
            cur = best
        if len(chain) >= 3:
            pts = [(stars[chain[0]]["u"], stars[chain[0]]["v"])]
            for a, b in zip(chain, chain[1:]):
                pts.append((pts[-1][0] + wrap_delta(stars[b]["u"] - stars[a]["u"], REPEAT),
                            stars[b]["v"]))
            chains.append(pts)
    return stars, chains


def paint_nightsky(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    haze = mix(cw["ground"], cw["ink"], 0.26)
    deep = darken(cw["ground"], 0.32)

    def field(u, v):
        # Depth gradient: deepest at the outer edge, so the band reads as sky
        # rather than as a flat rectangle. Depth only, so it cannot seam.
        base = mix(deep, cw["ground"], smoothstep(-1.5, BAND * 0.85, v))
        # Milky band: a soft lane whose centre drifts along the band. Every
        # term is a sine of 2*pi*u/REPEAT, so the lane is exactly periodic
        # over one tile -- and kept low-contrast, because a strong graphic
        # would advertise the repeat.
        w = 2 * math.pi * u / REPEAT
        m = 8.0 + 2.1 * math.sin(w + 0.6) + 0.7 * math.sin(2 * w + 2.1)
        wd = 5.2 + 1.2 * math.sin(w + 1.9)
        a = math.exp(-((v - m) / wd) ** 2)
        return mix(base, haze, min(0.6, a * 0.30)) + (255,)

    img.paste(soft_field(long_c, field, res=8, u0=u0), (0, 0))

    stars, chains = cached("nightsky", _nightsky_field)
    anchor, accent, amp = roles["a"]
    motifs = cw["motifs"]

    for off in stamp_offsets(long_c, u0):
        # Constellation lines first, so the stars sit on top of them.
        for pts in chains:
            for p0, p1 in zip(pts, pts[1:]):
                mu = (p0[0] + p1[0]) * 0.5 + off
                if mu < u0 - REPEAT or mu > u0 + long_c + REPEAT:
                    continue
                b = bloom(mu / bp)
                col = mix(mix(cw["ground"], cw["ink"], 0.44), accent, b * amp * 0.35)
                stroke(d, (p0[0] + off - u0, p0[1]), (p1[0] + off - u0, p1[1]),
                       col, 0.05, alpha=150, cap=False)

        for s in stars:
            u = s["u"] + off
            if u < u0 - 1.6 or u > u0 + long_c + 1.6:
                continue
            b = bloom(u / bp)
            base = motifs[s["tint"] % len(motifs)]
            lit = mix(base, accent, b * amp * 0.42)
            core = mix(cw["ground"], lit, s["br"])
            halo = mix(cw["ground"], lit, s["br"] * 0.55)
            x = u - u0
            if s["kind"] == "spark":
                glow(d, x, s["v"], s["r"] * 3.0, halo, a0=11)
                spark(d, x, s["v"], s["r"] * 3.4, core, alpha=150,
                      thin=0.085, rot=s["rot"])
                spark(d, x, s["v"], s["r"] * 1.7, core, alpha=190,
                      thin=0.30, rot=s["rot"])
                dot(d, x, s["v"], s["r"] * 0.42, lighten(core, 0.45))
            else:
                glow(d, x, s["v"], s["r"] * 2.1, halo, a0=7)
                dot(d, x, s["v"], s["r"], core)


# ---- scattered squares ----------------------------------------------------

def _squares_field():
    """Clusters of small squares and diamonds, plus a scatter of strays.

    Everything is a square, a tilted square or a diamond -- no dots -- and the
    ground is left mostly empty: about nine tenths of the cloth is bare.
    """
    rng = random.Random("squares-v9")
    marks = []
    # Tight clusters: three to six squares around a common centre. Cluster
    # centres are stratified one per 1/7 of the repeat and their depths are a
    # shuffled ladder, because uniform sampling left half the repeat bare --
    # very obvious once the same tile is laid fifteen times in a row.
    # Depths walk the ladder with a stride of 3 in 7 (0,3,6,2,5,1,4) rather
    # than being shuffled: a shuffle can come out near-monotonic, which turns
    # fifteen tiles in a row into a visible sawtooth.
    NC = 7
    depths = [1.9 + i * (BAND - 3.8) / (NC - 1) for i in range(NC)]
    for ci in range(NC):
        cu = (ci + rng.uniform(0.15, 0.85)) * (REPEAT / NC)
        cv = clamp(depths[(ci * 3) % NC] + rng.uniform(-0.8, 0.8), 1.6, BAND - 1.6)
        n = rng.randint(3, 6)
        a0 = rng.uniform(0, math.tau)
        for i in range(n):
            a = a0 + math.tau * i / n + rng.uniform(-0.35, 0.35)
            rad = rng.uniform(0.62, 1.15)
            shape = "diamond" if rng.random() < 0.28 else "square"
            marks.append(dict(u=cu + rad * math.cos(a), v=cv + rad * math.sin(a) * 0.85,
                              r=rng.uniform(0.22, 0.34), shape=shape,
                              tint=rng.randrange(6), rot=rng.uniform(-0.30, 0.30),
                              solid=rng.random() < 0.78))
        # A slightly larger heart square in the middle of most clusters.
        if rng.random() < 0.7:
            marks.append(dict(u=cu, v=cv, r=rng.uniform(0.30, 0.42),
                              shape="diamond" if rng.random() < 0.4 else "square",
                              tint=rng.randrange(6), rot=rng.uniform(-0.25, 0.25),
                              solid=True))
    # Strays: single small squares in the empty ground, so the eye reads a
    # print rather than a row of isolated blobs.
    NS = 16
    for si in range(NS):
        marks.append(dict(u=(si + rng.uniform(0.1, 0.9)) * (REPEAT / NS),
                          v=rng.uniform(1.1, BAND - 1.1),
                          r=rng.uniform(0.17, 0.27),
                          shape="diamond" if rng.random() < 0.35 else "square",
                          tint=rng.randrange(6), rot=rng.uniform(-0.35, 0.35),
                          solid=rng.random() < 0.55))
    return marks


def paint_squares(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]

    def field(u, v):
        base = ground_at(cw, v)
        # A barely-there wash so the white is cloth, not paper.
        w = 2 * math.pi * u / REPEAT
        n = (0.55 * math.sin(w + 0.4) + 0.30 * math.sin(2 * w + 2.3)
             + 0.45 * math.sin(v * 0.83 + 1.1))
        return mix(base, mix(base, cw["ink"], 0.055), clamp(abs(n) * 0.5, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    marks = cached("squares", _squares_field)
    anchor, accent, amp = roles["a"]
    motifs = cw["motifs"]

    for off in stamp_offsets(long_c, u0):
        for m in marks:
            u = m["u"] + off
            if u < u0 - 1.2 or u > u0 + long_c + 1.2:
                continue
            b = bloom(u / bp)
            base = motifs[m["tint"] % len(motifs)]
            col = mix(base, accent, b * amp * 0.40)
            x = u - u0
            if m["shape"] == "diamond":
                diamond(d, x, m["v"], m["r"] * 1.34, col, alpha=238 if m["solid"] else 150)
                if not m["solid"]:
                    diamond(d, x, m["v"], m["r"] * 0.62, cw["ground"], alpha=210)
            else:
                square(d, x, m["v"], m["r"], col, alpha=240 if m["solid"] else 150,
                       rot=m["rot"])
                if not m["solid"]:
                    square(d, x, m["v"], m["r"] * 0.46, cw["ground"], alpha=215,
                           rot=m["rot"])


# ---- sashiko --------------------------------------------------------------

def paint_sashiko(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]

    def field(u, v):
        base = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = (0.50 * math.sin(w + 0.9) + 0.28 * math.sin(3 * w + 2.4)
             + 0.44 * math.sin(v * 0.77 + 0.3) + 0.22 * math.sin(v * 2.31 + 1.8))
        tone = lighten(base, 0.10) if n > 0 else darken(base, 0.12)
        return mix(base, tone, clamp(abs(n) * 0.55, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    def thread(u):
        return mix(cw["ink"], accent, bloom(u / bp) * amp * 0.40)

    W = 0.085          # stitch width in cells
    PITCH, DASH = 1.0, 0.58
    GRID = 8.0         # cells between parallel stitch lines; divides REPEAT

    # Diagonal running stitch, both handednesses. Jitter is keyed on
    # (handedness, line position mod REPEAT, stitch index): periodic, so the
    # two halves of a stitch crossing a seam wobble identically.
    for sgn in (1, -1):
        k0 = int(math.floor((u0 - BAND - 1) / GRID))
        k1 = int(math.ceil((u0 + long_c + BAND + 1) / GRID))
        for k in range(k0, k1 + 1):
            ub = k * GRID
            key = int(round(ub)) % REPEAT
            i = 0
            while i * PITCH < BAND:
                t0 = i * PITCH + 0.21
                t1 = min(t0 + DASH, BAND - 0.02)
                i += 1
                if t0 >= BAND - 0.05:
                    break
                jr = motif_rng("sashiko", sgn, key, i)
                ju, jv = jr.uniform(-0.07, 0.07), jr.uniform(-0.06, 0.06)
                if sgn > 0:
                    p0 = (ub + t0 + ju, t0 + jv)
                    p1 = (ub + t1 + ju, t1 + jv)
                else:
                    p0 = (ub + t0 + ju, BAND - t0 + jv)
                    p1 = (ub + t1 + ju, BAND - t1 + jv)
                mu = (p0[0] + p1[0]) * 0.5
                if mu < u0 - 1.5 or mu > u0 + long_c + 1.5:
                    continue
                stroke(d, (p0[0] - u0, p0[1]), (p1[0] - u0, p1[1]),
                       thread(mu), W, alpha=236)

    # Guard rules: plain running stitch along both selvedges.
    for v0 in (0.85, BAND - 0.85):
        i = int(math.floor((u0 - 2) / PITCH))
        while i * PITCH < u0 + long_c + 2:
            t0 = i * PITCH + 0.20
            t1 = t0 + DASH
            i += 1
            jr = motif_rng("sashiko-rule", round(v0, 2), int(math.floor(t0)) % REPEAT)
            jv = jr.uniform(-0.05, 0.05)
            mu = (t0 + t1) * 0.5
            if mu < u0 - 1.5 or mu > u0 + long_c + 1.5:
                continue
            stroke(d, (t0 - u0, v0 + jv), (t1 - u0, v0 + jv), thread(mu), W, alpha=236)


# ---- mudcloth -------------------------------------------------------------

# (depth, mark, marks per REPEAT). The counts are deliberately different from
# row to row so the marks never line up into columns -- that, plus the
# per-mark jitter, is what makes the rhythm read as painted by hand rather
# than printed. Five rows, not eight: bogolan marks are big and confident,
# and a 60pt band can only carry a few of them.
MUD_ROWS = (
    (2.55, "chev", 8),
    (5.40, "dash", 6),
    (8.10, "cross", 8),
    (10.80, "ladder", 5),
    (13.60, "arc", 7),
)
MUD_RULES = (0.85, 15.15)         # the bold rules that bound the mark bands


def paint_mudcloth(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    motifs = cw["motifs"]

    def field(u, v):
        base = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = (0.60 * math.sin(w + 1.4) + 0.34 * math.sin(3 * w + 0.2)
             + 0.50 * math.sin(v * 0.61 + 2.2) + 0.26 * math.sin(v * 1.93 + 0.7))
        tone = lighten(base, 0.13) if n > 0 else darken(base, 0.16)
        c = mix(base, tone, clamp(abs(n) * 0.6, 0, 1))
        # Strip-cloth seams: bogolan is sewn from narrow woven strips.
        for sv in (4.4, 10.9):
            c = mix(c, darken(base, 0.30), 0.55 * band_of(v, sv - 0.07, sv + 0.07, 0.10))
        return c + (255,)

    img.paste(soft_field(long_c, field, res=8, u0=u0), (0, 0))

    def ink(u, j=0):
        return mix(motifs[j % len(motifs)], accent, bloom(u / bp) * amp * 0.34)

    W = 0.20                                  # brush width in cells

    # The bold rules that bound the mark bands. Drawn as long overlapping
    # dashes with a periodic wobble, so the line is hand-drawn, not ruled.
    for ru, v0 in enumerate(MUD_RULES):
        i = int(math.floor((u0 - 2) / 1.6))
        while i * 1.6 < u0 + long_c + 2:
            jr = motif_rng("mud-rule", ru, i % 20)
            a, b2 = i * 1.6, i * 1.6 + 1.75
            i += 1
            if b2 < u0 - 1 or a > u0 + long_c + 1:
                continue
            dv = jr.uniform(-0.07, 0.07)
            stroke(d, (a - u0, v0 + dv), (b2 - u0, v0 + dv + jr.uniform(-0.05, 0.05)),
                   ink((a + b2) * 0.5), W * 1.15, alpha=245)

    for ri, (v0, kind, div) in enumerate(MUD_ROWS):
        pitch = REPEAT / div
        i0 = int(math.floor((u0 - REPEAT) / pitch)) - 1
        i1 = int(math.ceil((u0 + long_c + REPEAT) / pitch)) + 1
        for i in range(i0, i1 + 1):
            ub = i * pitch
            jr = motif_rng("mud", ri, i % div)
            ua = ub + jr.uniform(-0.32, 0.32)
            v = v0 + jr.uniform(-0.14, 0.14)
            if ua < u0 - 2.4 or ua > u0 + long_c + 2.4:
                continue
            u = ua - u0
            col = ink(ua, ri + (1 if jr.random() < 0.25 else 0))
            s = jr.uniform(0.84, 1.16)
            tw = jr.uniform(-0.10, 0.10)      # a little rotation in the mark
            if kind == "dash":
                stroke(d, (u - 0.85 * s, v - tw), (u + 0.85 * s, v + tw),
                       col, W, alpha=245)
            elif kind == "chev":
                stroke(d, (u - 0.72 * s, v + 0.62), (u, v - 0.62), col, W, alpha=245)
                stroke(d, (u, v - 0.62), (u + 0.72 * s, v + 0.62), col, W, alpha=245)
            elif kind == "ladder":
                for t in (-0.52, 0.52):
                    stroke(d, (u + t, v - 0.80 * s), (u + t, v + 0.80 * s),
                           col, W, alpha=245)
                for t in (-0.42, 0.0, 0.42):
                    stroke(d, (u - 0.52, v + t * s), (u + 0.52, v + t * s),
                           col, W * 0.75, alpha=225)
            elif kind == "cross":
                stroke(d, (u - 0.66 * s, v - 0.66 * s), (u + 0.66 * s, v + 0.66 * s),
                       col, W, alpha=245)
                stroke(d, (u - 0.66 * s, v + 0.66 * s), (u + 0.66 * s, v - 0.66 * s),
                       col, W, alpha=245)
            elif kind == "arc":
                r = 0.78 * s
                box = [(u - r) * U, (v - r * 0.85) * U, (u + r) * U, (v + r * 1.15) * U]
                d.arc(box, 195, 345, fill=rgba(col, 245), width=max(1, int(W * U)))
                square(d, u, v + 0.34, 0.15, col, alpha=240)


# ---- ikat -----------------------------------------------------------------

IKAT_BARS = (      # centre along the band, half width, motif index, strength
    (3.4, 1.55, 1, 0.92),
    (9.0, 0.75, 2, 0.84),
    (14.6, 0.34, 4, 0.62),
    (19.2, 1.10, 3, 0.88),
    (24.0, 0.62, 2, 0.70),
    (28.6, 1.35, 1, 0.90),
)


def paint_ikat(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        # Lengthwise bands: functions of depth only, so trivially seam-safe.
        c = mix(c, m[0 % len(m)], 0.86 * band_of(v, 6.1, 9.9, 0.55))
        c = mix(c, m[3 % len(m)], 0.70 * (band_of(v, 2.5, 3.5, 0.40)
                                          + band_of(v, BAND - 3.5, BAND - 2.5, 0.40)))
        # Crosswise bars with the feathered ends that make an ikat an ikat.
        # The edge wanders with depth: three sines of v, so the feathering is
        # irregular down the band but identical in every repeat along it.
        e = (0.36 * math.sin(v * 2.05 + 0.5) + 0.24 * math.sin(v * 4.93 + 2.2)
             + 0.14 * math.sin(v * 9.7 + 1.0))
        for cu, hw, mi, k in IKAT_BARS:
            du = abs(wrap_delta(u - cu, REPEAT))
            a = 1.0 - smoothstep(hw - 0.62 + e, hw + 0.62 + e, du)
            c = mix(c, m[mi % len(m)], k * a)
        # Warp streaks: depth-only, the unevenness of a hand-wound warp.
        st = 0.5 + 0.5 * math.sin(v * 7.3 + 0.9)
        c = mix(c, lighten(c, 0.09), st * 0.5)
        return mix(c, accent, bloom(u / bp) * amp * 0.18) + (255,)

    img.paste(soft_field(long_c, field, res=10, u0=u0), (0, 0))


# ---- gingham --------------------------------------------------------------

def paint_gingham(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    base = cw["motifs"][0]
    W_CHECK = 4.0                     # cells per check; divides REPEAT and BAND

    h = BAND * U
    step = 0.25                       # cells per colour slice
    n = int(round(long_c / step))
    for i in range(n):
        ua = u0 + i * step
        col = mix(base, accent, bloom((ua + step * 0.5) / bp) * amp * 0.16)
        x0, x1 = i * step * U, (i + 1) * step * U + 1
        if int(math.floor(ua / W_CHECK)) % 2 == 0:   # dyed warp: full-depth stripe
            d.rectangle([x0, 0, x1, h], fill=rgba(col, 132))
        for r in range(BAND // int(W_CHECK)):        # dyed weft: crossing stripes
            if r % 2 == 0:
                d.rectangle([x0, r * W_CHECK * U, x1, (r + 1) * W_CHECK * U],
                            fill=rgba(col, 132))

    # The weave itself: gingham is a plain weave and the check reads as
    # threads, not as flat ink. Pitch divides U exactly, so it is seam-safe.
    linen_grain(d, long_c * U, h, light=16, dark=18, pitch=12)


# ---- tartan ---------------------------------------------------------------
# A sett is the repeating sequence of stripe widths. Real setts are
# palindromic and are woven identically in warp and weft; both of these sum
# to their axis length, so the check is exactly periodic in both directions.
TARTAN_WARP = (("A", 5), ("K", 2), ("B", 4), ("K", 2), ("C", 1),
               ("K", 2), ("B", 4), ("K", 2), ("A", 5), ("K", 5))     # = 32
TARTAN_WEFT = (("A", 3), ("K", 1), ("B", 2), ("K", 1), ("C", 1),
               ("K", 1), ("B", 2), ("K", 1), ("A", 3), ("K", 1))     # = 16


def _sett_lookup(sett, total):
    out, i = [], 0
    for name, w in sett:
        for _ in range(w):
            out.append(name)
            i += 1
    assert i == total, (i, total)
    return out


def paint_tartan(img, ctx):
    cw, roles, long_c, bp = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]
    named = {"K": m[0], "A": m[1], "B": m[2], "C": m[3]}
    warp = _sett_lookup(TARTAN_WARP, REPEAT)
    weft = _sett_lookup(TARTAN_WEFT, BAND)

    def field(u, v):
        cu = named[warp[int(math.floor(u)) % REPEAT]]
        cv = named[weft[int(math.floor(v)) % BAND]]
        # 2/2 twill: which thread lies on top alternates in a diagonal rhythm,
        # which is what gives tartan its fine grain rather than flat blocks.
        top = (int(math.floor(u * 4)) + int(math.floor(v * 4))) % 4 < 2
        c = mix(cu, cv, 0.28) if top else mix(cv, cu, 0.28)
        return mix(c, accent, bloom(u / bp) * amp * 0.13) + (255,)

    img.paste(soft_field(long_c, field, res=4, u0=u0, resample=Image.NEAREST), (0, 0))


# ---- ticking --------------------------------------------------------------
# Stripes that run ALONG the band are functions of depth alone, so this family
# has no rhythm along the band at all -- the calmest cloth in the set, and the
# one to reach for when the frame should recede completely.
TICKING = ((2.0, 0.55, 0), (3.2, 0.28, 0), (7.6, 0.55, 1), (8.8, 0.28, 1),
           (12.4, 0.55, 0), (13.6, 0.28, 0))


def paint_ticking(img, ctx):
    cw, roles, long_c, bp = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        # Slub: the thick-and-thin of a hand-spun linen weft, as a sum of
        # sines of u so it is periodic and cannot seam.
        w = 2 * math.pi * u / REPEAT
        slub = (0.16 * math.sin(w * 1 + 0.5) + 0.10 * math.sin(w * 3 + 2.0)
                + 0.06 * math.sin(w * 7 + 1.2))
        c = mix(c, darken(c, 0.10) if slub > 0 else lighten(c, 0.07),
                clamp(abs(slub) * 3.0, 0, 1))
        for cv, hw, mi in TICKING:
            a = band_of(v, cv - hw + slub * 0.20, cv + hw + slub * 0.20, 0.16)
            c = mix(c, m[mi % len(m)], 0.90 * a)
        return mix(c, accent, bloom(u / bp) * amp * 0.16) + (255,)

    img.paste(soft_field(long_c, field, res=8, u0=u0), (0, 0))


# ---- polka dot ------------------------------------------------------------

def paint_polkadot(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    base = cw["motifs"][0]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = 0.5 * math.sin(w + 1.1) + 0.3 * math.sin(v * 1.7 + 0.4)
        return mix(c, darken(c, 0.08), clamp(abs(n) * 0.4, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    # A half-drop grid: 4-cell pitch both ways, alternate rows offset by two.
    # 4 divides REPEAT and BAND, so the grid is in phase in every tile.
    PITCH = 4.0
    for ri in range(BAND // int(PITCH)):
        v = (ri + 0.5) * PITCH
        off = 0.0 if ri % 2 == 0 else PITCH * 0.5
        i0 = int(math.floor((u0 - PITCH) / PITCH))
        i1 = int(math.ceil((u0 + long_c + PITCH) / PITCH))
        for i in range(i0, i1 + 1):
            ua = i * PITCH + off
            if ua < u0 - 1.5 or ua > u0 + long_c + 1.5:
                continue
            col = mix(base, accent, bloom(ua / bp) * amp * 0.34)
            dot(d, ua - u0, v, 0.78, col, alpha=246)


# ---- terrazzo -------------------------------------------------------------

def _terrazzo_field():
    """Irregular chips of stone, stratified so the ground stays even."""
    rng = random.Random("terrazzo-v3")
    chips = []
    COLS, ROWS = 11, 4
    for cx in range(COLS):
        for cy in range(ROWS):
            for _ in range(rng.choice((0, 1, 1, 2))):
                u = (cx + rng.uniform(0.1, 0.9)) * (REPEAT / COLS)
                v = clamp((cy + rng.uniform(0.1, 0.9)) * (BAND / ROWS), 1.0, BAND - 1.0)
                n = rng.randint(5, 7)
                r = rng.uniform(0.30, 0.72)
                a0 = rng.uniform(0, math.tau)
                pts = [(math.cos(a0 + math.tau * k / n + rng.uniform(-0.25, 0.25))
                        * r * rng.uniform(0.62, 1.25),
                        math.sin(a0 + math.tau * k / n + rng.uniform(-0.25, 0.25))
                        * r * rng.uniform(0.62, 1.25)) for k in range(n)]
                chips.append(dict(u=u, v=v, pts=pts, tint=rng.randrange(6),
                                  big=r > 0.55))
    for cx in range(28):       # grit
        chips.append(dict(u=(cx + rng.uniform(0.1, 0.9)) * (REPEAT / 28),
                          v=rng.uniform(0.7, BAND - 0.7),
                          pts=[(math.cos(math.tau * k / 4) * 0.12,
                                math.sin(math.tau * k / 4) * 0.12) for k in range(4)],
                          tint=rng.randrange(6), big=False))
    return chips


def paint_terrazzo(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = 0.5 * math.sin(w + 0.3) + 0.35 * math.sin(2 * w + 1.9) + 0.4 * math.sin(v * 0.9)
        return mix(c, darken(c, 0.06), clamp(abs(n) * 0.45, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    for off in stamp_offsets(long_c, u0):
        for ch in cached("terrazzo", _terrazzo_field):
            ua = ch["u"] + off
            if ua < u0 - 1.4 or ua > u0 + long_c + 1.4:
                continue
            col = mix(m[ch["tint"] % len(m)], accent, bloom(ua / bp) * amp * 0.30)
            x = ua - u0
            d.polygon([((x + px) * U, (ch["v"] + py) * U) for px, py in ch["pts"]],
                      fill=rgba(col, 236))


# ---- shibori --------------------------------------------------------------

def paint_shibori(img, ctx):
    """Itajime clamp resist: soft blooming rings where the cloth was folded."""
    cw, roles, long_c, bp = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    pale = cw["ink"]
    # (centre along, centre deep, radius, exponent). Overlapping clamps of
    # different size are what stop this reading as a row of stamps.
    CLAMPS = ((2.0, 4.8, 3.6, 5.0), (7.5, 11.0, 4.2, 2.4), (12.5, 3.6, 3.0, 3.4),
              (17.0, 10.8, 3.9, 6.0), (22.0, 4.4, 4.0, 2.6), (27.5, 11.4, 3.3, 4.0),
              (15.0, 7.8, 2.2, 2.0), (30.5, 6.4, 2.6, 3.0))

    def field(u, v):
        c = ground_at(cw, v)
        for cu, cv, rad, ex in CLAMPS:
            du, dv = wrap_delta(u - cu, REPEAT), v - cv
            # A superellipse distance, wobbled around the angle, gives the
            # soft-cornered bloom an itajime clamp leaves. The falloff runs
            # from 0.15 to 1.15 of the radius: nearly the whole shape is
            # gradient, which is what keeps it a dye bloom and not a stamp.
            # The edge is perturbed by functions of POSITION, not of angle.
            # An angular wobble pinches every shape into the same lobed
            # rosette -- sin(2*theta) in particular turns them all into bow
            # ties -- whereas this just makes each edge wander.
            wob = (0.34 * math.sin(du * 2.1 + cv) + 0.24 * math.sin(dv * 2.7 + cu)
                   + 0.16 * math.sin((du + dv) * 3.4))
            dist = (abs(du) ** ex + abs(dv) ** ex) ** (1.0 / ex) + wob
            c = mix(c, pale, 0.78 * (1.0 - smoothstep(rad * 0.15, rad * 1.15, dist)))
        # Arashi: the fine diagonal wrinkle a pole-wrapped cloth keeps, over
        # the top of the clamp blooms. Diagonal in (u, v) with a slope of 2,
        # and 2 * REPEAT is a whole number of wrinkles, so it stays periodic.
        wr = math.sin(2 * math.pi * (u * 2.0 + v * 3.0) / REPEAT * 3.0)
        c = mix(c, lighten(c, 0.16), clamp(wr, 0, 1) * 0.30)
        # Overall dye unevenness.
        w = 2 * math.pi * u / REPEAT
        n = 0.5 * math.sin(w + 2.2) + 0.3 * math.sin(3 * w) + 0.4 * math.sin(v * 0.7 + 1.0)
        c = mix(c, lighten(c, 0.12) if n > 0 else darken(c, 0.12),
                clamp(abs(n) * 0.4, 0, 1))
        return mix(c, accent, bloom(u / bp) * amp * 0.20) + (255,)

    img.paste(soft_field(long_c, field, res=8, u0=u0), (0, 0))


# ---- batik crackle --------------------------------------------------------

def _crackle_field():
    """A wandering net of wax cracks, stored as unwrapped polylines."""
    rng = random.Random("crackle-v4")
    nodes = []
    COLS, ROWS = 20, 7
    for cx in range(COLS):
        for cy in range(ROWS):
            nodes.append(((cx + rng.uniform(0.2, 0.8)) * (REPEAT / COLS),
                          (cy + rng.uniform(0.2, 0.8)) * (BAND / ROWS)))
    segs = []
    for i, (au, av) in enumerate(nodes):
        # Join each node to its two nearest neighbours, wrapping the shortest
        # way round; the result is a connected craze rather than stray sticks.
        order = sorted(range(len(nodes)), key=lambda j: (
            wrap_delta(nodes[j][0] - au, REPEAT) ** 2 + (nodes[j][1] - av) ** 2))
        for j in order[1:3]:
            if j < i:
                continue
            du = wrap_delta(nodes[j][0] - au, REPEAT)
            bu, bv = au + du, nodes[j][1]
            # Break the straight line into three kinked pieces.
            pts = [(au, av)]
            for t in (0.34, 0.67):
                pts.append((au + du * t + rng.uniform(-0.30, 0.30),
                            av + (bv - av) * t + rng.uniform(-0.30, 0.30)))
            pts.append((bu, bv))
            # In cells. `stroke` rounds to whole supersampled pixels and the
            # tile is then downscaled 4x, so anything under about 0.07 cells
            # lands on less than a final pixel and vanishes: the first pass
            # drew the whole craze at a quarter of a pixel wide.
            segs.append((pts, rng.uniform(0.075, 0.125)))
    return segs


def paint_crackle(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        # Blocks of the second dye, with the crisp-ish edge a wax resist
        # leaves rather than a gradient.
        c = mix(c, m[0 % len(m)], 0.90 * band_of(v, 4.2, 11.8, 0.12))
        c = mix(c, m[2 % len(m)], 0.70 * (band_of(v, 1.1, 2.3, 0.10)
                                          + band_of(v, BAND - 2.3, BAND - 1.1, 0.10)))
        c = mix(c, m[1 % len(m)], 0.55 * band_of(v, 7.2, 8.8, 0.10))
        # Dye unevenness, kept small and fairly high-frequency: a slow one
        # reads as a metallic bevel rather than as cloth.
        n = (0.4 * math.sin(3 * w + 1.7) + 0.3 * math.sin(7 * w + 0.4)
             + 0.35 * math.sin(v * 3.1))
        c = mix(c, darken(c, 0.09) if n > 0 else lighten(c, 0.07),
                clamp(abs(n) * 0.35, 0, 1))
        return mix(c, accent, bloom(u / bp) * amp * 0.20) + (255,)

    img.paste(soft_field(long_c, field, res=8, u0=u0), (0, 0))

    vein = cw["ink"]
    for off in stamp_offsets(long_c, u0):
        for pts, w in cached("crackle", _crackle_field):
            mu = (pts[0][0] + pts[-1][0]) * 0.5 + off
            if mu < u0 - REPEAT or mu > u0 + long_c + REPEAT:
                continue
            col = mix(vein, accent, bloom(mu / bp) * amp * 0.22)
            for p0, p1 in zip(pts, pts[1:]):
                stroke(d, (p0[0] + off - u0, p0[1]), (p1[0] + off - u0, p1[1]),
                       col, w, alpha=240, cap=False)


# ---- seigaiha -------------------------------------------------------------

def paint_seigaiha(img, ctx):
    """Blue-sea-wave scallops: concentric arcs in a fish-scale layout."""
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = 0.45 * math.sin(w + 0.8) + 0.3 * math.sin(v * 1.3 + 2.0)
        return mix(c, lighten(c, 0.10) if n > 0 else darken(c, 0.10),
                   clamp(abs(n) * 0.4, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    PITCH = 4.0                 # divides REPEAT and BAND
    R = PITCH * 0.78
    rings = (1.00, 0.68, 0.36)
    # Scallop rows are half a pitch apart, so the band needs twice as many
    # rows as it has pitches -- plus one off each end, or the deep half of
    # the band comes out bare.
    for ri in range(-1, BAND * 2 // int(PITCH) + 2):
        v = ri * (PITCH * 0.5)
        off = 0.0 if ri % 2 == 0 else PITCH * 0.5
        i0 = int(math.floor((u0 - PITCH * 2) / PITCH))
        i1 = int(math.ceil((u0 + long_c + PITCH * 2) / PITCH))
        for i in range(i0, i1 + 1):
            ua = i * PITCH + off
            if ua < u0 - PITCH * 1.6 or ua > u0 + long_c + PITCH * 1.6:
                continue
            b = bloom(ua / bp)
            col = mix(cw["ink"], accent, b * amp * 0.30)
            for f in rings:
                r = R * f
                d.arc([(ua - r - u0) * U, (v - r) * U, (ua + r - u0) * U, (v + r) * U],
                      180, 360, fill=rgba(col, 238), width=max(1, int(0.13 * U)))


# ---- hand block print -----------------------------------------------------

def paint_blockprint(img, ctx):
    """Ajrakh-style stamped rosettes, with the misregistration of hand blocks."""
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = 0.5 * math.sin(w + 1.3) + 0.3 * math.sin(3 * w) + 0.4 * math.sin(v * 0.95 + 0.6)
        return mix(c, darken(c, 0.10) if n > 0 else lighten(c, 0.07),
                   clamp(abs(n) * 0.45, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    PU, PV = REPEAT / 8.0, BAND / 4.0     # 4 x 4 cell stamp grid
    for ri in range(4):
        v0 = (ri + 0.5) * PV
        i0 = int(math.floor((u0 - PU) / PU))
        i1 = int(math.ceil((u0 + long_c + PU) / PU))
        for i in range(i0, i1 + 1):
            jr = motif_rng("block", ri, i % 8)
            ua = (i + 0.5) * PU + jr.uniform(-0.13, 0.13)
            v = v0 + jr.uniform(-0.11, 0.11)
            if ua < u0 - 2.2 or ua > u0 + long_c + 2.2:
                continue
            b = bloom(ua / bp)
            x = ua - u0
            rot = jr.uniform(-0.10, 0.10)
            outer = mix(m[0 % len(m)], accent, b * amp * 0.30)
            inner = mix(m[1 % len(m)], accent, b * amp * 0.22)
            heart = mix(m[2 % len(m)], accent, b * amp * 0.16)
            # An eight-petal rosette: the workhorse motif of a printed border.
            for k in range(8):
                a = math.tau * k / 8 + rot
                dot(d, x + 0.88 * math.cos(a), v + 0.88 * math.sin(a), 0.30,
                    outer, alpha=240)
            diamond(d, x, v, 0.74, inner, alpha=238)
            dot(d, x, v, 0.26, heart, alpha=245)


# ---- tweed ----------------------------------------------------------------

def _tweed_field():
    """Donegal neps: tiny slubs of contrasting colour, evenly peppered."""
    rng = random.Random("tweed-v3")
    neps = []
    COLS, ROWS = 26, 7
    for cx in range(COLS):
        for cy in range(ROWS):
            for _ in range(rng.choice((0, 1, 1, 2))):
                neps.append(dict(
                    u=(cx + rng.uniform(0.05, 0.95)) * (REPEAT / COLS),
                    v=clamp((cy + rng.uniform(0.05, 0.95)) * (BAND / ROWS),
                            0.4, BAND - 0.4),
                    r=rng.uniform(0.11, 0.22), tint=rng.randrange(6),
                    ang=rng.uniform(0, math.pi), ln=rng.uniform(0.12, 0.55)))
    return neps


def paint_tweed(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        # A 2/2 twill grain, drawn at thread scale in the field itself.
        top = (int(math.floor(u * 4)) + int(math.floor(v * 4))) % 4 < 2
        c = lighten(c, 0.05) if top else darken(c, 0.06)
        # Heather: a slow wander between two dye lots of the same wool.
        w = 2 * math.pi * u / REPEAT
        n = (0.5 * math.sin(w + 0.7) + 0.3 * math.sin(2 * w + 2.4)
             + 0.4 * math.sin(v * 0.9 + 1.1) + 0.2 * math.sin(v * 2.7))
        c = mix(c, lighten(c, 0.16) if n > 0 else darken(c, 0.14),
                clamp(abs(n) * 0.5, 0, 1))
        return c + (255,)

    img.paste(soft_field(long_c, field, res=4, u0=u0, resample=Image.NEAREST), (0, 0))

    for off in stamp_offsets(long_c, u0):
        for n in cached("tweed", _tweed_field):
            ua = n["u"] + off
            if ua < u0 - 1.0 or ua > u0 + long_c + 1.0:
                continue
            col = mix(m[n["tint"] % len(m)], accent, bloom(ua / bp) * amp * 0.28)
            x = ua - u0
            stroke(d, (x - n["ln"] * math.cos(n["ang"]),
                       n["v"] - n["ln"] * math.sin(n["ang"])),
                   (x + n["ln"] * math.cos(n["ang"]),
                    n["v"] + n["ln"] * math.sin(n["ang"])),
                   col, n["r"], alpha=232)


# ---- windowpane -----------------------------------------------------------

def paint_windowpane(img, ctx):
    """One hairline in each direction per 8 cells: the sparsest check there is."""
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    base = cw["motifs"][0]

    def field(u, v):
        c = ground_at(cw, v)
        top = (int(math.floor(u * 4)) + int(math.floor(v * 4))) % 4 < 2
        return (lighten(c, 0.035) if top else darken(c, 0.045)) + (255,)

    img.paste(soft_field(long_c, field, res=4, u0=u0, resample=Image.NEAREST), (0, 0))

    PITCH = 8.0                       # divides REPEAT and BAND
    W = 0.09
    h = BAND
    i0 = int(math.floor(u0 / PITCH)) - 1
    i1 = int(math.ceil((u0 + long_c) / PITCH)) + 1
    for i in range(i0, i1 + 1):
        ua = i * PITCH
        if ua < u0 - 1 or ua > u0 + long_c + 1:
            continue
        col = mix(base, accent, bloom(ua / bp) * amp * 0.30)
        stroke(d, (ua - u0, -0.2), (ua - u0, h + 0.2), col, W, alpha=225, cap=False)
    # The lengthwise hairlines are drawn in slices, each taking its colour
    # from bloom at its own position. Drawing one long line in a single
    # variant-dependent colour would put a visible colour step at every seam,
    # because the line spans the joint.
    step = 0.5
    for k in range(BAND // int(PITCH)):
        v = (k + 0.5) * PITCH
        for j in range(int(long_c / step)):
            ua = u0 + j * step
            col = mix(base, accent, bloom((ua + step * 0.5) / bp) * amp * 0.26)
            stroke(d, (j * step, v), ((j + 1) * step, v), col, W, alpha=225, cap=False)


# ---- leopard --------------------------------------------------------------

def _leopard_field():
    """Broken rosettes: two or three arcs round a darker patch, never a ring.

    The break in the ring is the whole character of the print -- a closed ring
    reads as a polka dot with an outline.
    """
    rng = random.Random("leopard-v3")
    spots = []
    COLS, ROWS = 6, 3
    for cx in range(COLS):
        for cy in range(ROWS):
            for _ in range(rng.choice((0, 1, 1))):
                u = (cx + rng.uniform(0.05, 0.95)) * (REPEAT / COLS)
                v = clamp((cy + rng.uniform(0.05, 0.95)) * (BAND / ROWS),
                          1.1, BAND - 1.1)
                r = rng.uniform(1.45, 2.25)
                arcs, a = [], rng.uniform(0, 360)
                for _ in range(rng.randint(3, 4)):
                    span = rng.uniform(60, 105)
                    arcs.append((a, a + span, rng.uniform(0.92, 1.08)))
                    a += span + rng.uniform(12, 30)
                spots.append(dict(u=u, v=v, r=r, arcs=arcs,
                                  sq=rng.uniform(0.66, 0.90),
                                  tint=rng.randrange(3)))
    for i in range(14):        # fine flecks between the rosettes
        spots.append(dict(u=(i + rng.uniform(0.1, 0.9)) * (REPEAT / 14),
                          v=rng.uniform(0.7, BAND - 0.7), r=rng.uniform(0.20, 0.34),
                          arcs=None, sq=1.0, tint=rng.randrange(3)))
    return spots


def paint_leopard(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = (0.5 * math.sin(w + 0.9) + 0.3 * math.sin(2 * w + 2.6)
             + 0.45 * math.sin(v * 0.8 + 1.4))
        return mix(c, mix(c, m[1 % len(m)], 0.35), clamp(abs(n) * 0.5, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    for off in stamp_offsets(long_c, u0):
        for sp in cached("leopard", _leopard_field):
            ua = sp["u"] + off
            if ua < u0 - 2.0 or ua > u0 + long_c + 2.0:
                continue
            b = bloom(ua / bp)
            x, v, r = ua - u0, sp["v"], sp["r"]
            ink = mix(m[0 % len(m)], accent, b * amp * 0.26)
            if sp["arcs"] is None:
                dot(d, x, v, r, ink, alpha=232)
                continue
            core = mix(m[2 % len(m)], accent, b * amp * 0.20)
            # The tawny patch inside the ring. Too small and the rosette
            # reads as a pair of brackets rather than as a spot.
            d.ellipse([(x - r * 0.86) * U, (v - r * sp["sq"] * 0.86) * U,
                       (x + r * 0.86) * U, (v + r * sp["sq"] * 0.86) * U],
                      fill=rgba(core, 220))
            for a0, a1, f in sp["arcs"]:
                rr = r * f
                d.arc([(x - rr) * U, (v - rr * sp["sq"]) * U,
                       (x + rr) * U, (v + rr * sp["sq"]) * U],
                      a0, a1, fill=rgba(ink, 240), width=max(1, int(0.34 * U)))


# ---- paisley --------------------------------------------------------------

def _boteh(x, y, r, rot, curl, n=44):
    """Outline of a boteh (paisley droplet), built from a tapering spine.

    Two wrong turns are worth recording, because both render as something
    that is plainly not a paisley:

      * A cardioid. Its point is a cusp AT THE ORIGIN, so it draws as a circle
        with a dimple bitten out of it, not a droplet with a tail.
      * Offsetting the spine along the TANGENTIAL direction (perpendicular to
        the radius) rather than perpendicular to the spine's own tangent. The
        spine spirals, so the two differ, and the offset edges cross: the fill
        comes out as a crescent with a separate leaf floating inside it.

    So: sample the spine, take the normal from a finite difference of the
    spine itself, and taper the half-width to zero at the tip.
    """
    sgn = 1.0 if curl >= 0 else -1.0
    sweep = math.pi + abs(curl)

    def spine(t):
        th = rot + sgn * t * sweep
        rad = r * (1.0 - 0.55 * t)
        return x + rad * math.cos(th), y + rad * math.sin(th)

    def normal(t):
        ax, ay = spine(min(1.0, t + 0.004))
        bx, by = spine(max(0.0, t - 0.004))
        tx, ty = ax - bx, ay - by
        L = math.hypot(tx, ty) or 1e-9
        return -ty / L, tx / L

    left, right = [], []
    for i in range(n + 1):
        t = i / n
        px, py = spine(t)
        nx, ny = normal(t)
        half = r * 0.40 * (1.0 - t) ** 0.68
        left.append(((px + half * nx) * U, (py + half * ny) * U))
        right.append(((px - half * nx) * U, (py - half * ny) * U))

    # Dome off the fat end: a half-circle from the right edge round to the
    # left edge, passing behind the base.
    bx, by = spine(0.0)
    nx, ny = normal(0.0)
    a0 = math.atan2(-ny, -nx)
    cap = []
    for k in range(1, 12):
        a = a0 - math.pi * k / 12
        cap.append(((bx + r * 0.40 * math.cos(a)) * U,
                    (by + r * 0.40 * math.sin(a)) * U))
    return left + right[::-1] + cap


def _paisley_field():
    rng = random.Random("paisley-v3")
    marks = []
    # Four large botehs to the repeat rather than six small ones: at a 60pt
    # band a 3-cell droplet is 11pt across and reads as a blob, not a paisley.
    NC = 4
    depths = [6.0, 10.0, 6.8, 9.4]
    for ci in range(NC):
        marks.append(dict(
            kind="boteh",
            u=(ci + rng.uniform(0.2, 0.8)) * (REPEAT / NC),
            v=depths[ci] + rng.uniform(-0.4, 0.4),
            r=rng.uniform(3.9, 4.7), rot=rng.uniform(0, math.tau),
            bend=rng.choice((-1, 1)) * rng.uniform(1.05, 1.45),
            tint=rng.randrange(4),
            dots=[(rng.uniform(-0.40, 0.30), rng.uniform(-0.38, 0.38))
                  for _ in range(rng.randint(4, 7))]))
    for i in range(22):        # the small filler flowers of a bandana ground
        marks.append(dict(kind="floret",
                          u=(i + rng.uniform(0.1, 0.9)) * (REPEAT / 22),
                          v=rng.uniform(1.0, BAND - 1.0),
                          r=rng.uniform(0.30, 0.52), rot=rng.uniform(0, math.tau),
                          bend=0.0, tint=rng.randrange(4), dots=[]))
    return marks


def paint_paisley(img, ctx):
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = 0.5 * math.sin(w + 2.0) + 0.35 * math.sin(3 * w) + 0.4 * math.sin(v * 1.1)
        return mix(c, darken(c, 0.09) if n > 0 else lighten(c, 0.06),
                   clamp(abs(n) * 0.4, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    for off in stamp_offsets(long_c, u0):
        for mk in cached("paisley", _paisley_field):
            ua = mk["u"] + off
            if ua < u0 - 4.0 or ua > u0 + long_c + 4.0:
                continue
            b = bloom(ua / bp)
            x, v, r = ua - u0, mk["v"], mk["r"]
            body = mix(m[mk["tint"] % len(m)], accent, b * amp * 0.26)
            line = mix(m[0 % len(m)], accent, b * amp * 0.18)
            if mk["kind"] == "boteh":
                # Outline then body, both with the SAME bend. Giving the inner
                # copy a different bend leaves a crescent instead of a droplet
                # -- the two curls simply do not line up.
                d.polygon(_boteh(x, v, r, mk["rot"], mk["bend"]),
                          fill=rgba(line, 242))
                d.polygon(_boteh(x, v, r * 0.82, mk["rot"], mk["bend"]),
                          fill=rgba(body, 242))
                for du, dv in mk["dots"]:
                    dot(d, x + du * r, v + dv * r, 0.26, line, alpha=235)
            else:
                for k in range(6):
                    a = math.tau * k / 6 + mk["rot"]
                    dot(d, x + r * math.cos(a), v + r * math.sin(a), r * 0.46,
                        body, alpha=238)
                dot(d, x, v, r * 0.40, line, alpha=240)


# ---- whitework / broderie anglaise ----------------------------------------

def _eyelet_field():
    rng = random.Random("eyelet-v3")
    marks = []
    NC = 8
    for ci in range(NC):
        cu = (ci + 0.5) * (REPEAT / NC)
        cv = 5.4 if ci % 2 == 0 else 10.6
        marks.append(dict(u=cu, v=cv, r=0.62, petals=6, rot=rng.uniform(0, 1.0)))
        for k in range(6):
            a = math.tau * k / 6 + 0.3
            marks.append(dict(u=cu + 1.55 * math.cos(a), v=cv + 1.55 * math.sin(a),
                              r=0.44, petals=0, rot=0.0))
    return marks


def paint_eyelet(img, ctx):
    """Whitework: punched holes with a raised satin rim. Tone, not colour."""
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    shadow = mix(cw["ground"], cw["ink"], 0.30)
    hole = mix(cw["ground"], cw["ink"], 0.55)
    rim = lighten(cw["ground"], 0.55)

    def field(u, v):
        c = ground_at(cw, v)
        top = (int(math.floor(u * 4)) + int(math.floor(v * 4))) % 4 < 2
        return (lighten(c, 0.03) if top else darken(c, 0.035)) + (255,)

    img.paste(soft_field(long_c, field, res=4, u0=u0, resample=Image.NEAREST), (0, 0))

    # Scalloped selvedges, in phase with the eyelet grid.
    PITCH = REPEAT / 8.0
    for v0, sgn in ((1.05, 1), (BAND - 1.05, -1)):
        i0 = int(math.floor((u0 - PITCH) / PITCH))
        i1 = int(math.ceil((u0 + long_c + PITCH) / PITCH))
        for i in range(i0, i1 + 1):
            ua = (i + 0.5) * PITCH
            if ua < u0 - PITCH or ua > u0 + long_c + PITCH:
                continue
            r = PITCH * 0.5
            x = ua - u0
            d.arc([(x - r) * U, (v0 - r) * U, (x + r) * U, (v0 + r) * U],
                  0 if sgn > 0 else 180, 180 if sgn > 0 else 360,
                  fill=rgba(shadow, 190), width=max(1, int(0.13 * U)))

    for off in stamp_offsets(long_c, u0):
        for mk in cached("eyelet", _eyelet_field):
            ua = mk["u"] + off
            if ua < u0 - 3.0 or ua > u0 + long_c + 3.0:
                continue
            b = bloom(ua / bp)
            x, v, r = ua - u0, mk["v"], mk["r"]
            hcol = mix(hole, accent, b * amp * 0.16)
            glow(d, x, v, r * 1.9, rim, a0=16)
            dot(d, x, v, r, hcol, alpha=225)
            dot(d, x, v, r * 0.62, mix(hcol, cw["ink"], 0.35), alpha=210)
            if mk["petals"]:
                for k in range(mk["petals"]):
                    a = math.tau * k / mk["petals"] + mk["rot"]
                    stroke(d, (x + r * 1.3 * math.cos(a), v + r * 1.3 * math.sin(a)),
                           (x + r * 2.0 * math.cos(a), v + r * 2.0 * math.sin(a)),
                           shadow, 0.10, alpha=170)


# ---- kantha ---------------------------------------------------------------

KANTHA_ROWS = ((1.5, 0), (3.4, 1), (5.2, 2), (7.1, 3), (9.0, 4),
               (10.8, 5), (12.7, 1), (14.5, 3))


def paint_kantha(img, ctx):
    """Rows of running stitch that ripple: the quilting, not the geometry.

    Sashiko is ruled and rigid; kantha wanders. The wander is a sum of sines
    of u with whole numbers of cycles per repeat, so it ripples freely and
    still meets itself exactly at every seam.
    """
    cw, roles, long_c, bp, d = ctx["cw"], ctx["roles"], ctx["long"], ctx["bp"], ctx["d"]
    u0 = ctx["u0"]
    anchor, accent, amp = roles["a"]
    m = cw["motifs"]

    def field(u, v):
        c = ground_at(cw, v)
        w = 2 * math.pi * u / REPEAT
        n = 0.5 * math.sin(w + 1.2) + 0.3 * math.sin(3 * w) + 0.4 * math.sin(v * 1.3)
        return mix(c, darken(c, 0.07) if n > 0 else lighten(c, 0.05),
                   clamp(abs(n) * 0.4, 0, 1)) + (255,)

    img.paste(soft_field(long_c, field, res=6, u0=u0), (0, 0))

    NDASH = 52                       # dashes per repeat; PITCH must divide it
    PITCH, DASH, W = REPEAT / NDASH, 0.36, 0.10
    for ri, (v0, mi) in enumerate(KANTHA_ROWS):
        ph = ri * 1.7

        def wave(u):
            w = 2 * math.pi * u / REPEAT
            return v0 + 0.42 * math.sin(w + ph) + 0.20 * math.sin(2 * w + ph * 2)

        i = int(math.floor((u0 - 1) / PITCH))
        while i * PITCH < u0 + long_c + 1:
            a = i * PITCH
            i += 1
            jr = motif_rng("kantha", ri, i % NDASH)
            ja = a + jr.uniform(-0.06, 0.06)
            jb = ja + DASH * jr.uniform(0.82, 1.18)
            mu = (ja + jb) * 0.5
            if mu < u0 - 1 or mu > u0 + long_c + 1:
                continue
            col = mix(m[mi % len(m)], accent, bloom(mu / bp) * amp * 0.24)
            dv = jr.uniform(-0.05, 0.05)
            stroke(d, (ja - u0, wave(ja) + dv), (jb - u0, wave(jb) + dv),
                   col, W, alpha=238)


# ---------------------------------------------------------------- painted plumbing

def render_paint(painter, cw, roles, long_cells, rng, grain="linen", u0=0.0):
    """Render `long_cells` of band starting at absolute band coordinate u0.

    Edge tiles are u0 = 0, length REPEAT. Corners are u0 = REPEAT/2, length
    REPEAT/2: the SECOND half of the repeat, so that the corner's outgoing end
    sits at u = REPEAT == 0 (mod REPEAT) and hands over to an edge tile in
    perfect phase -- and, because bloom has the same period, in perfect
    colour too, both landing on the anchor.
    """
    # RGB, not RGBA, and deliberately so: ImageDraw only blends an "RGBA"
    # fill colour into the image when the image itself is RGB. On an RGBA
    # image the fill REPLACES the pixel and every alpha in these painters
    # would silently be a no-op -- which is exactly how the first pass turned
    # soft star halos into hard-edged buttons.
    w, h = long_cells * U, BAND * U
    img = Image.new("RGB", (w, h), tuple(cw["ground"]))
    d = ImageDraw.Draw(img, "RGBA")
    painter(img, dict(cw=cw, roles=roles, long=long_cells, bp=REPEAT,
                      rng=rng, d=d, u0=u0))
    if grain == "linen":
        linen_grain(d, w, h)
    elif grain == "knit":
        weave_grain(d, w, h)
    return img


def mitre(band):
    """Reflect a square one-repeat band about its 45 degree diagonal.

    corner(x, y) = band(along = max(x, y), depth = min(x, y)). For x >= y that
    is the band unchanged; for x < y it is the band transposed. So: paste the
    transpose through a lower-left triangular mask. Identical in effect to the
    chart families' chart[min(r,c)][max(r,c)], but at pixel resolution.
    """
    n = band.size[0]
    tri = Image.new("L", (n, n), 0)
    ImageDraw.Draw(tri).polygon([(0, 0), (0, n), (n, n)], fill=255)
    out = band.copy()
    out.paste(band.transpose(Image.TRANSPOSE), (0, 0), tri)
    return out


# ---------------------------------------------------------------- families

FAMILIES = {
    "fairisle": dict(
        kind="chart", chart=FAIRISLE, colourway="fjord",
        blurb="dense banded knit: guards, seed rows, hollow lozenge"),
    "nordic": dict(
        kind="chart", chart=NORDIC, colourway="fjord",
        blurb="eight-point star yoke, chain-dash guards"),
    "kilim": dict(
        kind="chart", chart=KILIM, colourway="kilim",
        blurb="flatweave: chevron guards, stepped diamond, comb bars"),
    "lattice": dict(
        kind="chart", chart=LATTICE, colourway="heath",
        blurb="sparse argyle diamond net, allover"),
    "houndstooth": dict(
        kind="chart", chart=HOUNDSTOOTH, colourway="heath",
        blurb="dogtooth check: dense, allover, diagonal, two-tone"),
    "herringbone": dict(
        kind="chart", chart=HERRINGBONE, colourway="heath",
        blurb="broken twill, reversing every eight stitches"),
    "birdseye": dict(
        kind="chart", chart=BIRDSEYE, colourway="fjord",
        blurb="dobby pinhead spot, allover, no bands and no direction"),
    "chevron": dict(
        kind="chart", chart=CHEVRON, colourway="kilim",
        blurb="bold flatweave zigzag, wide marching stripes"),
    "sampler": dict(
        kind="chart", chart=SAMPLER, colourway="sampler",
        blurb="cross-stitch sampler: X motifs between dashed rules"),
    "nightsky": dict(
        kind="paint", painter=paint_nightsky, colourway="midnight", grain=None,
        blurb="dark ground, scattered stars, constellations, milky band"),
    "squares": dict(
        kind="paint", painter=paint_squares, colourway="orchard",
        blurb="pale ground, tight clusters of small green/yellow squares"),
    "sashiko": dict(
        kind="paint", painter=paint_sashiko, colourway="sashiko",
        blurb="indigo cotton, white running-stitch diamond net"),
    "mudcloth": dict(
        kind="paint", painter=paint_mudcloth, colourway="mud",
        blurb="mud-dyed strip cloth, rows of irregular hand marks"),
    "ikat": dict(
        kind="paint", painter=paint_ikat, colourway="kilim",
        blurb="feathered resist-dye bars, soft edges, no hard geometry"),
    "gingham": dict(
        kind="paint", painter=paint_gingham, colourway="picnic", grain=None,
        blurb="plain-weave check, three tones, uniform rhythm"),
    "tartan": dict(
        kind="paint", painter=paint_tartan, colourway="highland", grain=None,
        blurb="woven sett in warp and weft, 2/2 twill grain"),
    "ticking": dict(
        kind="paint", painter=paint_ticking, colourway="ticking",
        blurb="lengthwise bed-ticking stripes on slubby linen: no rhythm at all"),
    "polkadot": dict(
        kind="paint", painter=paint_polkadot, colourway="indigo",
        blurb="half-drop grid of big plain spots"),
    "terrazzo": dict(
        kind="paint", painter=paint_terrazzo, colourway="terrazzo",
        blurb="scattered irregular stone chips and grit on pale cement"),
    "shibori": dict(
        kind="paint", painter=paint_shibori, colourway="indigo", grain=None,
        blurb="itajime clamp resist: soft blooming squares, no hard edges"),
    "crackle": dict(
        kind="paint", painter=paint_crackle, colourway="wax",
        blurb="batik wax crackle: a fine irregular vein net over dyed blocks"),
    "seigaiha": dict(
        kind="paint", painter=paint_seigaiha, colourway="indigo",
        blurb="blue-sea-wave scallops, concentric arcs in fish-scale rows"),
    "blockprint": dict(
        kind="paint", painter=paint_blockprint, colourway="ajrakh",
        blurb="hand-stamped rosettes with block misregistration"),
    "tweed": dict(
        kind="paint", painter=paint_tweed, colourway="donegal", grain=None,
        blurb="donegal twill, near-solid, peppered with coloured neps"),
    "leopard": dict(
        kind="paint", painter=paint_leopard, colourway="savannah",
        blurb="broken rosettes on sun-bleached tan: irregular, big, organic"),
    "paisley": dict(
        kind="paint", painter=paint_paisley, colourway="bandana",
        blurb="boteh droplets and filler florets, bandana scale"),
    "eyelet": dict(
        kind="paint", painter=paint_eyelet, colourway="whitework", grain=None,
        blurb="broderie anglaise: punched holes and a scalloped selvedge, tone only"),
    "kantha": dict(
        kind="paint", painter=paint_kantha, colourway="kantha",
        blurb="rippling rows of running stitch in mismatched threads"),
    "windowpane": dict(
        kind="paint", painter=paint_windowpane, colourway="ticking", grain=None,
        blurb="one hairline every eight cells: the sparsest check there is"),
}

# What `--all` ships, and the folder each family lands in. Folder names are
# what the menu shows, so they say what the cloth is.
SHIPPED = (
    # The original folder keeps its plain name: it is also where generate.py
    # and NOTES.md live, and listThemes() would show it as an empty theme if
    # it held no images.
    ("fairisle", "fjord", 11, "textile"),
    ("nordic", "fjord", 14, "textile-nordic-star"),
    ("kilim", "kilim", 8, "textile-kilim"),
    ("lattice", "heath", 12, "textile-argyle"),
    ("houndstooth", "heath", 4, "textile-houndstooth"),
    ("herringbone", "heath", 15, "textile-herringbone"),
    ("birdseye", "fjord", 16, "textile-birdseye"),
    ("chevron", "kilim", 17, "textile-chevron"),
    ("sampler", "sampler", 18, "textile-cross-stitch"),
    ("nightsky", "midnight", 5, "textile-nightsky"),
    ("squares", "orchard", 3, "textile-green-squares"),
    ("sashiko", "sashiko", 7, "textile-sashiko"),
    ("mudcloth", "mud", 9, "textile-mudcloth"),
    ("ikat", "kilim", 2, "textile-ikat"),
    ("gingham", "picnic", 6, "textile-gingham"),
    ("tartan", "highland", 19, "textile-tartan"),
    ("ticking", "ticking", 20, "textile-ticking"),
    ("polkadot", "indigo", 21, "textile-polka-dot"),
    ("terrazzo", "terrazzo", 22, "textile-terrazzo"),
    ("shibori", "indigo", 23, "textile-shibori"),
    ("crackle", "wax", 24, "textile-batik-crackle"),
    ("seigaiha", "indigo", 25, "textile-seigaiha-waves"),
    ("blockprint", "ajrakh", 26, "textile-block-print"),
    ("tweed", "donegal", 27, "textile-tweed"),
    ("windowpane", "ticking", 28, "textile-windowpane"),
    ("leopard", "savannah", 29, "textile-leopard"),
    ("paisley", "bandana", 31, "textile-paisley"),
    ("eyelet", "whitework", 32, "textile-eyelet-whitework"),
    ("kantha", "kantha", 33, "textile-kantha"),
)


def finish(img, size, rng):
    out = img.resize(size, Image.LANCZOS).convert("RGB")
    return heather(out, rng)


def save(img, path):
    """Write a tile as a 256-colour PNG.

    The gaussian tooth these tiles carry is close to incompressible, which put
    a truecolour tile at ~180 kB and a whole family at ~10 MB. An adaptive
    256-colour palette with Floyd-Steinberg dithering is visually identical at
    this size -- checked side by side on the night sky, which is the worst
    case for banding -- and about 40% of the bytes.
    """
    img.quantize(colors=256, dither=Image.FLOYDSTEINBERG).save(path, optimize=True)


# ---------------------------------------------------------------- theme.lua

THEME = '''-- {folder} -- {blurb}
--
-- Generated by generate.py in frame/textile:
--     python3 generate.py --chart {chart} --colourway {colourway} --seed {seed} \\
--         --out {folder} --root ~/.hammerspoon/frame
--
-- Every tile draws the same pattern in the same phase and is exactly two
-- pattern repeats long, so the engine's dealt tile order still reads as one
-- continuous piece of cloth. The variants differ only in colour, and every
-- variant returns to the same anchor shade at both its edges.
return {{
  -- There are two dozen of these cloths. `secondary` drops the whole family
  -- into the menu's second tier -- below the main themes, above the retired
  -- ones -- where they sort together under their shared "textile" prefix
  -- instead of burying everything else.
  secondary = true,

  -- Matches the tiles' ground so the rounded inner corners blend in.
  fill = {{ red = {r:.4f}, green = {g:.4f}, blue = {b:.4f}, alpha = 1 }},

  edges = {{
    top    = {{ mode = "tile" }},
    bottom = {{ mode = "tile" }},
    left   = {{ mode = "tile" }},
    right  = {{ mode = "tile" }},
  }},
}}
'''


def write_theme(path, cw, chart, colourway, seed, folder, blurb):
    # The notch fill sits at the inner edge of the band, so match the ground
    # shade at full depth rather than the raw yarn colour.
    g = ground_at(cw, BAND - 1)
    with open(path, "w") as f:
        f.write(THEME.format(chart=chart, colourway=colourway, seed=seed,
                             folder=folder, blurb=blurb,
                             r=g[0] / 255, g=g[1] / 255, b=g[2] / 255))


# ---------------------------------------------------------------- build

def build(out, family_name, colourway_name, seed, write_theme_file=True,
          folder=None):
    fam = FAMILIES[family_name]
    cw = resolve(COLOURWAYS[colourway_name])
    os.makedirs(out, exist_ok=True)
    written = 0

    for edge, count in COUNTS.items():
        for k in range(1, count + 1):
            rng = random.Random(f"{seed}-{edge}-{k}")
            roles = variant_roles(cw, k - 1, EDGE_OFFSET[edge])
            if fam["kind"] == "chart":
                img = render_band(fam["chart"], cw, roles, LONG, rng)
            else:
                img = render_paint(fam["painter"], cw, roles, LONG, rng,
                                   fam.get("grain", "linen"), u0=0.0)
            if edge == "bottom":
                img = img.transpose(Image.FLIP_TOP_BOTTOM)
            elif edge == "left":
                img = img.transpose(Image.ROTATE_90)     # outer edge to the left
            elif edge == "right":
                img = img.transpose(Image.ROTATE_270)    # outer edge to the right
            size = H_TILE if edge in ("top", "bottom") else V_TILE
            save(finish(img, size, rng), os.path.join(out, f"{edge}-{k}.png"))
            written += 1

    rng = random.Random(f"{seed}-corner")
    roles = variant_roles(cw, 0, 0)
    if fam["kind"] == "chart":
        base = render_corner(fam["chart"], cw, roles, rng)
    else:
        # A corner is half a painted repeat: render the SECOND half, so its
        # outgoing end is at u = REPEAT and the adjoining edge tile starts at
        # u = 0 in exactly the same phase and the same anchor colour.
        base = mitre(render_paint(fam["painter"], cw, roles, PERIOD, rng,
                                  fam.get("grain", "linen"), u0=REPEAT - PERIOD))
    for name, op in (("tl", None),
                     ("tr", Image.FLIP_LEFT_RIGHT),
                     ("bl", Image.FLIP_TOP_BOTTOM),
                     ("br", Image.ROTATE_180)):
        img = base if op is None else base.transpose(op)
        save(finish(img, CORNER, random.Random(f"{seed}-corner-{name}")),
             os.path.join(out, f"corner-{name}.png"))
        written += 1

    if write_theme_file:
        write_theme(os.path.join(out, "theme.lua"), cw, family_name,
                    colourway_name, seed, folder or os.path.basename(out),
                    fam["blurb"])
    return written


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    here = os.path.dirname(os.path.abspath(__file__))
    ap.add_argument("--out", default=None,
                    help="output folder (default: this folder)")
    ap.add_argument("--root", default=os.path.dirname(here),
                    help="parent folder for --all and for a relative --out")
    ap.add_argument("--seed", type=int, default=11)
    ap.add_argument("--chart", default="fairisle", choices=sorted(FAMILIES),
                    help="pattern family")
    ap.add_argument("--colourway", default=None, choices=sorted(COLOURWAYS),
                    help="default: the family's own colourway")
    ap.add_argument("--all", action="store_true",
                    help="build every shipped family into its own theme folder")
    ap.add_argument("--only", default=None,
                    help="with --all: comma-separated family names to rebuild")
    ap.add_argument("--no-theme", action="store_true", help="don't write theme.lua")
    ap.add_argument("--list", action="store_true",
                    help="list families and colourways, then exit")
    args = ap.parse_args()

    if args.list:
        print("families (--chart):")
        for name in sorted(FAMILIES):
            f = FAMILIES[name]
            print(f"  {name:<12} [{f['kind']:>5}] default colourway "
                  f"{f['colourway']:<9} {f['blurb']}")
        print("\ncolourways (--colourway): " + ", ".join(sorted(COLOURWAYS)))
        print("\nshipped folders (--all):")
        for fam, cwn, seed, folder in SHIPPED:
            print(f"  {folder:<24} {fam} / {cwn} / seed {seed}")
        return

    if args.all:
        only = set(args.only.split(",")) if args.only else None
        for fam, cwn, seed, folder in SHIPPED:
            if only and fam not in only and folder not in only:
                continue
            out = os.path.join(args.root, folder)
            n = build(out, fam, cwn, seed, not args.no_theme, folder)
            print(f"wrote {n} images to {out} [{fam} / {cwn} / seed {seed}]")
        return

    out = args.out or here
    if not os.path.isabs(out):
        out = os.path.join(args.root, out)
    cwn = args.colourway or FAMILIES[args.chart]["colourway"]
    n = build(out, args.chart, cwn, args.seed, not args.no_theme,
              os.path.basename(out))
    print(f"wrote {n} images to {out} "
          f"[chart={args.chart} colourway={cwn} seed={args.seed}]")


if __name__ == "__main__":
    main()
