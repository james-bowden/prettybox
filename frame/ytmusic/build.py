#!/usr/bin/env python3
"""
Turn the covers named in manifest.json into screenframe tiles.

This is step 2 of 2 and is entirely offline. To add or drop a cover, edit
"include" in manifest.json (or delete the entry outright) and re-run this --
there is no need to touch the network or re-read your history.

Usage:
    ../../ytmusic-venv/bin/python build.py
    ../../ytmusic-venv/bin/python build.py --contact-sheet   # also write /tmp sheets

Emits, into this folder, the names screenframe.lua auto-discovers:
    corner-tl.png corner-tr.png corner-bl.png corner-br.png   240x240, one cell
    top-N.png bottom-N.png                                    480x240, two cells
    left-N.png right-N.png                                    240x480, two cells
...plus theme.lua, whose `fill` is written from BG below so the two can never
drift apart.

EVERY COVER APPEARS AT MOST ONCE ON THE WHOLE FRAME. Cells with no cover to
put in them are left as bare background, so a half-empty frame is a visible,
honest signal that the collection needs more albums rather than something
padded out with repeats. See "One cover, one place" below.
"""

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageOps

HERE = Path(__file__).resolve().parent
COVERS = HERE / "covers"
MANIFEST = HERE / "manifest.json"

# One square cell, in source pixels. The engine scales a tile to the frame gap
# thickness (60pt here) and derives the tile count from the aspect ratio alone,
# so these numbers set resolution and proportion, never on-screen size. At a
# 60pt band on a Retina panel, 240px is ~2x the device pixels -- crisp.
CELL = 240
# Gutter *between* adjacent squares. Each tile carries half of it as a margin,
# so tile-meets-tile and tile-meets-corner both come out to a full GUTTER.
GUTTER = 12
ART = CELL - GUTTER          # 228px of actual cover
INSET = GUTTER // 2          # 6px margin inside each cell

# Ground colour behind and between the covers. Written into theme.lua too, so
# any sliver the engine's rounding leaves blends instead of showing a seam.
# An empty cell is simply this colour, i.e. nothing drawn at all.
BG = (19, 19, 22)

# Tile variants generated per edge. This is `n` in the engine's tileSequence():
# it deals from reshuffled decks of all n, so as long as an edge lays no more
# than n tiles, each variant is used AT MOST ONCE. That is the property the
# no-duplicates guarantee below rests on, so keep this comfortably above the
# tile count of any panel you might plug in.
VARIANTS = 32

# screenframe.lua's own per-edge seeds, from EDGE_SEED in that file.
ENGINE_SEED = {"top": 1, "bottom": 2, "left": 3, "right": 4}

# --------------------------------------------------------------------------
# Assumed panel, for working out how many tiles each edge lays.
#
# The engine sizes a tile by aspect ratio against the gap thickness, so a
# horizontal edge lays round(inner_width / (2 * gap)) tiles and a vertical one
# round(inner_height / (2 * gap)). Those numbers are what decide *which* tile
# variants get drawn, so the layout below needs them.
#
# Defaults are a common panel: 1920x1080 at the 60pt outer gap in
# ~/.aerospace.toml, less the menu bar. Override with --tiles-h / --tiles-v.
#
# Getting these wrong is not dangerous, only wasteful: a smaller real count
# means the last cover or two on an edge never gets drawn. It can never cause
# a duplicate, because each cover lives in exactly one tile file.
#
# MORE THAN ONE MONITOR: build for the SMALLEST count in each direction,
# taken across every panel you use -- unless you have enough covers to fill
# the largest, in which case build for that.
#
# The rule follows from how the engine deals tiles. tileSequence() shuffles a
# deck of all VARIANTS tiles and only then takes the first `count` of it, so
# a 16-tile edge draws exactly the first 16 of what a 20-tile edge draws:
# short edges get a PREFIX of long ones (verified here for 16-of-20 and
# 8-of-9). The variants every panel draws are therefore the first
# min(count) of them, and a cover placed outside that range is invisible on
# the panels that do not reach it.
#
# So with fewer covers than the biggest panel has cells -- the usual case --
# packing them into the smallest panel's range is what puts every cover on
# every screen. The wider panel's extra tiles come out bare, but they are
# scattered along the edge by the shuffle rather than left as one dead run.
#
# Building for the largest instead spreads the same covers over more cells,
# and then each panel additionally loses the covers that landed past its own
# end of the run: measured here with 96 covers on a 2560x1080 and a 2048x1152
# panel, building 20x9 left 24 cells bare on BOTH, where building 16x8 left
# 20 bare on the wide one and 8 on the other.
#
#   hs -c 'screenframe.screenFacts()'   -- tilesH / tilesV per attached screen
# --------------------------------------------------------------------------
SCREEN_W, SCREEN_H = 1920, 1080
MENU_BAR = 25
GAP = 60


