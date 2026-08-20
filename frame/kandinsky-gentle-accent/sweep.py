#!/usr/bin/env python3
"""
Containment sweep for kandinsky-gentle-accent/composition.lua.

Unlike the static themes' sweeps, this one has to check EVERY FRAME. The room
available across the band changes under a form as it slides onto a corner, so
a composition that is contained at spawn says nothing about the composition
thirty seconds later. This drives the real Lua update loop -- the same
`stepWorld` the frame runs -- for several simulated minutes per seed, across
several screen geometries and both motion modes, and reports the deepest
intrusion of any drawn geometry into the window rect over the whole run.

It runs offline, in a standalone Lua interpreter: no Hammerspoon, no `hs -c`.
composition.lua touches no hs.* API at load time, at composition time or
inside stepWorld -- only inside ctx.animate, which is never called here. Keep
it that way.

    python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
    /tmp/luaenv/bin/python sweep.py

Two measures, both reported:

  square      distance to the window as a SQUARE rect. This is what
              composition.lua enforces against, and what must be <= 0.
  rounded     distance to the window's actual shape, a rounded rect with 10pt
              corners (screenframe.cornerRadius); always looser than square.

The per-frame check is done in Lua, on a BOUNDING measure: each element's
farthest local point, times the scale in its transformation matrix, against
the signed distance from the element's transformed origin. That bound is
conservative -- if it clears, the real geometry clears -- so a pass is a
proof, and it costs one distance evaluation per element per frame instead of
twenty. Every Nth frame the exact per-vertex geometry is measured too, and
reported as the closest real approach, so the headroom is visible.

Exits non-zero if anything intrudes.
"""

import os
import sys
import time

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
]

# Overridable from the environment so a quick pass is one line:
#   KM_SEEDS=3 KM_MINUTES=1 python sweep.py
SEEDS = range(1, int(os.environ.get("KM_SEEDS", 12)) + 1)
FPS = int(os.environ.get("KM_FPS", 20))
MINUTES = float(os.environ.get("KM_MINUTES", 5.0))
EXACT_EVERY = 25  # frames between exact per-vertex measurements
MODES = tuple(os.environ.get("KM_MODES", "off,physics,drift").split(","))

