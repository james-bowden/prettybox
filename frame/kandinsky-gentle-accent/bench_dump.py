#!/usr/bin/env python3
"""
Dump one frame of the composition, fully transformed, in the flat format
bench.m reads. Used to measure what the per-frame canvas redraw actually
costs in CoreGraphics, which is the whole CPU question for an animated frame
and cannot be measured without reloading Hammerspoon.

    render/bench_dump.py <out.txt> [seed] [seconds-in]
"""
import math
import sys

import render

out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/km_scene.txt"
seed = int(sys.argv[2]) if len(sys.argv) > 2 else 5
warm = float(sys.argv[3]) if len(sys.argv) > 3 else 30.0

L, ctx, els, theme = render.lua_setup(seed)
world, step = ctx.world, ctx.step
for _ in range(int(warm * render.FPS)):
    step(world, 1.0 / render.FPS)

recs = render.snapshot(els, world.xf)
W, H, GAP, OX, OY = render.W, render.H, render.GAP, render.OX, render.OY
CW, CH = render.CW, render.CH
lines = []


def c4(c):
    return " ".join("%.4f" % (v / 255.0) for v in c)


# ground strips + notches, exactly as screenframe lays them down
fill = render.col(theme["fill"])
inx, iny = OX + GAP, OY + GAP
iw, ih = W - 2 * GAP, H - 2 * GAP
for r in [(0, 0, CW, iny), (0, iny + ih, CW, CH - (iny + ih)),
          (0, iny, inx, ih), (inx + iw, iny, CW - (inx + iw), ih)]:
    lines.append("S %g %g %g %g %s" % (r[0], r[1], r[2], r[3], c4(fill)))
for (px, py, cx, cy, a1, a2) in [
    (inx, iny, inx + 10, iny + 10, 180, 270),
    (inx + iw, iny, inx + iw - 10, iny + 10, 270, 360),
    (inx + iw, iny + ih, inx + iw - 10, iny + ih - 10, 0, 90),
    (inx, iny + ih, inx + 10, iny + ih - 10, 90, 180),
]:
    pts = [(px, py)]
    for i in range(13):
        a = math.radians(a1 + (a2 - a1) * i / 12)
        pts.append((cx + math.cos(a) * 10, cy + math.sin(a) * 10))
    flat = " ".join("%g %g" % p for p in pts)
    lines.append("F %d %s %s" % (len(pts), flat, c4(fill)))

nc = ng = npl = 0
for rec in recs:
    k = render.scale_of(rec["mat"])
    if rec["type"] == "circle":
        x, y = render.apply(rec["mat"], *rec["c"])
        rad = rec["r"] * k
        if rec.get("grad"):
            i0, i1 = rec["grad"]
            lines.append("G %g %g %g %s %s" % (x, y, rad, c4(i0), c4(i1)))
            ng += 1
        elif rec["fill"]:
            lines.append("C %g %g %g %s" % (x, y, rad, c4(rec["fill"])))
            nc += 1
    else:
        pts = [render.apply(rec["mat"], px, py) for px, py in rec["pts"]]
        flat = " ".join("%g %g" % p for p in pts)
        lines.append("L %d %s %s %g" % (len(pts), flat, c4(rec["stroke"]),
                                        rec["sw"] * k))
        npl += 1

open(out, "w").write("\n".join(lines) + "\n")
print(f"{len(recs)} elements ({nc} discs, {ng} gradients, {npl} polylines) "
      f"+ 8 ground -> {out}")
