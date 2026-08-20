#!/usr/bin/env python3
"""
Containment sweep for kandinsky-minimal/composition.lua.

Renders many seeds across several screen/gap geometries and reports the
deepest intrusion of any drawn shape into the window rect. Anything
materially above zero means a motif has escaped the band and is drawing on
top of the user's windows -- see the containment rule in NOTES.md.

This is the offline twin of ../kandinsky/sweep.lua. That one runs inside
Hammerspoon (`hs -c`), which times out on long computations and needs
Hammerspoon to be running at all. This one loads composition.lua into a
standalone Lua interpreter, so it can be run any time:

    python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
    /tmp/luaenv/bin/python sweep.py

composition.lua touches no hs.* API at load or call time, which is what makes
this possible. Keep it that way.

Two measures are reported:

  exact       signed distance to the ACTUAL window shape, a rounded rect with
              10pt corners. This is the number that matters.
  square      the older sweep's measure, which treats the window as a square
              rect and so over-reports near corners by up to ~4.1pt. Kept for
              comparison with the 1.25pt figure quoted for ../kandinsky/.
"""

import math
import os
import sys

from lupa import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
COMP = os.path.join(HERE, "composition.lua")

CORNER_RADIUS = 10.0  # screenframe.lua M.cornerRadius

# (label, W, H, gap-left, gap-top, gap-right, gap-bottom, ox, oy)
GEOMETRIES = [
    ("1920x1055 gap 60", 1920, 1055, 60, 60, 60, 60, 0, 25),
    ("1920x1055 gap 32", 1920, 1055, 32, 32, 32, 32, 0, 25),
    ("3440x1415 gap 90", 3440, 1415, 90, 90, 90, 90, 0, 25),
    ("1512x920  gap 46", 1512, 920, 46, 46, 46, 46, 0, 25),
    ("1920x1055 gap 60/40 uneven", 1920, 1055, 60, 40, 60, 40, 0, 25),
    ("2560x1055 gap 60 ultrawide", 2560, 1055, 60, 60, 60, 60, 0, 25),
    ("2048x1152 gap 60 no menu bar", 2048, 1152, 60, 60, 60, 60, 0, 0),
    ("3840x1055 gap 60 super-ultrawide", 3840, 1055, 60, 60, 60, 60, 0, 25),
    ("1080x1895 gap 60 portrait", 1080, 1895, 60, 60, 60, 60, 0, 25),
]

SEEDS = range(1, 121)


def rounded_rect_sd(px, py, cx, cy, hx, hy, rad):
    """Signed distance to a rounded rect. Negative inside."""
    qx = abs(px - cx) - (hx - rad)
    qy = abs(py - cy) - (hy - rad)
    outside = math.hypot(max(qx, 0.0), max(qy, 0.0))
    return min(max(qx, qy), 0.0) + outside - rad


def square_rect_sd(px, py, cx, cy, hx, hy):
    qx = abs(px - cx) - hx
    qy = abs(py - cy) - hy
    return min(max(qx, qy), 0.0) + math.hypot(max(qx, 0.0), max(qy, 0.0))


def worst_for(fn, lua, geo, seed):
    _, W, H, gl, gt, gr, gb, ox, oy = geo
    iw, ih = W - gl - gr, H - gt - gb
    # Window rect in canvas coordinates -- exactly what buildFor computes.
    left, top = ox + gl, oy + gt
    cx, cy = left + iw / 2.0, top + ih / 2.0
    hx, hy = iw / 2.0, ih / 2.0

    ctx = lua.table_from(
        {"W": W, "H": H, "ix": gl, "iy": gt, "iw": iw, "ih": ih,
         "ox": ox, "oy": oy, "seed": seed, "time": 0}
    )
    els = fn(ctx)

    worst_exact = worst_square = -1e9
    count = 0

    for _, e in els.items():
        count += 1
        action = e["action"] or "fill"
        strokes = "stroke" in action
        half_sw = (e["strokeWidth"] or 0.0) / 2.0 if strokes else 0.0
        etype = e["type"]

        if etype == "circle":
            c = e["center"]
            reach = (e["radius"] or 0.0) + half_sw
            worst_exact = max(
                worst_exact,
                reach - rounded_rect_sd(c["x"], c["y"], cx, cy, hx, hy, CORNER_RADIUS),
            )
            worst_square = max(
                worst_square, reach - square_rect_sd(c["x"], c["y"], cx, cy, hx, hy)
            )

        elif etype == "segments":
            pts = [(p["x"], p["y"]) for _, p in e["coordinates"].items()]
            if not pts:
                continue
            edges = list(zip(pts, pts[1:]))
            if e["closed"] and len(pts) > 2:
                edges.append((pts[-1], pts[0]))
            # Sample along each edge, not just the vertices: a chord across a
            # corner arc cuts inside the sampled path.
            for (x1, y1), (x2, y2) in edges:
                steps = max(1, min(24, int(math.hypot(x2 - x1, y2 - y1) / 2.0)))
                for i in range(steps + 1):
                    u = i / steps
                    px, py = x1 + (x2 - x1) * u, y1 + (y2 - y1) * u
                    worst_exact = max(
                        worst_exact,
                        half_sw
                        - rounded_rect_sd(px, py, cx, cy, hx, hy, CORNER_RADIUS),
                    )
                    worst_square = max(
                        worst_square,
                        half_sw - square_rect_sd(px, py, cx, cy, hx, hy),
                    )
            if len(pts) == 1:
                worst_exact = max(
                    worst_exact,
                    half_sw
                    - rounded_rect_sd(pts[0][0], pts[0][1], cx, cy, hx, hy,
                                      CORNER_RADIUS),
                )

    return worst_exact, worst_square, count


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    fn = lua.eval("loadfile")(COMP)()

    all_exact = all_square = -1e9
    where_exact = where_square = None
    counts = []

    for geo in GEOMETRIES:
        g_exact, g_square, g_where = -1e9, -1e9, None
        g_counts = []
        for seed in SEEDS:
            ex, sq, n = worst_for(fn, lua, geo, seed)
            g_counts.append(n)
            if ex > g_exact:
                g_exact, g_where = ex, seed
            g_square = max(g_square, sq)
        counts.extend(g_counts)
        print(
            f"{geo[0]:<28}  exact {max(g_exact, 0.0):6.2f}pt   "
            f"square {max(g_square, 0.0):6.2f}pt   "
            f"elements {min(g_counts):3d}-{max(g_counts):3d} "
            f"(mean {sum(g_counts)/len(g_counts):.0f})   worst seed {g_where}"
        )
        if g_exact > all_exact:
            all_exact, where_exact = g_exact, (geo[0], g_where)
        if g_square > all_square:
            all_square, where_square = g_square, geo[0]

    print()
    print(f"seeds {SEEDS.start}-{SEEDS.stop - 1} over {len(GEOMETRIES)} geometries")
    print(f"  worst intrusion, exact rounded window : {max(all_exact, 0.0):.3f}pt  "
          f"({where_exact[0]}, seed {where_exact[1]})")
    print(f"  worst intrusion, square window        : {max(all_square, 0.0):.3f}pt  "
          f"({where_square})")
    print(f"  elements per composition              : "
          f"{min(counts)}-{max(counts)} (mean {sum(counts)/len(counts):.0f})")

    return 0 if all_exact <= 0.05 else 1


if __name__ == "__main__":
    sys.exit(main())