def default_counts():
    inner_w = SCREEN_W - 2 * GAP
    inner_h = (SCREEN_H - MENU_BAR) - 2 * GAP
    unit = 2 * GAP                       # a 2:1 tile at `GAP` thickness
    return (max(1, round(inner_w / unit)), max(1, round(inner_h / unit)))


# --------------------------------------------------------------------------
# The engine's tile scatter, ported verbatim
# --------------------------------------------------------------------------
MASK32 = 0xFFFFFFFF


def tile_sequence(count, seed, n):
    """
    Verbatim port of tileSequence() in screenframe.lua. Returns 1-based tile
    numbers -- the tile drawn at each position along an edge, in order.

    The engine deals from reshuffled decks of all n variants, so a run of n
    positions uses every variant exactly once and no variant is ever drawn
    twice in a row (including across a deck boundary).

    Note the deck order does not depend on `count` -- the loop just stops
    early -- so the sequence for a small count is a prefix of the sequence for
    a large one. That is what lets us reason about a shorter edge without
    knowing the exact panel.
    """
    seq = []
    if n <= 0:
        return seq
    if n == 1:
        return [1] * count

    # xorshift32, seeded per edge so the four edges differ.
    s = (seed * 0x9E3779B1) & MASK32
    if s == 0:
        s = 0x9E3779B1

    def rnd():
        nonlocal s
        s = (s ^ (s << 13)) & MASK32
        s = s ^ (s >> 17)
        s = (s ^ (s << 5)) & MASK32
        return s

    prev = None
    while len(seq) < count:
        deck = list(range(1, n + 1))
        for k in range(n, 1, -1):                    # Fisher-Yates
            j = rnd() % k + 1
            deck[k - 1], deck[j - 1] = deck[j - 1], deck[k - 1]
        if deck[0] == prev:                          # no repeat across decks
            deck[0], deck[1] = deck[1], deck[0]
        for k in range(n):
            if len(seq) >= count:
                break
            seq.append(deck[k])
            prev = deck[k]
    return seq


def load_included():
    if not MANIFEST.exists():
        sys.exit(f"No manifest at {MANIFEST}. Run fetch_history.py first.")
    data = json.loads(MANIFEST.read_text())

    covers, missing = [], []
    for entry in data.get("albums", []):
        if not entry.get("include"):
            continue
        path = COVERS / (entry.get("file") or "")
        if not path.exists():
            missing.append(entry.get("file"))
            continue
        covers.append((path, entry))

    if missing:
        print(f"  ! {len(missing)} included entries have no file on disk: "
              f"{', '.join(str(m) for m in missing[:4])}"
              f"{' ...' if len(missing) > 4 else ''}")
    if not covers:
        sys.exit("No included covers with files on disk -- nothing to build.")
    return covers


def square(path):
    """Cover scaled to fill the cell and centre-cropped. Never stretched."""
    img = Image.open(path).convert("RGB")
    # ImageOps.fit scales to cover the target box preserving aspect, then crops
    # the overflow -- so a not-quite-square source loses its edges rather than
    # being squashed.
    return ImageOps.fit(img, (ART, ART), Image.LANCZOS, centering=(0.5, 0.5))


