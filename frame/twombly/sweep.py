#!/usr/bin/env python3
"""
Containment sweep for frame/twombly/composition.lua.

Renders many seeds across several screen and gap geometries and reports the
deepest intrusion of any drawn shape into the window rect. Anything materially
above zero means something has escaped the band and is drawing on top of the
user's windows -- see THE CONTAINMENT RULE in CLAUDE.md.

    python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa numpy
    /tmp/luaenv/bin/python sweep.py

It must report 0.000pt.

Two measures, as in ../kandinsky-minimal/sweep.py:

  exact    signed distance to the ACTUAL window shape, a rounded rect with
           10pt corners. This is the number that matters.
  square   the same against a square-cornered rect, which over-reports near
           the corners by several points. Kept only for comparison with the
           older themes' published figures; do not chase it.

WHY THE MEASURING IS IN LUA.

The Kandinsky sweeps pull every element across the lupa boundary and measure
in Python. That works there because those compositions are a hundred-odd
elements of a few points each. This one is different in kind: the motif is a
loop chain, a single path that can be a thousand samples long, and a
composition runs to 80,000-100,000 points. Crossing the boundary per point
put a full sweep into the tens of minutes, which in practice means the sweep
does not get run, which defeats the object.

So the traversal is an embedded Lua chunk and only one number per composition
comes back. The measuring code still knows nothing about the composition: it
reads the finished element table, exactly as hs.canvas would, and it does not
call -- and must never call -- ring.limitAt or anything else the composition
uses to contain itself. Checking the containment with the containment code
would prove nothing.

`--verify` re-measures a sample in Python with numpy, independently, and
fails if the two disagree. Run it after touching either implementation.
"""

import argparse
import math
import os
import sys

from lupa import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
COMP = os.path.join(HERE, "composition.lua")

CORNER_RADIUS = 10.0   # screenframe.lua M.cornerRadius
EDGE_SAMPLE = 1.5      # resample every polyline edge at least this finely

# (label, W, H, gl, gt, gr, gb, ox, oy)
GEOMETRIES = [
    ("1920x1055 gap 60", 1920, 1055, 60, 60, 60, 60, 0, 25),
    ("1920x1055 gap 32", 1920, 1055, 32, 32, 32, 32, 0, 25),
    ("3440x1415 gap 90", 3440, 1415, 90, 90, 90, 90, 0, 25),
    ("1512x920  gap 46", 1512, 920, 46, 46, 46, 46, 0, 25),
    ("1920x1055 gap 60/40 uneven", 1920, 1055, 60, 40, 60, 40, 0, 25),
    ("1920x1055 gap 24 thin", 1920, 1055, 24, 24, 24, 24, 0, 25),
]

MEASURE_LUA = r"""
local COMP, EDGE_SAMPLE, RAD = ...
local fn = loadfile(COMP)()

-- Signed distance to a rounded rect, negative inside. Deliberately written
-- out here rather than shared with anything: this file is the check.
local function sdRound(px, py, cx, cy, hx, hy, rad)
  local qx = math.abs(px - cx) - (hx - rad)
  local qy = math.abs(py - cy) - (hy - rad)
  local ox, oy = math.max(qx, 0), math.max(qy, 0)
  return math.min(math.max(qx, qy), 0) + math.sqrt(ox * ox + oy * oy) - rad
end

local function sdSquare(px, py, cx, cy, hx, hy)
  local qx = math.abs(px - cx) - hx
  local qy = math.abs(py - cy) - hy
  local ox, oy = math.max(qx, 0), math.max(qy, 0)
  return math.min(math.max(qx, qy), 0) + math.sqrt(ox * ox + oy * oy)
end

return function(W, H, gl, gt, gr, gb, ox, oy, seed)
  local iw, ih = W - gl - gr, H - gt - gb
  local left, top = ox + gl, oy + gt
  local cx, cy = left + iw / 2, top + ih / 2
  local hx, hy = iw / 2, ih / 2

  local ctx = { W = W, H = H, ix = gl, iy = gt, iw = iw, ih = ih,
                ox = ox, oy = oy, seed = seed, time = 0 }
  local els = fn(ctx)

  local worstE, worstS = -1e9, -1e9
  local nEls, nPts = 0, 0

  local function hit(px, py, reach)
    local e = reach - sdRound(px, py, cx, cy, hx, hy, RAD)
    if e > worstE then worstE = e end
    local s = reach - sdSquare(px, py, cx, cy, hx, hy)
    if s > worstS then worstS = s end
  end

  for _, e in ipairs(els) do
    nEls = nEls + 1
    local action = e.action or "fill"
    local strokes = action:find("stroke") ~= nil
    local half = strokes and ((e.strokeWidth or 0) * 0.5) or 0

    if e.type == "circle" then
      -- Full radius, gradient or not: a radial fill still covers the whole
      -- disc, and the flat fallback covers it opaquely.
      hit(e.center.x, e.center.y, (e.radius or 0) + half)
      nPts = nPts + 1

    elseif e.type == "segments" then
      local c = e.coordinates
      local n = #c
      if n == 1 then
        hit(c[1].x, c[1].y, half)
        nPts = nPts + 1
      else
        local last = e.closed and n or (n - 1)
        for i = 1, last do
          local a = c[i]
          local b = c[i % n + 1]
          local dx, dy = b.x - a.x, b.y - a.y
          local len = math.sqrt(dx * dx + dy * dy)
          -- Sample ALONG the edge, not just at its ends. A chord between two
          -- individually safe vertices can still cut the window corner.
          local steps = math.max(1, math.ceil(len / EDGE_SAMPLE))
          if steps > 400 then steps = 400 end
          for k = 0, steps do
            local u = k / steps
            hit(a.x + dx * u, a.y + dy * u, half)
            nPts = nPts + 1
          end
        end
      end
    end
  end

  return worstE, worstS, nEls, nPts
end
"""