LUA_CHECKER = r"""
local sqrt, abs, max, min = math.sqrt, math.abs, math.max, math.min

-- Signed distance to a rounded rect; radius 0 gives the square rect.
local function sdf(px, py, cx, cy, hx, hy, rad)
  local qx = abs(px - cx) - (hx - rad)
  local qy = abs(py - cy) - (hy - rad)
  local mx = (qx > 0) and qx or 0
  local my = (qy > 0) and qy or 0
  local inner = max(qx, qy)
  if inner > 0 then inner = 0 end
  return inner + sqrt(mx * mx + my * my) - rad
end

-- Flatten every element into local points plus the reach around each point.
-- Long polyline edges are subdivided here, once, so a chord between two
-- vertices cannot slip past the check.
local function probes(els)
  local out = {}
  for i = 1, #els do
    local e = els[i]
    local act = e.action or "fill"
    local strokes = act:find("stroke") ~= nil
    local half = strokes and ((e.strokeWidth or 0) * 0.5) or 0
    local pts, reach = {}, half
    if e.type == "circle" then
      pts[1] = { e.center.x, e.center.y }
      reach = (e.radius or 0) + half
    elseif e.type == "segments" then
      local co = e.coordinates
      local n = #co
      for k = 1, n do
        local a = co[k]
        pts[#pts + 1] = { a.x, a.y }
        local b = co[k + 1]
        if b then
          local dx, dy = b.x - a.x, b.y - a.y
          local len = sqrt(dx * dx + dy * dy)
          local steps = math.floor(len / 2.0)
          for j = 1, steps - 1 do
            local u = j / steps
            pts[#pts + 1] = { a.x + dx * u, a.y + dy * u }
          end
        end
      end
    end
    -- Farthest local point, for the cheap bounding test.
    local far = 0
    for k = 1, #pts do
      local d = sqrt(pts[k][1] ^ 2 + pts[k][2] ^ 2)
      if d > far then far = d end
    end
    out[i] = { pts = pts, reach = reach, far = far }
  end
  return out
end

-- Exact test for one element: every (subdivided) vertex through its matrix.
local function exactOne(p, m, cx, cy, hx, hy, rad)
  local m11, m12, m21, m22, tx, ty = 1, 0, 0, 1, 0, 0
  local k = 1
  if m then
    m11, m12, m21, m22, tx, ty = m.m11, m.m12, m.m21, m.m22, m.tX, m.tY
    k = sqrt(abs(m11 * m22 - m12 * m21))
  end
  local reach = p.reach * k
  local pts = p.pts
  local worst = -1e9
  for j = 1, #pts do
    local lx, ly = pts[j][1], pts[j][2]
    local x = m11 * lx + m21 * ly + tx
    local y = m12 * lx + m22 * ly + ty
    local v = reach - sdf(x, y, cx, cy, hx, hy, rad)
    if v > worst then worst = v end
  end
  return worst
end

-- Bounding test: one distance evaluation per MOVING element, against the
-- element's farthest local point scaled by its matrix. Conservative -- if
-- this clears, the real geometry clears.
--
-- Elements with no matrix are the static layer -- the rules, dot rows,
-- crosshatch -- whose coordinates are already absolute and, crucially, never
-- change. They are measured exactly, once, by staticWorst() before the
-- simulation starts, and skipped every frame after that. Doing it per frame
-- instead made the sweep roughly twenty times slower for no extra assurance:
-- a rule sampled along the ring carries several hundred vertices.
local function boundWorst(pr, xf, cx, cy, hx, hy, rad)
  local worst = -1e9
  for i = 1, #pr do
    local m = xf[i]
    if m then
      local p = pr[i]
      local k = sqrt(abs(m.m11 * m.m22 - m.m12 * m.m21))
      local v = (p.far + p.reach) * k - sdf(m.tX, m.tY, cx, cy, hx, hy, rad)
      if v > worst then worst = v end
    end
  end
  return worst
end

-- The static layer, measured exactly and once.
local function staticWorst(pr, xf, cx, cy, hx, hy, rad)
  local worst = -1e9
  for i = 1, #pr do
    if not xf[i] then
      local v = exactOne(pr[i], nil, cx, cy, hx, hy, rad)
      if v > worst then worst = v end
    end
  end
  return worst
end

local function exactWorst(pr, xf, cx, cy, hx, hy, rad)
  local worst = -1e9
  for i = 1, #pr do
    local v = exactOne(pr[i], xf[i] or nil, cx, cy, hx, hy, rad)
    if v > worst then worst = v end
  end
  return worst
end

-- Run one composition for `frames` frames, returning the worst bounding
-- intrusion (square and rounded), the worst exact intrusion on the sampled
-- frames, the element count and the total time spent inside stepWorld.
return function(fn, ctx, frames, dt, cx, cy, hx, hy, exactEvery, roundRad)
  local els = fn(ctx)
  local pr = probes(els)
  local w, step = ctx.world, ctx.step
  local xf = w.xf

  -- The static layer cannot move, so it is measured exactly, once.
  local bSq = staticWorst(pr, xf, cx, cy, hx, hy, 0)
  local bRd = staticWorst(pr, xf, cx, cy, hx, hy, roundRad)
  local ex = bSq
  local spent = 0

  for f = 1, frames do
    local a = os.clock()
    step(w, dt)
    spent = spent + (os.clock() - a)
    local v = boundWorst(pr, xf, cx, cy, hx, hy, 0)
    if v > bSq then bSq = v end
    local vr = boundWorst(pr, xf, cx, cy, hx, hy, roundRad)
    if vr > bRd then bRd = vr end
    if f % exactEvery == 0 then
      local e = exactWorst(pr, xf, cx, cy, hx, hy, 0)
      if e > ex then ex = e end
    end
  end

  return bSq, bRd, ex, #els, spent
end
"""


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    fn = lua.eval("loadfile")(COMP)()
    runner = lua.execute(LUA_CHECKER)

    frames = int(FPS * 60 * MINUTES)
    dt = 1.0 / FPS

    worst_sq = worst_rd = worst_ex = -1e9
    where = None
    counts = []
    step_seconds = 0.0
    step_frames = 0

    print(f"simulating {frames} frames ({MINUTES:.0f} min at {FPS}fps) per run\n")

    # "off" FIRST, and it is not decoration. composition.lua chooses its budget
    # from cfg.mode, so "off" is the only setting that builds the SHIPPING
    # composition -- ~130-165 elements against the animated 18. Skipping it
    # swept a frame nobody draws. It is also the strongest of the three runs:
    # stepWorld still integrates the drift velocities with the physics off, so
    # the whole still population is dragged round the ring, corners included,
    # and containment is checked at every position it passes through.
    for mode in MODES:
        lua.execute(
            "KANDINSKY_MOTION = { mode = '%s', fps = %d }" % (mode, FPS)
        )
        for geo in GEOMETRIES:
            _, W, H, gl, gt, gr, gb, ox, oy = geo
            iw, ih = W - gl - gr, H - gt - gb
            cx, cy = ox + gl + iw / 2.0, oy + gt + ih / 2.0
            hx, hy = iw / 2.0, ih / 2.0

            g_sq = g_rd = g_ex = -1e9
            g_seed = None
            g_counts = []
            for seed in SEEDS:
                ctx = lua.table_from(
                    {"W": W, "H": H, "ix": gl, "iy": gt, "iw": iw, "ih": ih,
                     "ox": ox, "oy": oy, "seed": seed, "time": 0}
                )
                sq, rd, ex, n, spent = runner(
                    fn, ctx, frames, dt, cx, cy, hx, hy, EXACT_EVERY,
                    CORNER_RADIUS,
                )
                g_counts.append(n)
                step_seconds += spent
                step_frames += frames
                if sq > g_sq:
                    g_sq, g_seed = sq, seed
                g_rd = max(g_rd, rd)
                g_ex = max(g_ex, ex)

            counts.extend(g_counts)
            print(
                f"{mode:<8} {geo[0]:<28}  square {g_sq:8.3f}pt  "
                f"rounded {g_rd:8.3f}pt  exact {g_ex:8.3f}pt  "
                f"elements {min(g_counts):3d}-{max(g_counts):3d}"
            )
            if g_sq > worst_sq:
                worst_sq, where = g_sq, (mode, geo[0], g_seed)
            worst_rd = max(worst_rd, g_rd)
            worst_ex = max(worst_ex, g_ex)

    runs = len(SEEDS) * len(GEOMETRIES) * len(MODES)
    print()
    print(f"seeds {SEEDS.start}-{SEEDS.stop - 1} x {len(GEOMETRIES)} geometries "
          f"x {len(MODES)} modes = {runs} runs, {runs * frames} frames")
    print(f"  worst intrusion, square window (bounding)  : "
          f"{max(worst_sq, 0.0):.3f}pt   [clearance {-worst_sq:.2f}pt]  "
          f"({where[0]}, {where[1]}, seed {where[2]})")
    print(f"  worst intrusion, rounded window (bounding) : "
          f"{max(worst_rd, 0.0):.3f}pt   [clearance {-worst_rd:.2f}pt]")
    print(f"  worst intrusion, exact geometry, sampled   : "
          f"{max(worst_ex, 0.0):.3f}pt   [clearance {-worst_ex:.2f}pt]")
    print(f"  elements per composition                   : "
          f"{min(counts)}-{max(counts)} (mean {sum(counts)/len(counts):.0f})")
    print(f"  stepWorld cost                             : "
          f"{step_seconds / step_frames * 1e6:.0f}us per frame "
          f"(standalone Lua 5.4, this machine)")

    return 0 if worst_sq <= 0.0 else 1


if __name__ == "__main__":
    sys.exit(main())