# --------------------------------------------------------------------------
# One cover, one place
#
# The frame shows far more cells than there are covers: a 1920x1080 panel at a
# 60pt gap lays 15 tiles along each long edge and 8 along each short one, which
# with two cells per tile and four corners is 96 cells. Filling those by
# cycling a short collection is what makes the same sleeve show up four times.
#
# So: each cover is placed in exactly ONE cell of ONE tile file, anywhere on
# the frame, and every other cell is left as bare background. Two facts make
# that a guarantee rather than a hope:
#
#   - A cover lives in one tile file, and a tile file belongs to one edge.
#   - Within an edge the engine deals from a shuffled deck of all VARIANTS
#     tiles, so while an edge lays no more than VARIANTS tiles, it draws each
#     tile file at most once.
#
# Together: at most one drawing of the tile, holding at most one copy of the
# cover. No duplicate is possible on any panel, and no adjacency search is
# needed any more -- two neighbouring cells simply cannot hold the same art.
#
# Which cells get the covers is chosen by walking the perimeter clockwise from
# the top-left corner and spacing the covers evenly around it, so a small
# collection reads as a sparse ring rather than a clump in one corner.
# --------------------------------------------------------------------------
def perimeter_cells(count_h, count_v):
    """
    Every cell the engine will draw, in clockwise visual order from top-left.

    A cell is ("corner", key) or ("edge", edge, position, slot) where position
    is 1-based along the engine's own laying order for that edge and slot is 0
    or 1 (left/right on a horizontal tile, top/bottom on a vertical one).
    """
    cells = [("corner", "tl")]
    # Top edge: the engine lays left to right, which is also clockwise.
    for p in range(1, count_h + 1):
        cells += [("edge", "top", p, 0), ("edge", "top", p, 1)]
    cells.append(("corner", "tr"))
    # Right edge: engine lays top to bottom -- clockwise as well.
    for p in range(1, count_v + 1):
        cells += [("edge", "right", p, 0), ("edge", "right", p, 1)]
    cells.append(("corner", "br"))
    # Bottom edge: engine lays left to right, so clockwise runs it backwards.
    for p in range(count_h, 0, -1):
        cells += [("edge", "bottom", p, 1), ("edge", "bottom", p, 0)]
    cells.append(("corner", "bl"))
    # Left edge: engine lays top to bottom, so clockwise runs it backwards.
    for p in range(count_v, 0, -1):
        cells += [("edge", "left", p, 1), ("edge", "left", p, 0)]
    return cells


def check_engine_port(count_h, count_v):
    """
    Assert the property the no-duplicates guarantee actually depends on.

    If screenframe.lua's scatter is ever changed again and this port is not
    updated with it, the frame can start drawing a tile twice on one edge and
    the "one cover, one place" reasoning quietly stops holding. So check it
    rather than trust it: every deck of VARIANTS must be a permutation, and no
    tile may repeat within the run an edge actually lays.
    """
    for edge, seed in ENGINE_SEED.items():
        count = count_h if edge in ("top", "bottom") else count_v
        deck = tile_sequence(VARIANTS, seed, VARIANTS)
        if sorted(deck) != list(range(1, VARIANTS + 1)):
            sys.exit(f"tile_sequence() no longer deals a permutation for {edge}. "
                     "screenframe.lua's tileSequence() has changed -- re-port it "
                     "into build.py before trusting this build.")
        laid = tile_sequence(count, seed, VARIANTS)
        if len(set(laid)) != len(laid):
            sys.exit(f"{edge} would draw the same tile twice in {count} tiles.")
        if laid != deck[:count]:
            sys.exit(f"{edge}: a short edge is no longer a prefix of a long one; "
                     "the placement logic assumes it is.")


def place(n_covers, count_h, count_v):
    """
    Map each cover index to one cell, spread evenly around the perimeter.

    Returns (corner_of, slot_of, n_placed, n_cells) where corner_of maps a
    corner key to a cover index and slot_of maps (edge, tile_number, slot) to
    a cover index. Anything absent from those maps is an empty cell.
    """
    cells = perimeter_cells(count_h, count_v)
    # Tile *file* numbers, in the order the engine draws them along each edge.
    order = {e: tile_sequence(max(count_h, count_v), ENGINE_SEED[e], VARIANTS)
             for e in ENGINE_SEED}

    n_placed = min(n_covers, len(cells))
    corner_of, slot_of = {}, {}
    for i in range(n_placed):
        # Even spacing: cover i lands a fraction (i + 0.5)/n of the way round.
        cell = cells[int((i + 0.5) * len(cells) / n_placed)]
        if cell[0] == "corner":
            corner_of[cell[1]] = i
        else:
            _, edge, position, slot = cell
            slot_of[(edge, order[edge][position - 1], slot)] = i
    return corner_of, slot_of, n_placed, len(cells)