def py_measure(els, W, H, gl, gt, gr, gb, ox, oy):
    """Independent numpy re-implementation, for --verify."""
    import numpy as np

    iw, ih = W - gl - gr, H - gt - gb
    cx, cy = ox + gl + iw / 2.0, oy + gt + ih / 2.0
    hx, hy = iw / 2.0, ih / 2.0

    def sd(px, py):
        qx = np.abs(px - cx) - (hx - CORNER_RADIUS)
        qy = np.abs(py - cy) - (hy - CORNER_RADIUS)
        outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
        return np.minimum(np.maximum(qx, qy), 0) + outside - CORNER_RADIUS

    worst = -1e9
    for _, e in els.items():
        action = e["action"] or "fill"
        half = (e["strokeWidth"] or 0) / 2.0 if "stroke" in action else 0.0
        if e["type"] == "circle":
            c = e["center"]
            worst = max(worst, float((e["radius"] or 0) + half
                                     - sd(np.array([c["x"]]), np.array([c["y"]]))[0]))
        elif e["type"] == "segments":
            pts = [(p["x"], p["y"]) for _, p in e["coordinates"].items()]
            if not pts:
                continue
            a = np.array(pts, dtype=float)
            b = np.roll(a, -1, axis=0) if e["closed"] else a[1:]
            aa = a if e["closed"] else a[:-1]
            if len(aa) == 0:
                worst = max(worst, float(half - sd(a[:, 0], a[:, 1]).min()))
                continue
            seg = np.hypot(b[:, 0] - aa[:, 0], b[:, 1] - aa[:, 1])
            steps = np.clip(np.ceil(seg / EDGE_SAMPLE), 1, 400).astype(int)
            xs, ys = [], []
            for i in range(len(aa)):
                u = np.linspace(0, 1, steps[i] + 1)
                xs.append(aa[i, 0] + (b[i, 0] - aa[i, 0]) * u)
                ys.append(aa[i, 1] + (b[i, 1] - aa[i, 1]) * u)
            px, py = np.concatenate(xs), np.concatenate(ys)
            worst = max(worst, float(half - sd(px, py).min()))
    return worst


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seeds", type=int, default=90)
    ap.add_argument("--verify", action="store_true",
                    help="cross-check the Lua measurement against numpy")
    args = ap.parse_args()

    lua = LuaRuntime(unpack_returned_tuples=True)
    measure = lua.execute(MEASURE_LUA, COMP, EDGE_SAMPLE, CORNER_RADIUS)

    seeds = range(1, args.seeds + 1)
    all_e, all_s, where = -1e9, -1e9, None
    counts, points = [], []

    for geo in GEOMETRIES:
        label = geo[0]
        g_e, g_s, g_where = -1e9, -1e9, None
        g_counts = []
        for seed in seeds:
            e, s, n, p = measure(*geo[1:], seed)
            g_counts.append(int(n))
            points.append(int(p))
            if e > g_e:
                g_e, g_where = e, seed
            if s > g_s:
                g_s = s
        counts.extend(g_counts)
        print(f"{label:<28}  exact {max(g_e, 0.0):6.3f}pt   "
              f"square {max(g_s, 0.0):6.3f}pt   "
              f"elements {min(g_counts):3d}-{max(g_counts):3d}   "
              f"worst seed {g_where}")
        if g_e > all_e:
            all_e, where = g_e, (label, g_where)
        all_s = max(all_s, g_s)

    print()
    print(f"seeds {seeds.start}-{seeds.stop - 1} over {len(GEOMETRIES)} geometries")
    print(f"  worst intrusion, exact rounded window : {max(all_e, 0.0):.3f}pt  "
          f"({where[0]}, seed {where[1]})")
    print(f"  worst intrusion, square window        : {max(all_s, 0.0):.3f}pt")
    print(f"  elements per composition              : "
          f"{min(counts)}-{max(counts)} (mean {sum(counts)/len(counts):.0f})")
    print(f"  points measured per composition       : "
          f"{min(points)}-{max(points)} (mean {sum(points)/len(points):.0f})")

    if args.verify:
        print()
        fn = lua.eval("loadfile")(COMP)()
        bad = 0
        for geo in GEOMETRIES:
            _, W, H, gl, gt, gr, gb, ox, oy = geo
            for seed in (1, 2, 3, 7, 11):
                ctx = lua.table_from({
                    "W": W, "H": H, "ix": gl, "iy": gt,
                    "iw": W - gl - gr, "ih": H - gt - gb,
                    "ox": ox, "oy": oy, "seed": seed, "time": 0})
                lua_e, _, _, _ = measure(*geo[1:], seed)
                np_e = py_measure(fn(ctx), W, H, gl, gt, gr, gb, ox, oy)
                if abs(lua_e - np_e) > 1e-6:
                    bad += 1
                    print(f"  MISMATCH {geo[0]} seed {seed}: "
                          f"lua {lua_e:.6f} numpy {np_e:.6f}")
        print(f"  verify: {'OK' if bad == 0 else str(bad) + ' MISMATCHES'} "
              f"(numpy cross-check of 30 compositions)")
        if bad:
            return 2

    return 0 if all_e <= 0.05 else 1


if __name__ == "__main__":
    sys.exit(main())
