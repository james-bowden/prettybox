--------------------------------------------------------------------
-- Kandinsky, Bauhaus period -- procedural.
--
-- Rather than tiling pre-rendered images, this draws one continuous
-- composition that runs around the whole frame. Everything is placed in
-- ring coordinates (s, t):
--
--   s  distance travelled along the band's centre line, wrapping at the
--      perimeter, so a shape can start on the left edge and finish on the
--      top edge without knowing a corner happened
--   t  position across the band, -0.5 outer edge .. +0.5 inner edge
--
-- The centre line is a rounded rectangle, so long forms bend around the
-- corners instead of breaking at them.
--
-- IMPORTANT: every shape must stay inside |t| < 0.5. hs.canvas cannot clip
-- to the outside of a shape (measured: both reversePath and even-odd
-- composite paths clip to the interior instead), so there is nothing to trim
-- overspill -- anything crossing t = +0.5 lands on top of a window. Motifs
-- therefore choose their size first and their lateral position second, via
-- safeT(), which reserves room for the shape's own extent.
--
-- Vocabulary follows Composition VIII (1923), Several Circles (1926) and
-- Yellow-Red-Blue (1925): concentric circles, planetary discs, triangles,
-- arcs and fans, checkerboards, radiating lines, the dynamic black line,
-- and drifting dot clusters.
--
-- Returns f(ctx) -> { canvas elements }. ctx carries the ring geometry, a
-- seed, and a time value -- the hook an animated variant would drive.
--------------------------------------------------------------------

local BLACK = { 0.07, 0.06, 0.055 }

local PALETTE = {
  { 0.929, 0.741, 0.275 }, -- cadmium yellow
  { 0.961, 0.773, 0.094 }, -- brighter yellow
  { 0.910, 0.639, 0.239 }, -- ochre yellow
  { 0.788, 0.208, 0.169 }, -- vermilion
  { 0.851, 0.310, 0.239 }, -- warm red
  { 0.051, 0.216, 0.565 }, -- cobalt
  { 0.106, 0.373, 0.659 }, -- lighter blue
  { 0.086, 0.145, 0.420 }, -- deep ultramarine
  { 0.420, 0.290, 0.549 }, -- violet
  { 0.478, 0.549, 0.247 }, -- olive
  { 0.310, 0.478, 0.290 }, -- green
  { 0.651, 0.525, 0.373 }, -- ochre brown
  { 0.878, 0.780, 0.600 }, -- tan
  { 0.761, 0.761, 0.702 }, -- grey
  { 0.322, 0.227, 0.149 }, -- dark brown
}

-- The three he treated as primary, for moments wanting maximum contrast.
local PRIMARIES = { PALETTE[2], PALETTE[4], PALETTE[6] }

-- How far across the band a shape may reach.
--
-- Straight runs allow more than corners do. On a corner the band bends, so a
-- point pushed inward along the arc normal closes on the window's rounded
-- corner faster than a flat offset suggests -- measured overshoot was ~4.7pt
-- at t = 0.46. ARC_LIMIT is the safe value there, and the straight limit
-- tapers to it approaching each corner.
local STRAIGHT_LIMIT = 0.46
local ARC_LIMIT = 0.34

local function col(c, a)
  return { red = c[1], green = c[2], blue = c[3], alpha = a or 1 }
end

