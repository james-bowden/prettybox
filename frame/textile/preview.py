#!/usr/bin/env python3
"""Contact sheet, engine-order strip, screen-scale strip and corner join.

    python3 preview.py <theme-folder> [tag]      # writes ./out/<tag>-*.png

The strip replays screenframe.lua tileSequence() exactly, so the joints shown
are joints the engine will really produce.
"""
import os, sys
from PIL import Image, ImageDraw

MASK32 = 0xFFFFFFFF

def tile_sequence(count, seed, n):
    """Exact port of tileSequence() in screenframe.lua (deck dealing)."""
    seq = []
    if n <= 0:
        return seq
    if n == 1:
        return [1] * count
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
        for k in range(n, 1, -1):
            j = rnd() % k                 # lua: rnd() % k + 1, 1-based
            deck[k - 1], deck[j] = deck[j], deck[k - 1]
        if deck[0] == prev:
            deck[0], deck[1] = deck[1], deck[0]
        for k in range(n):
            if len(seq) >= count:
                break
            seq.append(deck[k])
            prev = deck[k]
    return seq


def load(folder, edge, n=12):
    return [Image.open(os.path.join(folder, f"{edge}-{i}.png")).convert("RGB")
            for i in range(1, n + 1)]


def strip(folder, edge, seed, count, out, scale=1.0, mark=False):
    imgs = load(folder, edge)
    seq = tile_sequence(count, seed, len(imgs))
    w, h = imgs[0].size
    sheet = Image.new("RGB", (w * count, h))
    for i, k in enumerate(seq):
        sheet.paste(imgs[k - 1], (i * w, 0))
    if mark:
        d = ImageDraw.Draw(sheet)
        for i in range(1, count):
            d.line([(i * w, h - 6), (i * w, h)], fill=(255, 0, 0), width=2)
    if scale != 1.0:
        sheet = sheet.resize((int(sheet.width * scale), int(sheet.height * scale)),
                             Image.LANCZOS)
    sheet.save(out)
    return seq


def contact(folder, out):
    edges = ["top", "left"]
    imgs = load(folder, "top")
    w, h = imgs[0].size
    cols, rows = 4, 3
    sheet = Image.new("RGB", (w * cols, h * rows), (20, 20, 20))
    for i, im in enumerate(imgs):
        sheet.paste(im, ((i % cols) * w, (i // cols) * h))
    # corners in a row underneath
    cs = [Image.open(os.path.join(folder, f"corner-{n}.png")).convert("RGB")
          for n in ("tl", "tr", "bl", "br")]
    cw, ch = cs[0].size
    full = Image.new("RGB", (sheet.width, sheet.height + ch), (20, 20, 20))
    full.paste(sheet, (0, 0))
    for i, c in enumerate(cs):
        full.paste(c, (i * cw, sheet.height))
    full = full.resize((full.width // 2, full.height // 2), Image.LANCZOS)
    full.save(out)


def corner_join(folder, out):
    """Top-left corner butted against the first two top tiles, and the
    left corner above the first two left tiles: checks corner->edge phase."""
    top = load(folder, "top")
    left = load(folder, "left")
    tl = Image.open(os.path.join(folder, "corner-tl.png")).convert("RGB")
    tr = Image.open(os.path.join(folder, "corner-tr.png")).convert("RGB")
    seq = tile_sequence(6, 1, 12)
    w, h = top[0].size
    cw, ch = tl.size
    out_img = Image.new("RGB", (cw * 2 + w * 3, h), (0, 0, 0))
    out_img.paste(tl, (0, 0))
    for i in range(3):
        out_img.paste(top[seq[i] - 1], (cw + i * w, 0))
    out_img.paste(tr, (cw + 3 * w, 0))
    out_img.save(out)


if __name__ == "__main__":
    folder = sys.argv[1]
    tag = sys.argv[2] if len(sys.argv) > 2 else os.path.basename(folder)
    d = os.environ.get("PREVIEW_OUT", "out")   # relative to CWD, not to this file
    os.makedirs(d, exist_ok=True)
    contact(folder, f"{d}/{tag}-contact.png")
    strip(folder, "top", 1, 8, f"{d}/{tag}-strip.png")
    strip(folder, "top", 1, 15, f"{d}/{tag}-screen.png", scale=0.5)
    strip(folder, "left", 3, 8, f"{d}/{tag}-strip-left.png")
    corner_join(folder, f"{d}/{tag}-corners.png")
    print("ok", tag)