def build_edge(name, arts, slot_of, out_dir):
    """
    Two cells per tile: side by side on top/bottom, stacked on left/right.

    A cell with no cover assigned is left as background -- see "One cover, one
    place". Most tiles in a small collection are entirely empty.
    """
    horizontal = name in ("top", "bottom")
    size = (CELL * 2, CELL) if horizontal else (CELL, CELL * 2)
    offset = (CELL + INSET, INSET) if horizontal else (INSET, CELL + INSET)

    written = []
    for i in range(1, VARIANTS + 1):
        tile = Image.new("RGB", size, BG)
        a = slot_of.get((name, i, 0))
        b = slot_of.get((name, i, 1))
        if a is not None:
            tile.paste(arts[a], (INSET, INSET))
        if b is not None:
            tile.paste(arts[b], offset)
        path = out_dir / f"{name}-{i}.png"
        tile.save(path)
        written.append(path)
    return written


def build_corners(arts, corner_of, out_dir):
    """One cell each, on a square 240x240 tile -- a cover fits it directly."""
    written = []
    for key in ("tl", "tr", "bl", "br"):
        tile = Image.new("RGB", (CELL, CELL), BG)
        pick = corner_of.get(key)
        if pick is not None:
            tile.paste(arts[pick], (INSET, INSET))
        path = out_dir / f"corner-{key}.png"
        tile.save(path)
        written.append(path)
    return written


def write_theme(tiles_h, tiles_v, variants=VARIANTS):
    r, g, b = (c / 255 for c in BG)
    (HERE / "theme.lua").write_text(f"""-- YouTube Music album covers, laid out as squares running around the frame.
--
-- Generated by build.py -- do not hand-edit `fill`, it is written from BG in
-- build.py so the tile background and the engine's ground can never drift.
--
-- To change which covers appear, edit "include" in manifest.json and re-run
-- build.py. To pull in newer listening, run fetch_history.py first.
--
-- Tiles are auto-discovered by screenframe.lua: corners are square (one cell)
-- and edge tiles are 2:1 / 1:2 (two cells), so the frame reads as a single
-- run of equal squares turning each corner. Every cover appears at most once
-- on the whole frame; cells with no cover left to give them are empty.
return {{
  fill = {{ red = {r:.3f}, green = {g:.3f}, blue = {b:.3f}, alpha = 1 }},

  -- The point at which this theme actually breaks, for screenframe's fitness
  -- check: an edge laying more than VARIANTS tiles starts a second deck and
  -- can draw the same cover twice, which is the one thing the whole build is
  -- arranged to prevent. Raise VARIANTS in build.py and rebuild to go past it.
  --
  -- Deliberately NOT the {tiles_h}x{tiles_v} this set was built for. Falling short of
  -- that leaves cells bare, and bare cells are this theme working as intended
  -- -- an honest signal that the collection wants more albums, not a reason
  -- to grey the theme out of the menu.
  requires = {{ tiles = {{ h = {variants}, v = {variants} }} }},

  edges = {{
    top    = {{ mode = "tile" }},
    bottom = {{ mode = "tile" }},
    left   = {{ mode = "tile" }},
    right  = {{ mode = "tile" }},
  }},
}}
""")


def clean(out_dir):
    """Remove tiles from a previous run so a shrunken set leaves no orphans."""
    pattern = re.compile(r"^(corner-(tl|tr|bl|br)|(top|bottom|left|right)-\d+)$")
    gone = 0
    for path in out_dir.glob("*.png"):
        if pattern.match(path.stem):
            path.unlink()
            gone += 1
    return gone


# ImageMagick on macOS ships no font configuration, so montage dies with
# "unable to read font ``" the moment it wants to draw a label. Point it at a
# real file on disk.
FONT = "/System/Library/Fonts/Monaco.ttf"


def contact_sheet(covers, out):
    """Montage of every included cover, labelled, to eyeball what got picked."""
    args = []
    for path, entry in covers:
        args += ["-label", f"{entry['n']:03d} {entry['artist']}\n{entry['album']}",
                 str(path)]
    cmd = ["magick", "montage"]
    if Path(FONT).exists():
        cmd += ["-font", FONT, "-pointsize", "13"]
    cmd += [*args, "-tile", "6x", "-geometry", "220x220+6+6",
            "-background", "#%02x%02x%02x" % BG, "-fill", "white", str(out)]
    subprocess.run(cmd, check=True)
    return out