-- Small deterministic PRNG (Lehmer), so a seed always yields the same
-- composition and reloads don't reshuffle the frame.
local function newRng(seed)
  local s = math.floor(seed) % 2147483647
  if s <= 0 then s = s + 2147483646 end
  local r = {}
  function r.next()
    s = (s * 16807) % 2147483647
    return (s - 1) / 2147483646
  end
  function r.range(a, b) return a + r.next() * (b - a) end
  function r.int(a, b) return math.floor(r.range(a, b + 1 - 1e-9)) end
  function r.pick(t) return t[r.int(1, #t)] end
  function r.chance(p) return r.next() < p end
  return r
end

-- Lateral position that leaves room for a shape of the given half-extent
-- (as a fraction of band thickness), within the limit allowed at that point
-- on the ring. This is what keeps the frame off the windows.
-- Pass ring+s to get the limit for that point; omit them (long forms that
-- cross corners) to get the conservative corner limit everywhere.
local function safeT(r, halfExtent, ring, s)
  local limit = (ring and s) and ring.limitAt(s) or ARC_LIMIT
  local room = limit - halfExtent
  if room <= 0 then return 0 end
  return r.range(-room, room)
end

-- Pick a size, capped to what actually fits across the band here. Without the
-- cap a shape asking for 0.45 would overshoot at a corner, where only 0.34 is
-- available -- centring it is not enough, the shape itself has to shrink.
local function fitFrac(r, lo, hi, ring, s)
  return math.min(r.range(lo, hi), ring.limitAt(s))
end

--------------------------------------------------------------------
-- Ring path
--------------------------------------------------------------------

-- W/H and the inner rect are measured in the tiling area; ox/oy shift the
-- result into canvas coordinates, which span the whole panel including the
-- menu bar strip.
local function buildRing(W, H, ix, iy, iw, ih, ox, oy)
  ox, oy = ox or 0, oy or 0
  local th = {
    top = iy,
    left = ix,
    right = W - (ix + iw),
    bottom = H - (iy + ih),
  }

  local cx0, cx1 = ix * 0.5, (ix + iw + W) * 0.5
  local cy0, cy1 = iy * 0.5, (iy + ih + H) * 0.5

  -- Corner radius of the centre line, capped so the path can never fold
  -- back on itself on a narrow band.
  local rc = math.min(th.top, th.bottom, th.left, th.right) * 0.9
  rc = math.min(rc, (cx1 - cx0) * 0.5, (cy1 - cy0) * 0.5)

  local pieces, total = {}, 0

  local function line(x1, y1, x2, y2, nx, ny, thick)
    local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if len <= 0 then return end
    pieces[#pieces + 1] = {
      kind = "line", x1 = x1, y1 = y1,
      dx = (x2 - x1) / len, dy = (y2 - y1) / len,
      nx = nx, ny = ny, len = len, th = thick, s0 = total,
    }
    total = total + len
  end

  local function arc(cx, cy, a1, a2, thick)
    local len = math.abs(a2 - a1) * rc
    if len <= 0 then return end
    pieces[#pieces + 1] = {
      kind = "arc", cx = cx, cy = cy, r = rc, a1 = a1, a2 = a2,
      len = len, th = thick, s0 = total,
    }
    total = total + len
  end

  local PI = math.pi

  -- Clockwise from the left edge heading up. Inward normals point toward the
  -- screen centre; on arcs the inward direction is toward the arc centre.
  line(cx0, cy1 - rc, cx0, cy0 + rc, 1, 0, th.left)
  arc(cx0 + rc, cy0 + rc, PI, 1.5 * PI, (th.left + th.top) * 0.5)
  line(cx0 + rc, cy0, cx1 - rc, cy0, 0, 1, th.top)
  arc(cx1 - rc, cy0 + rc, 1.5 * PI, 2 * PI, (th.top + th.right) * 0.5)
  line(cx1, cy0 + rc, cx1, cy1 - rc, -1, 0, th.right)
  arc(cx1 - rc, cy1 - rc, 0, 0.5 * PI, (th.right + th.bottom) * 0.5)
  line(cx1 - rc, cy1, cx0 + rc, cy1, 0, -1, th.bottom)
  arc(cx0 + rc, cy1 - rc, 0.5 * PI, PI, (th.bottom + th.left) * 0.5)

  local ring = { pieces = pieces, total = total, th = th }

  function ring.at(s, t)
    t = t or 0
    s = s % ring.total
    if s < 0 then s = s + ring.total end

    for i = 1, #pieces do
      local p = pieces[i]
      if s < p.s0 + p.len or i == #pieces then
        local u = s - p.s0
        if p.kind == "line" then
          local x = p.x1 + p.dx * u + p.nx * (t * p.th)
          local y = p.y1 + p.dy * u + p.ny * (t * p.th)
          return x + ox, y + oy, p.th
        else
          local a = p.a1 + (p.a2 - p.a1) * (u / p.len)
          local px = p.cx + math.cos(a) * p.r
          local py = p.cy + math.sin(a) * p.r
          -- Inward normal on an arc points back at the centre.
          local x = px - math.cos(a) * (t * p.th)
          local y = py - math.sin(a) * (t * p.th)
          return x + ox, y + oy, p.th
        end
      end
    end
  end

  function ring.thickAt(s)
    local _, _, t = ring.at(s, 0)
    return t
  end

  -- Largest safe |t| at this point. Corners are tighter, and a straight run
  -- tapers to the corner value within one band thickness of each end so a
  -- shape sitting just before a corner cannot reach into the window either.
  function ring.limitAt(s)
    s = s % ring.total
    if s < 0 then s = s + ring.total end
    for i = 1, #pieces do
      local p = pieces[i]
      if s < p.s0 + p.len or i == #pieces then
        if p.kind == "arc" then return ARC_LIMIT end
        local u = s - p.s0
        local edge = math.min(u, p.len - u)
        if edge < p.th then
          return ARC_LIMIT + (STRAIGHT_LIMIT - ARC_LIMIT) * (edge / p.th)
        end
        return STRAIGHT_LIMIT
      end
    end
    return ARC_LIMIT
  end

  return ring
end

--------------------------------------------------------------------
-- Drawing helpers
--------------------------------------------------------------------

local function addCircle(els, x, y, r, fill, stroke, sw)
  els[#els + 1] = {
    type = "circle", center = { x = x, y = y }, radius = r,
    action = (fill and stroke) and "strokeAndFill" or (fill and "fill" or "stroke"),
    fillColor = fill, strokeColor = stroke, strokeWidth = sw or 2,
  }
end

local function addPoly(els, pts, fill, stroke, sw, closed)
  els[#els + 1] = {
    type = "segments", coordinates = pts, closed = closed ~= false,
    action = (fill and stroke) and "strokeAndFill" or (fill and "fill" or "stroke"),
    fillColor = fill, strokeColor = stroke, strokeWidth = sw or 2,
  }
end

--------------------------------------------------------------------
-- Motifs
-- Each picks its size, then a lateral position that fits that size.
--------------------------------------------------------------------

local M = {}

function M.disc(els, ring, r, s)
  local frac = fitFrac(r, 0.20, 0.45, ring, s)
  local t = safeT(r, frac + 0.02, ring, s)
  local x, y, th = ring.at(s, t)
  -- Often semi-transparent, so overlapping discs layer and mix their colour
  -- rather than simply occluding -- the layered look of the tile version.
  local alpha = ({ 1, 1, 0.82, 0.66 })[r.int(1, 4)]
  addCircle(els, x, y, th * frac, col(r.pick(PALETTE), alpha),
    r.chance(0.3) and col(BLACK) or nil, th * 0.04)
end

-- Nested rings. Held to a small share of the composition; a row of bullseyes
-- reads as repetition rather than variety.
function M.concentric(els, ring, r, s)
  local frac = fitFrac(r, 0.24, 0.45, ring, s)
  local t = safeT(r, frac, ring, s)
  local x, y, th = ring.at(s, t)
  local n = r.int(2, 4)
  for i = 0, n - 1 do
    addCircle(els, x, y, th * frac * (1 - i / n), col(r.pick(PALETTE)))
  end
end

function M.ring(els, ring, r, s)
  local sw = r.range(0.03, 0.06)
  -- The stroke straddles the radius, so reserve half of it inside the limit.
  local frac = math.min(fitFrac(r, 0.22, 0.42, ring, s), ring.limitAt(s) - sw * 0.5)
  local t = safeT(r, frac + sw * 0.5, ring, s)
  local x, y, th = ring.at(s, t)
  addCircle(els, x, y, th * frac, nil,
    col(r.chance(0.5) and BLACK or r.pick(PALETTE)), th * sw)
end

function M.triangle(els, ring, r, s)
  local frac = fitFrac(r, 0.22, 0.45, ring, s)
  local t = safeT(r, frac + 0.025, ring, s)
  local x, y, th = ring.at(s, t)
  local rad = th * frac
  local a0 = r.range(0, math.pi * 2)
  local pts = {}
  for i = 0, 2 do
    local a = a0 + i * 2 * math.pi / 3
    pts[#pts + 1] = { x = x + math.cos(a) * rad, y = y + math.sin(a) * rad }
  end
  if r.chance(0.72) then
    addPoly(els, pts, col(r.pick(r.chance(0.4) and PRIMARIES or PALETTE)))
  else
    addPoly(els, pts, nil, col(BLACK), th * 0.045)
  end
end

function M.halfmoon(els, ring, r, s)
  local frac = fitFrac(r, 0.26, 0.45, ring, s)
  local t = safeT(r, frac, ring, s)
  local x, y, th = ring.at(s, t)
  local rad = th * frac
  local a0 = r.range(0, math.pi * 2)
  local pts = {}
  for i = 0, 20 do
    local a = a0 + math.pi * (i / 20)
    pts[#pts + 1] = { x = x + math.cos(a) * rad, y = y + math.sin(a) * rad }
  end
  addPoly(els, pts, col(r.pick(PALETTE)))
end

--------------------------------------------------------------------
-- Calligraphic marks
--
-- Short gestures drawn in LOCAL coordinates around a point, rather than
-- tracked along the ring. A mark that travels far enough to bend around a
-- corner reads as clutter or as window-manager chrome, not as drawing --
-- the complexity belongs inside the mark, not in the distance it covers.
-- All of these stay well inside one band-length, so they never meet a corner.
--------------------------------------------------------------------

-- Rotate a local (px, py) offset into place around (x, y).
local function place(x, y, px, py, ang)
  local c, sn = math.cos(ang), math.sin(ang)
  return { x = x + px * c - py * sn, y = y + px * sn + py * c }
end

-- Volute / coil.
function M.spiral(els, ring, r, s)
  local frac = fitFrac(r, 0.18, 0.40, ring, s)
  local t = safeT(r, frac, ring, s)
  local x, y, th = ring.at(s, t)
  local R, turns = th * frac, r.range(1.4, 3.0)
  local a0 = r.range(0, math.pi * 2)
  local pts = {}
  for i = 0, 44 do
    local u = i / 44
    local a = a0 + u * turns * math.pi * 2
    local rr = R * (0.10 + 0.90 * u)
    pts[#pts + 1] = { x = x + math.cos(a) * rr, y = y + math.sin(a) * rr }
  end
  addPoly(els, pts, nil, col(r.chance(0.6) and BLACK or r.pick(PALETTE)),
    th * r.range(0.025, 0.05), false)
end

-- S-curve whip: curvature reverses along its length.
function M.squiggle(els, ring, r, s)
  local frac = fitFrac(r, 0.18, 0.40, ring, s)
  local t = safeT(r, frac, ring, s)
  local x, y, th = ring.at(s, t)
  -- Scaled so the diagonal extent still fits inside `frac`.
  local R = th * frac / 1.25
  local amp = R * r.range(0.35, 0.75)
  local wig = r.range(1.0, 2.2)
  local phase = r.range(0, math.pi * 2)
  local ang = r.range(0, math.pi * 2)
  local pts = {}
  for i = 0, 36 do
    local u = i / 36
    pts[#pts + 1] = place(x, y, (u - 0.5) * 2 * R,
      math.sin(phase + u * wig * math.pi * 2) * amp, ang)
  end
  addPoly(els, pts, nil, col(r.chance(0.7) and BLACK or r.pick(PALETTE)),
    th * r.range(0.025, 0.055), false)
end

-- Hook: an arc that curls back on itself, often with a terminal dot.
function M.hook(els, ring, r, s)
  local frac = fitFrac(r, 0.16, 0.36, ring, s)
  local t = safeT(r, frac, ring, s)
  local x, y, th = ring.at(s, t)
  local R = th * frac
  local a0 = r.range(0, math.pi * 2)
  local sweep = r.range(2.2, 4.6)
  local c = r.chance(0.65) and BLACK or r.pick(PALETTE)
  local pts = {}
  for i = 0, 30 do
    local u = i / 30
    local a = a0 + sweep * u
    local rr = R * (1 - 0.55 * u * u) -- tightens as it curls
    pts[#pts + 1] = { x = x + math.cos(a) * rr, y = y + math.sin(a) * rr }
  end
  addPoly(els, pts, nil, col(c), th * r.range(0.025, 0.05), false)
  if r.chance(0.5) then
    local e = pts[#pts]
    addCircle(els, e.x, e.y, th * r.range(0.03, 0.055), col(c))
  end
end

-- Nested arcs -- the fan recurring through Composition VIII.
function M.fan(els, ring, r, s)
  local maxFrac = fitFrac(r, 0.28, 0.45, ring, s)
  local t = safeT(r, maxFrac, ring, s)
  local x, y, th = ring.at(s, t)
  local a1 = r.range(0, math.pi * 2)
  local sweep = r.range(0.8, 2.4)
  local c = r.chance(0.5) and BLACK or r.pick(PALETTE)
  local n = r.int(3, 6)
  for k = 1, n do
    local rad = th * maxFrac * (k / n)
    local pts = {}
    for i = 0, 18 do
      local a = a1 + sweep * (i / 18)
      pts[#pts + 1] = { x = x + math.cos(a) * rad, y = y + math.sin(a) * rad }
    end
    addPoly(els, pts, nil, col(c), th * r.range(0.02, 0.04), false)
  end
end

function M.rays(els, ring, r, s)
  local L = fitFrac(r, 0.26, 0.44, ring, s)
  local t = safeT(r, L, ring, s)
  local x, y, th = ring.at(s, t)
  local n = r.int(4, 9)
  local base = r.range(0, math.pi * 2)
  local spread = r.range(0.6, 2.4)
  local c = r.chance(0.6) and BLACK or r.pick(PALETTE)
  for i = 0, n - 1 do
    local a = base + (i - n / 2) * spread / n
    addPoly(els, { { x = x, y = y },
      { x = x + math.cos(a) * L * th, y = y + math.sin(a) * L * th } },
      nil, col(c), th * r.range(0.02, 0.045), false)
  end
end

function M.checker(els, ring, r, s)
  local n = r.int(3, 5)
  local th0 = ring.thickAt(s)
  -- The grid spans cellFrac * n across the band, so the cell size -- not just
  -- the position -- has to respect the limit here.
  local cellFrac = math.min(r.range(0.13, 0.19), 2 * ring.limitAt(s) / n)
  local t0 = safeT(r, cellFrac * n * 0.5, ring, s)
  local a = r.pick(PALETTE)
  local cell = th0 * cellFrac
  for i = 0, n - 1 do
    for j = 0, n - 1 do
      if (i + j) % 2 == 0 then
        local t = t0 + (j - n * 0.5) * cellFrac
        local x1, y1 = ring.at(s + i * cell, t)
        local x2, y2 = ring.at(s + (i + 1) * cell, t)
        local x3, y3 = ring.at(s + (i + 1) * cell, t + cellFrac)
        local x4, y4 = ring.at(s + i * cell, t + cellFrac)
        addPoly(els, { { x = x1, y = y1 }, { x = x2, y = y2 },
          { x = x3, y = y3 }, { x = x4, y = y4 } }, col(a))
      end
    end
  end
end

-- Soft colour wash, faked with stacked translucent rings. This is what gives
-- the tile version its warmth; a flat pale ground reads austere next to it.
-- Drawn first, so everything else sits on top of the glow.
function M.halo(els, ring, r, s)
  local frac = fitFrac(r, 0.30, 0.46, ring, s)
  local t = safeT(r, frac, ring, s)
  local x, y, th = ring.at(s, t)
  local tint = r.pick(PALETTE)
  local steps = 8
  for i = steps, 1, -1 do
    addCircle(els, x, y, th * frac * (i / steps), col(tint, 0.055))
  end
end

--------------------------------------------------------------------
-- Long forms -- what makes the frame read as one composition
--------------------------------------------------------------------

-- The dynamic black line: a long wave riding the band, bending round corners.
function M.flowWave(els, ring, r, s0, len)
  local sw = r.range(0.04, 0.10)
  -- Waves run through corners, so they are held to the corner limit.
  local amp = r.range(0.10, ARC_LIMIT - sw * 0.5 - 0.02)
  local freq = r.range(1.5, 4.0)
  local phase = r.range(0, math.pi * 2)
  local steps = math.max(24, math.floor(len / 6))
  local pts = {}
  for i = 0, steps do
    local u = i / steps
    local x, y = ring.at(s0 + u * len, amp * math.sin(phase + u * freq * math.pi * 2))
    pts[#pts + 1] = { x = x, y = y }
  end
  addPoly(els, pts, nil, col(r.chance(0.7) and BLACK or r.pick(PALETTE)),
    ring.thickAt(s0) * sw, false)
end

-- A colour band running with the ring for a stretch.
function M.ribbon(els, ring, r, s0, len)
  local sw = r.range(0.16, 0.44)
  local t = safeT(r, sw * 0.5)
  local steps = math.max(16, math.floor(len / 10))
  local pts = {}
  for i = 0, steps do
    local x, y = ring.at(s0 + (i / steps) * len, t)
    pts[#pts + 1] = { x = x, y = y }
  end
  addPoly(els, pts, nil, col(r.pick(PALETTE), r.range(0.55, 0.95)),
    ring.thickAt(s0) * sw, false)
end

-- Dots drifting along the band.
function M.dotTrail(els, ring, r, s0, len)
  local n = r.int(5, 13)
  local rad = r.range(0.05, 0.12)
  local t0, t1 = safeT(r, rad), safeT(r, rad)
  local c = r.pick(PALETTE)
  for i = 0, n - 1 do
    local u = i / math.max(1, n - 1)
    local x, y, th = ring.at(s0 + u * len, t0 + (t1 - t0) * u)
    addCircle(els, x, y, th * rad, col(r.chance(0.25) and BLACK or c))
  end
end

-- Short bars laid across the band.
function M.barsAcross(els, ring, r, s0)
  local n = r.int(3, 7)
  local gap = ring.thickAt(s0) * r.range(0.12, 0.3)
  for i = 0, n - 1 do
    local s = s0 + i * gap
    -- Pull the ends in by half the stroke, so a round cap cannot poke past
    -- the limit at either edge of the band.
    local sw = r.range(0.03, 0.08)
    local lim = ring.limitAt(s) - sw * 0.5
    local x1, y1 = ring.at(s, -lim)
    local x2, y2 = ring.at(s, lim)
    addPoly(els, { { x = x1, y = y1 }, { x = x2, y = y2 } }, nil,
      col(r.chance(0.5) and BLACK or r.pick(PALETTE)),
      ring.thickAt(s) * sw, false)
  end
end

--------------------------------------------------------------------
-- Composition
--------------------------------------------------------------------

-- Point motifs, weighted for how the band reads at ~60pt.
--
-- Concentric circles carry the highest weight deliberately. An earlier pass
-- suppressed them (0.7) on the theory that a row of bullseyes reads as
-- repetition. They are kept prominent: they are the single most
-- characteristic Kandinsky form (Several Circles, 1926). Do not quietly tune
-- this back down.
local POINT = {
  { M.concentric, 2.4 }, { M.disc, 1.6 }, { M.triangle, 1.2 },
  { M.ring, 1.1 }, { M.fan, 1.1 }, { M.rays, 0.7 },
  { M.checker, 0.7 }, { M.halfmoon, 1.0 },
  -- Calligraphic marks, carrying the line work that the long ribbons used to.
  { M.squiggle, 1.5 }, { M.spiral, 1.2 }, { M.hook, 1.2 },
}

local function weightedPick(r, list)
  local total = 0
  for _, e in ipairs(list) do total = total + e[2] end
  local x = r.next() * total
  for _, e in ipairs(list) do
    x = x - e[2]
    if x <= 0 then return e[1] end
  end
  return list[#list][1]
end

return function(ctx)
  local ring = buildRing(ctx.W, ctx.H, ctx.ix, ctx.iy, ctx.iw, ctx.ih, ctx.ox, ctx.oy)
  local r = newRng(ctx.seed or 7)
  local els = {}
  local P = ring.total

  -- Colour washes underneath everything, for warmth.
  for _ = 1, 7 do
    M.halo(els, ring, r, r.range(0, P))
  end

  -- A couple of SHORT colour passages, well under one edge each. The long
  -- ribbons and waves that used to run here are gone: a form dragged around
  -- a corner reads as clutter or as window chrome rather than as drawing,
  -- and adds distance rather than interest. The line work now lives in the
  -- calligraphic marks (squiggle / spiral / hook) instead.
  for _ = 1, 3 do
    M.ribbon(els, ring, r, r.range(0, P), P * r.range(0.02, 0.06))
  end
  for _ = 1, 4 do
    M.flowWave(els, ring, r, r.range(0, P), P * r.range(0.02, 0.055))
  end
  for _ = 1, 6 do
    M.dotTrail(els, ring, r, r.range(0, P), P * r.range(0.015, 0.05))
  end

  -- Point motifs spaced round the perimeter with jitter, so they cluster and
  -- thin out rather than marching at even intervals. Roughly one per band
  -- thickness of travel, which reads as a busy frieze rather than scattered
  -- marks on empty ground.
  local n = math.max(24, math.floor(P / (ring.thickAt(0) * 1.05)))
  for i = 0, n - 1 do
    local s = (i / n) * P + r.range(-0.5, 0.5) * (P / n)
    weightedPick(r, POINT)(els, ring, r, s)
  end

  for _ = 1, 5 do
    M.barsAcross(els, ring, r, r.range(0, P))
  end

  return els
end