def tile_sheet(out, edge, count):
    """
    An edge exactly as the engine will lay it: the tiles it actually deals, in
    the order tileSequence() deals them, butted together with no padding and
    led by the corner they start from.

    What you see between any two squares is exactly the gutter the frame will
    draw, so this is the sheet to check for uneven gutters, squashed covers,
    and -- now -- that no cover shows up twice.
    """
    lead = {"top": "tl", "bottom": "bl", "left": "tl", "right": "tr"}[edge]
    seq = tile_sequence(count, ENGINE_SEED[edge], VARIANTS)
    files = [str(HERE / f"corner-{lead}.png")] + \
            [str(HERE / f"{edge}-{i}.png") for i in seq]
    horizontal = edge in ("top", "bottom")
    cmd = ["magick", "montage"]
    if Path(FONT).exists():
        cmd += ["-font", FONT]
    cmd += [*files,
            "-tile", f"{len(files)}x1" if horizontal else f"1x{len(files)}",
            "-geometry", "+0+0", "-background", "#%02x%02x%02x" % BG, str(out)]
    subprocess.run(cmd, check=True)
    return out


def main():
    dh, dv = default_counts()
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--contact-sheet", action="store_true",
                    help="also write a montage of the included covers, and the "
                         "top and left edges in engine order, to /tmp")
    ap.add_argument("--tiles-h", type=int, default=dh, metavar="N",
                    help=f"tiles the engine lays along the top/bottom edges "
                         f"(default {dh}, from a {SCREEN_W}x{SCREEN_H} panel at a "
                         f"{GAP}pt gap)")
    ap.add_argument("--tiles-v", type=int, default=dv, metavar="N",
                    help=f"tiles the engine lays along the left/right edges "
                         f"(default {dv})")
    args = ap.parse_args()

    if max(args.tiles_h, args.tiles_v) > VARIANTS:
        sys.exit(f"An edge laying more than {VARIANTS} tiles would start a second "
                 f"deck and could draw a cover twice. Raise VARIANTS in build.py.")

    covers = load_included()
    print(f"{len(covers)} covers included:")
    for _, entry in covers[:60]:
        print(f"  {entry['n']:3d}  {entry['artist']} - {entry['album']}")
    if len(covers) > 60:
        print(f"  ... and {len(covers) - 60} more")

    removed = clean(HERE)
    if removed:
        print(f"\nCleared {removed} tiles from the previous build.")

    arts = [square(p) for p, _ in covers]
    check_engine_port(args.tiles_h, args.tiles_v)
    corner_of, slot_of, placed, cells = place(len(arts), args.tiles_h, args.tiles_v)

    written = []
    for name in ("top", "bottom", "left", "right"):
        written += build_edge(name, arts, slot_of, HERE)
    written += build_corners(arts, corner_of, HERE)
    write_theme(args.tiles_h, args.tiles_v)

    print(f"\nFrame has {cells} cells: 4 corners + 2 x ({args.tiles_h} + "
          f"{args.tiles_h} + {args.tiles_v} + {args.tiles_v}) tiles.")
    print(f"Placed {placed} covers, each exactly once. No cover can appear "
          "twice anywhere on the frame.")
    if placed < cells:
        print(f"\n  {cells - placed} of {cells} cells are EMPTY -- there are not "
              f"enough covers to fill the frame.")
        print(f"  Add {cells - len(arts)} more albums to fill it: put them in "
              "MANUAL_ALBUMS in")
        print("  fetch_history.py and re-run it with --manual, or set up "
              "browser auth and")
        print("  run a real fetch. Then re-run this script.")
    if len(arts) > cells:
        print(f"\n  note: {len(arts) - cells} covers are surplus to the "
              f"{cells} cells and are not shown.")

    print(f"\nWrote {len(written)} tiles + theme.lua to {HERE}")
    print(f"  4 corners ({CELL}x{CELL}), {VARIANTS} variants x 4 edges "
          f"({CELL * 2}x{CELL} and {CELL}x{CELL * 2}), {GUTTER}px gutter")

    if args.contact_sheet:
        print(f"  contact sheet: {contact_sheet(covers, Path('/tmp/ytmusic-covers.png'))}")
        print(f"  top edge:      {tile_sheet(Path('/tmp/ytmusic-top.png'), 'top', args.tiles_h)}")
        print(f"  left edge:     {tile_sheet(Path('/tmp/ytmusic-left.png'), 'left', args.tiles_v)}")

    print("\nThe theme is now on disk. Activate it from the Hammerspoon menu bar\n"
          "icon, or with: hs -c 'screenframe.setTheme(\"ytmusic\")'")


if __name__ == "__main__":
    main()
