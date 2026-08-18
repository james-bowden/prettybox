--------------------------------------------------------------------
-- twombly -- the blackboard paintings, 1966-1971.
--
-- WHY THIS BODY OF WORK AND NOT ANOTHER.
--
-- Twombly has three obvious candidates and only one of them is a frame.
--
--   * The scratched, pencil-and-crayon paintings on off-white house paint
--     (Olympia, Leda) are the signature Twombly, but their subject is a
--     LARGE PALE FIELD with incident scattered thinly across it. Take away
--     the field and you have taken away the picture; a 60pt strip cannot
--     hold one. It would come out as a border of doodles.
--   * The late red loops (Bacchus, 2005) are single enormous gestures three
--     metres across. One of them does not fit in the band even once, and
--     shrinking it to fit turns a full-arm sweep into a squiggle.
--   * The BLACKBOARDS are built out of long thin horizontal registers of
--     repeated cursive loops, drawn left to right, stacked in rows, running
--     off both edges of the canvas. That is already the shape of the
--     problem. A window frame is four long thin strips, and this is a
--     painting made of long thin strips.
--
-- So: the blackboards. And they gain something here that they do not have on
-- a stretcher, because the register is a closed loop -- the writing leaves
-- the top edge, turns the corner, and comes back along the bottom. The hand
-- never lifts and the line never terminates. See CONTAINMENT below for what
-- that costs.
--
-- WHAT THE PAINTINGS ACTUALLY ARE, and what each part of this file is for:
--
--   1. A GREY GROUND, ROLLED UNEVENLY. Oil-based house paint over canvas,
--      not a flat fill: it is lighter where the roller ran dry and darker
--      where it pooled, with brush drags visible along the horizontal.
--      -> the blot loop in layer 1, and `drag`
--   2. CURSIVE LOOP CHAINS. A continuous line that circles as it advances,
--      leaning forward, the loops overlapping heavily. Not a spiral, not a
--      sine wave -- a trochoid, the shape a pen makes writing a row of
--      cursive `l`s at speed.  -> `loopST`
--   3. THE LINE IS WAX CRAYON, NOT INK. It varies in width, skips on the
--      tooth of the paint, and is gone over three or four times, so it
--      thickens where the hand hesitated and frays where it did not.
--      -> `chalk`
--   4. ERASURE IS HALF THE PICTURE. Whole passages are rubbed out with a rag
--      and written over. What is left is a grey haze with the ghost of the
--      old writing still in it. Without this the loops read as clip art.
--      -> `smear`, and the layer order at the bottom of the file
--   5. DRIPS. The crayon is worked wet in places and runs downward. Down is
--      a SCREEN direction, not a ring direction, so a drip on the top edge
--      runs inward and one on the bottom edge runs outward, and the two look
--      nothing alike.  -> `drip`, `ring.frame`
--   6. NOTATION. Small quick marks in the gaps between passages of writing:
--      ticks, crosses, arrows, boxed fragments, hatching. Asemic -- it looks
--      like handwriting and says nothing. Deliberately not legible numerals:
--      real digits in a window frame read as a debug overlay.
--      -> `GLYPHS`, `notate`
--   7. DENSITY IS UNEVEN. Dense overwritten passages, then bare slate.
--
-- 178-462 canvas elements, measured across six geometries (sweep.py reports
-- the range). Point count, by contrast, is free -- hs.canvas charges per
-- element, not per vertex (CLAUDE.md) -- so every path here is sampled at
-- about 3pt, which is what makes containment cheap to guarantee. See BUDGET
-- in the composition below, and NOTES.md for what the elements are spent on.
--
-- Placement is in ring coordinates (s, t):
--   s  distance along the band's centre line, wrapping at the perimeter
--   t  position across the band, -0.5 outer edge .. +0.5 inner edge
-- The centre line is a rounded rectangle, so writing bends around corners.
--
-- CONTAINMENT. hs.canvas cannot clip to the outside of a shape, so nothing
-- trims overspill: anything crossing t = +0.5 draws on top of a window.
-- Overspill outward, past t = -0.5, is harmless -- it falls off the panel or
-- behind the menu bar -- so the rule is one-sided.
--
-- This theme funnels EVERY path through one function, `stPoly`. It takes a
-- list of (s, t) pairs, subdivides between them so no chord spans more than
-- a few points of s, and clamps each sample against ring.limitAt. Nothing
-- else in this file emits a `segments` element. That matters more here than
-- in the Kandinsky themes because a loop chain is a single path hundreds of
-- points long that crosses corners: the chord-through-the-corner bug
-- described in CLAUDE.md is not a corner case for this composition, it is
-- the default case. Circles go through `soft`, which caps radius and centre
-- the same way. sweep.py in this folder measures the result.
--
-- Returns f(ctx) -> { canvas elements }.
--------------------------------------------------------------------

-- The ground. MUST match `fill` in theme.lua: erasure works by painting this
-- colour back over the writing, and a mismatch shows up as a grey patch
-- floating on the slate rather than as a wiped passage.
local GROUND = { 0.204, 0.220, 0.231 }

-- Four tonal readings of the same picture. The ground is fixed by theme.lua,
-- so a scheme varies the hand rather than the surface: how warm the crayon
-- is, how much writing there is, how much of it has been rubbed out again.
--
-- `chalk` is never white. Twombly's crayon on grey reads as a dirty cream --
-- pure white would sit on top of the frame as a highlight instead of in it
-- as pigment. `thin` is the same crayon barely touching the surface, which
-- goes grey rather than pale, and is used for underwriting and ghosts.
local SCHEMES = {
  {
    name = "new-york",           -- Untitled (New York City), 1968
    chalk = { 0.878, 0.871, 0.843 },
    thin  = { 0.639, 0.671, 0.690 },
    tone  = { 0.263, 0.298, 0.325 },   -- cool, blue-grey tonal field
    density = 1.00, erase = 0.9, drip = 0.7, notation = 1.0,
  },
  {
    name = "roma",               -- the 1970 Rome blackboards: greener, drier
    chalk = { 0.882, 0.859, 0.784 },
    thin  = { 0.616, 0.647, 0.596 },
    tone  = { 0.243, 0.271, 0.231 },
    density = 0.85, erase = 1.3, drip = 0.4, notation = 1.1,
  },
  {
    name = "nini",               -- Nini's Painting, 1971: softer, more wiped
    chalk = { 0.902, 0.898, 0.882 },
    thin  = { 0.694, 0.714, 0.729 },
    tone  = { 0.298, 0.314, 0.325 },
    density = 0.70, erase = 1.7, drip = 0.3, notation = 0.8,
  },
  {
    name = "bolsena",            -- 1969: sparse, more notation than writing
    chalk = { 0.855, 0.843, 0.804 },
    thin  = { 0.596, 0.620, 0.635 },
    tone  = { 0.227, 0.239, 0.267 },
    density = 0.52, erase = 0.7, drip = 0.5, notation = 2.0,
  },
}

--------------------------------------------------------------------
-- Limits
--------------------------------------------------------------------

-- How far across the band anything may reach INWARD, as a fraction of band
-- thickness from the centre line. Straight runs allow more than corners: on a
-- corner the band bends, so a point pushed inward along the arc normal closes
-- on the window's rounded corner faster than a flat offset suggests. These
-- are the values the Kandinsky themes arrived at by measurement (~4.7pt of
-- overshoot at t = 0.46 on a corner) and there is no reason for this theme to
-- rediscover them.
local STRAIGHT_LIMIT = 0.46
local ARC_LIMIT = 0.34

-- How far OUTWARD anything may go. Past t = -0.5 the panel edge crops the
-- form, and that cropping is wanted: Twombly's registers run off the canvas
-- rather than stopping politely inside it. Nothing is at risk out here, so
-- this is a composition choice and not a safety limit -- but it is bounded
-- anyway, so a runaway coordinate cannot land somewhere absurd.
local OUT_CLAMP = -0.95

local function col(c, a)
  return { red = c[1], green = c[2], blue = c[3], alpha = a or 1 }
end

local function mix(a, b, f)
  return { a[1] + (b[1] - a[1]) * f,
           a[2] + (b[2] - a[2]) * f,
           a[3] + (b[3] - a[3]) * f }
end

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi end
  return v
end

--------------------------------------------------------------------
-- Randomness
--------------------------------------------------------------------

-- Small deterministic PRNG (Lehmer), so a seed always yields the same
-- composition and a reload does not reshuffle the frame.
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
  function r.sign() return r.next() < 0.5 and -1 or 1 end
  -- Warm up. A Lehmer generator's first output for the small seeds a
  -- theme.lua actually uses is a number very close to zero, so without this
  -- every seed picks scheme 1 and starts in the same place.
  for _ = 1, 12 do r.next() end
  return r
end

-- Smooth wrapping value noise on [0,1). This is the hand: everything in this
-- file that should not be mechanically regular -- loop height, register sag,
-- crayon wander, the width of a drag -- is a constant multiplied by one of
-- these. `n` is the number of control points, so a small n is a slow drift
-- and a large n is a tremor.
local function makeNoise(r, n)
  n = math.max(2, math.floor(n))
  local v = {}
  for i = 0, n - 1 do v[i] = r.range(-1, 1) end
  return function(u)
    u = u % 1
    if u < 0 then u = u + 1 end
    local x = u * n
    local i = math.floor(x)
    local f = x - i
    f = f * f * (3 - 2 * f)
    local a, b = v[i % n], v[(i + 1) % n]
    return a + (b - a) * f
  end
end

--------------------------------------------------------------------
-- Ring path
--
-- The band's centre line as a rounded rectangle, parameterised by arc length.
-- W/H and the inner rect are measured in the tiling area; ox/oy shift the
-- result into canvas coordinates, which span the whole panel including the
-- strip under the menu bar.
--------------------------------------------------------------------

local function buildRing(W, H, ix, iy, iw, ih, ox, oy)
  ox, oy = ox or 0, oy or 0
  local th = {
    top = iy, left = ix,
    right = W - (ix + iw), bottom = H - (iy + ih),
  }

  local cx0, cx1 = ix * 0.5, (ix + iw + W) * 0.5
  local cy0, cy1 = iy * 0.5, (iy + ih + H) * 0.5

  -- Corner radius of the centre line, capped so the path can never fold back
  -- on itself on a narrow band.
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

  local minTh = math.huge
  for _, p in ipairs(pieces) do
    if p.th < minTh then minTh = p.th end
  end

  local ring = { pieces = pieces, total = total, th = th, minTh = minTh }

  local function pieceAt(s)
    s = s % total
    if s < 0 then s = s + total end
    for i = 1, #pieces do
      local p = pieces[i]
      if s < p.s0 + p.len or i == #pieces then return p, s - p.s0 end
    end
  end
  ring.pieceAt = pieceAt

  function ring.at(s, t)
    t = t or 0
    local p, u = pieceAt(s)
    if p.kind == "line" then
      return p.x1 + p.dx * u + p.nx * (t * p.th) + ox,
             p.y1 + p.dy * u + p.ny * (t * p.th) + oy,
             p.th
    end
    local a = p.a1 + (p.a2 - p.a1) * (u / p.len)
    local ca, sa = math.cos(a), math.sin(a)
    -- Inward normal on an arc points back at the centre.
    return p.cx + ca * p.r - ca * (t * p.th) + ox,
           p.cy + sa * p.r - sa * (t * p.th) + oy,
           p.th
  end

  function ring.thickAt(s)
    local p = pieceAt(s)
    return p.th
  end

  -- Unit tangent (in the direction of increasing s), unit inward normal, and
  -- band thickness. Used to convert a SCREEN direction into a ring direction,
  -- which is the only way to draw something that obeys gravity -- see `drip`.
  function ring.frame(s)
    local p, u = pieceAt(s)
    if p.kind == "line" then
      return p.dx, p.dy, p.nx, p.ny, p.th
    end
    local a = p.a1 + (p.a2 - p.a1) * (u / p.len)
    local ca, sa = math.cos(a), math.sin(a)
    local sgn = (p.a2 >= p.a1) and 1 or -1
    return -sa * sgn, ca * sgn, -ca, -sa, p.th
  end

  -- Largest safe |t| at this point. Corners are tighter, and a straight run
  -- tapers to the corner value within one band thickness of each end, so a
  -- shape sitting just before a corner cannot reach into the window either.
  function ring.limitAt(s)
    local p, u = pieceAt(s)
    if p.kind == "arc" then return ARC_LIMIT end
    local edge = math.min(u, p.len - u)
    if edge < p.th then
      return ARC_LIMIT + (STRAIGHT_LIMIT - ARC_LIMIT) * (edge / p.th)
    end
    return STRAIGHT_LIMIT
  end

  -- Tightest inward limit anywhere in [s - half, s + half]. A form occupies a
  -- stretch of s, not a point, so it has to respect the worst limit under it:
  -- otherwise a run of writing sitting on the last straight before a corner
  -- reaches into the window with its leading loops.
  function ring.limitSpan(s, half)
    local L = ring.limitAt(s)
    if half and half > 0 then
      local n = math.max(4, math.min(48, math.ceil(half / 8)))
      for i = -n, n do
        if i ~= 0 then
          local v = ring.limitAt(s + half * i / n)
          if v < L then L = v end
        end
      end
    end
    return L
  end

  return ring
end

--------------------------------------------------------------------
-- Containment
--
-- THE SINGLE CHOKEPOINT. Every `segments` element in this file is built by
-- stPoly, and every circle by `soft`. If you add a motif, add it here too --
-- do not build coordinates by hand.
--------------------------------------------------------------------

-- Turn a list of (s, t) pairs into canvas points.
--
-- Two jobs, and both of them are load-bearing:
--
--   SUBDIVIDE. A straight line drawn between two ring points that straddle a
--   corner is a CHORD, and the chord cuts diagonally through the window --
--   tens of points deep, even though both of its endpoints sit safely inside
--   the band. `maxStep` bounds the chord length in s; at 3pt on a corner
--   radius of ~54pt the sagitta is under a fortieth of a point.
--
--   CLAMP. Each sample is capped at ring.limitAt minus room for half the
--   stroke width, which is passed in points because that is the unit a
--   strokeWidth is in, and converted to a t fraction against the local band
--   thickness -- the top and side bands are not necessarily the same width.
local function stPoly(ring, st, pxMargin, maxStep)
  maxStep = maxStep or 3.0
  local pts = {}
  local function put(s, t)
    local th = ring.thickAt(s)
    local room = ring.limitAt(s) - (pxMargin or 0) / math.max(th, 1)
    if t > room then t = room elseif t < OUT_CLAMP then t = OUT_CLAMP end
    local x, y = ring.at(s, t)
    pts[#pts + 1] = { x = x, y = y }
  end
  for i = 1, #st do
    if i > 1 then
      local a, b = st[i - 1], st[i]
      local n = math.min(60, math.ceil(math.abs(b.s - a.s) / maxStep))
      for k = 1, n - 1 do
        local u = k / n
        put(a.s + (b.s - a.s) * u, a.t + (b.t - a.t) * u)
      end
    end
    put(st[i].s, st[i].t)
  end
  return pts
end

--------------------------------------------------------------------
-- Drawing helpers
--------------------------------------------------------------------

local function addLine(els, pts, colour, sw, dash)
  if #pts < 2 then return end
  els[#els + 1] = {
    type = "segments", coordinates = pts, closed = false,
    action = "stroke", strokeColor = colour, strokeWidth = sw,
    strokeCapStyle = "round", strokeJoinStyle = "round",
    strokeDashPattern = dash,
  }
end

local function addFillPoly(els, pts, colour)
  if #pts < 3 then return end
  els[#els + 1] = {
    type = "segments", coordinates = pts, closed = true,
    action = "fill", fillColor = colour,
  }
end

-- A soft radial blot, capped so it cannot reach a window.
--
-- On this ground a gradient is back in play. The Kandinsky themes had to
-- throw haloes out when they moved to paper, because a glow is light leaking
-- into dark and on white there is nothing for it to leak into. Here the
-- ground is dark again, so a soft light blot reads as loose pigment and a
-- soft dark one reads as shadow in the paint. Everything smoky in this file
-- -- chalk dust, rag marks, wipe-backs, the unevenness of the ground -- is
-- built out of these.
--
-- `frac` is the radius as a fraction of band thickness.
-- SIZE FIRST, THEN POSITION, AND DO NOT TOUCH THE SIZE AGAIN. The first
-- version of this function clamped t inward against the limit and then
-- clamped it outward against a floor, in that order -- so the second clamp
-- quietly undid the first and pushed an oversized blot back over the window.
-- The sweep measured 21.8pt of intrusion on a 90pt band, and it scaled with
-- band thickness, which is the signature of a t-fraction that was never
-- really bounded. Two clamps in the wrong order is all it takes.
local function soft(els, ring, s, t, frac, tint, alpha)
  local th = ring.thickAt(s)

  -- How far out the CENTRE of a blot may sit. Generous -- a blot hanging off
  -- the panel is just a soft edge -- but bounded, so a blot can never be
  -- sized on the assumption of room that is not there.
  local OUT_SOFT = -1.10

  -- Size. Probe at the requested radius, then re-probe at the radius actually
  -- granted, which is never larger and so may allow a little more.
  local f = math.min(frac, ring.limitSpan(s, th * frac) - OUT_SOFT)
  if f <= 0.02 then return end
  local lim = ring.limitSpan(s, th * f)
  f = math.min(f, lim - OUT_SOFT)
  if f <= 0.02 then return end

  -- Position, within what the chosen size leaves.
  local hi = lim - f
  local lo = OUT_SOFT
  if lo > hi then lo = hi end
  t = clamp(t, lo, hi)

  local x, y = ring.at(s, t)
  els[#els + 1] = {
    type = "circle", center = { x = x, y = y }, radius = th * f,
    action = "fill",
    -- Flat fallback at a fraction of the strength, in case the gradient is
    -- unavailable: a blot must degrade to a faint tint, never to a disc.
    fillColor = col(tint, alpha * 0.25),
    fillGradient = "radial",
    fillGradientCenter = { x = 0, y = 0 },
    fillGradientColors = { col(tint, alpha), col(tint, alpha * 0.45), col(tint, 0) },
  }
end

-- A run of overlapping blots along the band: a rag wiped across the surface.
-- One element per blot, so keep `n` small. This is how both erasure (tint =
-- GROUND) and chalk haze (tint = chalk) are made -- the same gesture, and on
-- a blackboard they are physically the same gesture.
local function smear(els, ring, r, s0, s1, t, frac, tint, alpha, n)
  -- Blots overlap generously, so a rag mark needs few of them -- and it needs
  -- to stay few, because a blot is a canvas element like any other and the
  -- smears were quietly taking half the frame's whole budget.
  n = n or math.max(2, math.floor(math.abs(s1 - s0) / (ring.thickAt(s0) * frac * 1.5)))
  n = math.min(n, 6)
  for i = 0, n do
    local u = n > 0 and i / n or 0
    -- Taper the ends, or the smear stops with two visible round bites out of
    -- it. A rag mark fades out; it does not end.
    local fade = math.min(1, math.sin(math.pi * clamp(u, 0, 1)) * 1.8)
    soft(els, ring, s0 + (s1 - s0) * u,
      t + r.range(-0.05, 0.05), frac * r.range(0.75, 1.25),
      tint, alpha * fade)
  end
end

-- THE RAG. Two smears, and the second one is the point.
--
-- A wipe made only of ground colour SUBTRACTS: it takes the crayon off and
-- leaves the slate it was drawn on, so a wiped passage comes out looking
-- exactly like a passage that was never written on. That is not what an
-- erased blackboard looks like and it is why several versions of this file
-- had erasure that was technically present and visually absent.
--
-- Rubbing chalk out does not remove it, it spreads it. What is left is
-- LIGHTER than the bare ground -- a milky bloom with the ghost of the writing
-- still in it. So: ground at strength to knock the writing back, then a thin
-- veil of chalk over the same stretch to put the residue back.
local function wipe(els, ring, r, s0, s1, t, frac, alpha, chalkCol)
  smear(els, ring, r, s0, s1, t, frac, GROUND, alpha)
  -- The residue is broader and coarser than the wipe it follows -- fewer,
  -- bigger blots. It is a veil, not a mark, so it does not need resolution,
  -- and blots are the single largest consumer of the element budget here.
  smear(els, ring, r, s0 + (s1 - s0) * r.range(-0.1, 0.1),
    s1 + (s1 - s0) * r.range(-0.1, 0.1), t + r.range(-0.05, 0.05),
    frac * r.range(0.9, 1.3), chalkCol, alpha * r.range(0.20, 0.30), 4)
end

--------------------------------------------------------------------
-- The line
--------------------------------------------------------------------

-- Offset a whole (s, t) path by two slow noise wanders. One pass of the
-- crayon differs from the next by about a third of a point, drifting.
local function wander(st, ns, nt, as, at)
  local out, n = {}, #st
  for i = 1, n do
    local u = (i - 1) / math.max(1, n - 1)
    out[i] = { s = st[i].s + as * ns(u), t = st[i].t + at * nt(u) }
  end
  return out
end

local function slice(st, a, b)
  local n = #st
  local i0 = math.max(1, math.floor(a * n))
  local i1 = math.min(n, math.ceil(b * n))
  local out = {}
  for i = i0, i1 do out[#out + 1] = st[i] end
  return out
end

-- CRAYON.
--
-- A single polyline at one width reads as vector art, and nothing in these
-- paintings is one width. Four devices, drawn bottom to top:
--
--   dust  one very wide, very faint pass under everything -- the halo of
--         loose pigment either side of the stroke.
--   body  two or three passes at the nominal width, each with its own slow
--         wander of a third of a point. Where they coincide the line is
--         dense; where they part it frays. This is also literally what
--         Twombly does: the loops are gone over and over.
--   dry   one dashed pass, so the stroke skips on the tooth of the paint.
--   bite  a short bright pass over part of the run only -- where the crayon
--         was pressed hardest. Kept to a fifth of the run at most, because
--         a uniformly bright line is a neon tube.
--
-- 4-6 elements per run of writing.
local function chalk(els, ring, r, st, o)
  local base = o.colour
  local sw = o.sw
  local a = o.alpha or 1

  if o.dust ~= false then
    local w = sw * r.range(2.6, 4.0)
    addLine(els, stPoly(ring, st, w * 0.5), col(base, a * 0.035), w)
  end

  local passes = o.passes or 3
  for p = 1, passes do
    local ns = makeNoise(r, r.int(3, 7))
    local nt = makeNoise(r, r.int(3, 7))
    -- The first pass is the one the others were traced over, so it sits
    -- where the path actually is; the rest drift off it.
    local k = (p == 1) and 0.35 or 1.0
    local pw = sw * r.range(0.62, 1.15)
    local pa = a * r.range(0.42, 0.78)
    local path = wander(st, ns, nt, 0.9 * k, 0.011 * k)
    addLine(els, stPoly(ring, path, pw * 0.5), col(base, pa), pw)
  end

  if o.dry ~= false and r.chance(0.75) then
    local ns = makeNoise(r, 5)
    local nt = makeNoise(r, 5)
    local pw = sw * r.range(0.5, 0.85)
    local path = wander(st, ns, nt, 1.4, 0.016)
    addLine(els, stPoly(ring, path, pw * 0.5),
      col(base, a * r.range(0.30, 0.55)), pw,
      { r.range(4, 16), r.range(2, 7), r.range(9, 26), r.range(2, 6) })
  end

  if o.bite ~= false and r.chance(0.55) and #st > 24 then
    local w = r.range(0.10, 0.22)
    local a0 = r.range(0, 1 - w)
    local sub = slice(st, a0, a0 + w)
    local pw = sw * r.range(0.9, 1.4)
    addLine(els, stPoly(ring, sub, pw * 0.5), col(base, math.min(1, a * 0.95)), pw)
  end
end

--------------------------------------------------------------------
-- The loop chain
--------------------------------------------------------------------

-- A row of cursive loops in ring space.
--
--   s(A) = advance(A) - R*sin(A)      forward travel, minus the backstroke
--   t(A) = centre(A)  + amp*cos(A)    the rise and fall across the band
--
-- When the backstroke exceeds the advance -- 2*pi*R > P -- the curve crosses
-- itself, and that crossing IS the loop. `over` is the ratio of the two.
--
-- HOW BIG over HAS TO BE, because guessing it wrong is what a first attempt
-- at this looks like. The loop's width, measured between the crossings, is
--
--     2R * (sin(Ac) - Ac/over),  where Ac = acos(1/over) and R = P*over/2pi
--
-- At over = 2.5 that is 0.36 P: the loops are a third the width of the space
-- between them, and the row reads as beads threaded on a wire -- which is
-- what the first version of this file drew, and it looked like clip art. At
-- over = 6 it is 1.44 P and each loop overlaps its neighbours, which is what
-- the paintings actually do. Below about 3.5 it is not this motif.
--
-- This is a trochoid and not a sine wave, and the difference is the whole
-- motif: a sine wave has no crossing, so it reads as a wave border. It is
-- also not a spiral: a spiral goes round a point, this goes round and along.
--
-- Everything else here is the hand. Loop height, advance, the sag of the
-- register and the tremor of the line all come off slow noise, because a
-- trochoid with constant parameters is a machine part.
--
-- THE LOOPS BREATHE WITH THE BAND. Each sample is fitted to the room at ITS
-- OWN s, not to the tightest room anywhere under the run.
--
-- The obvious way round is to take the worst limit over the whole run and
-- size everything to that, and it was tried. A run long enough to be worth
-- drawing usually crosses a corner, the corner limit is much tighter than the
-- straight one, and so almost every run got sized and shoved outward to clear
-- a corner it only spends a tenth of its length in. The result was a frame
-- where the writing hugged the outer edge and left a dead strip of bare slate
-- along the inside of every straight -- exactly the "beads on a wire" look
-- this motif is supposed to avoid.
--
-- Fitting per sample is also better drawing. The row swells where the band is
-- wide and pinches as it comes into a turn, which is what a hand does when
-- the space runs out, and it means a corner reads as a corner rather than as
-- the place the pattern happens to be interrupted.
local function loopST(r, ring, sp)
  local TWO = math.pi * 2
  -- Loop height and advance vary AT THE FREQUENCY OF THE LOOPS, not slower.
  -- With a handful of control points over a run of twenty loops the row
  -- swells and shrinks smoothly, which reads as a spring seen side-on; the
  -- irregularity has to be loop-to-loop before it reads as a hand. The sag of
  -- the register underneath it is the slow one.
  local perLoop = clamp(math.floor(sp.turns * 0.9), 3, 30)
  local nAmp = makeNoise(r, perLoop)
  local nPit = makeNoise(r, perLoop)
  local nSag = makeNoise(r, r.int(2, 5))
  local nJs  = makeNoise(r, r.int(9, 17))
  local nJt  = makeNoise(r, r.int(9, 17))

  local out = {}
  local total = sp.turns * TWO
  local th0 = ring.thickAt(sp.s0)
  local s, ang, guard = sp.s0, 0, 0

  while ang <= total and guard < 9000 do
    guard = guard + 1
    local u = ang / total

    local amp = sp.amp * (1 + sp.ampVar * nAmp(u))
    local P   = sp.pitch * (1 + 0.22 * nPit(u))
    local R   = P * sp.over / TWO
    local tc  = sp.t0 + sp.sag * nSag(u) + sp.drift * (u - 0.5)

    -- Fit to the room here. Both bounds move smoothly with s -- limitAt
    -- tapers linearly into a corner rather than stepping -- so `a` and the
    -- recentred `tc` are continuous and the row narrows without a kink.
    local IN = ring.limitAt(s) - sp.margin
    local OUT = sp.outer
    local a = math.min(amp, (IN - OUT) * 0.5)
    if a < 0.02 then a = 0.02 end
    tc = clamp(tc, OUT + a, IN - a)

    local ph = ang + sp.phase
    local tt = tc + a * math.cos(ph) * sp.dir
    local ss = s - R * math.sin(ph)

    -- Lean. Cursive writing slants, and a slanted loop is the difference
    -- between handwriting and a row of circles. Sheared along the band, so
    -- the lean follows the ring round the corners with everything else.
    ss = ss + sp.shear * (tt - tc) * th0

    -- Tremor, at a much higher frequency than the drifts above.
    ss = ss + sp.trem * th0 * 0.022 * nJs(u * 6 % 1)
    tt = tt + sp.trem * 0.013 * nJt(u * 7 % 1)

    out[#out + 1] = { s = ss, t = tt }

    -- Adaptive step: hold the sample spacing near `step` points of screen
    -- distance whether the pen is racing along the top of a loop or nearly
    -- stationary at its crossing. A fixed angular step gives dense clumps at
    -- the crossings and long chords over the tops.
    local vs = P / TWO + R * math.abs(math.cos(ph))
    local vt = a * math.abs(math.sin(ph)) * th0
    local dA = sp.step / math.max(math.sqrt(vs * vs + vt * vt), 1e-6)
    dA = clamp(dA, 0.012, 0.20)
    ang = ang + dA
    s = s + P / TWO * dA
  end
  return out
end

-- How far past the outer edge of the band the writing may hang. Not a safety
-- limit -- outward overspill is harmless -- but a composition one: a register
-- cropped by the panel edge is right, a register that is mostly off the panel
-- is a bug that looks like a bare frame.
--
-- It was OUT_CLAMP for a while, and that is the mistake worth recording here.
-- OUT_CLAMP is the safety stop, most of a band further out again, and using
-- it as the placement bound let a whole run be put past the panel edge: on
-- the bottom band that is below the screen, so the run was generated,
-- contained, measured, counted -- and invisible. The frame came out half
-- blank while the element count said everything was fine.
-- Also: it has to VARY. Held at one value it applies to all four sides at
-- once, and a frame whose writing is clipped by exactly the same amount all
-- the way round does not read as registers running off the edge, it reads as
-- a frame that has been cropped. Most runs sit inside the band; a minority
-- hang well over. See `run.outer`.
local OUTER = -0.54

-- Choose a run's nominal height and where its centre line sits.
--
-- NOMINAL. loopST refits every sample to the room at its own s, so this only
-- has to be about right; it does not have to be the tightest case, and it
-- must not be, or every long run gets sized to a corner (see loopST).
local function placeRun(r, ring, sp)
  local th = ring.thickAt(sp.s0 + sp.len * 0.5)

  -- Room for the crayon. Only the visible passes need reserving here: the
  -- dust pass is three to five times wider, but it is drawn at about a
  -- twentieth alpha and stPoly gives every pass its own margin anyway, so
  -- letting the dust flatten off against the limit costs nothing visible and
  -- buys several points of band back for the drawing.
  sp.margin = (sp.sw * 1.0) / th
  sp.outer = sp.outer or OUTER

  local span = (STRAIGHT_LIMIT - sp.margin) - sp.outer
  if span <= 0.12 then return nil end

  local amp = math.min(sp.amp, span * 0.5)
  if amp < 0.035 then return nil end

  -- bias 0 puts the row hard against the outer edge, where the panel crops
  -- the tops of the loops; bias 1 puts it as far inboard as it will go.
  -- Slightly biased outward -- writing that runs off the edge is part of what
  -- stops the frame reading as a border pattern.
  local hi = STRAIGHT_LIMIT - sp.margin - amp
  local lo = sp.outer + amp
  if lo > hi then lo = hi end
  local t0 = lo + (hi - lo) * (sp.bias or (r.next() ^ 1.15))

  sp.amp, sp.t0 = amp, t0
  return loopST(r, ring, sp)
end

--------------------------------------------------------------------
-- Drips
--
-- Screen-down is not a ring direction. At any point on the band the local
-- frame gives a tangent and an inward normal; decomposing (0, 1) against them
-- says how a falling drop moves in (s, t). The consequences are what make
-- this worth doing rather than faking:
--
--   top edge     tangent is horizontal, so a drip runs straight INWARD and
--                fetches up against the limit -- a short run that stops.
--   bottom edge  inward is upward, so a drip runs OUTWARD, off the screen.
--   side edges   the tangent is vertical, so a drip runs ALONG the band, and
--                on the left edge s decreases because the ring goes up there.
--
-- All three are correct and all three look different, which is exactly what
-- gravity looks like on a frame.
--------------------------------------------------------------------

local function drip(els, ring, r, s0, t0, lenPx, colour, sw, alpha)
  local st = { { s = s0, t = t0 } }
  local s, t = s0, t0
  local nw = makeNoise(r, r.int(3, 6))
  local h = 3.5
  local steps = math.max(2, math.floor(lenPx / h))
  local stopped = false

  for i = 1, steps do
    local dx, dy, nx, ny, th = ring.frame(s)
    local u = i / steps
    -- A drip is not perfectly straight; it wanders on the tooth of the paint.
    local w = nw(u) * 0.8
    s = s + dy * h - dx * w * 0.35
    t = t + (ny / th) * h + (nx / th) * w * 0.35
    if t > ring.limitAt(s) - (sw * 0.5 + 1) / th then
      stopped = true
      break
    end
    if t < OUT_CLAMP then break end
    st[#st + 1] = { s = s, t = t }
  end

  if #st < 3 then return end
  -- Two passes: a faint wide one for the wet spread, a fine one for the run
  -- itself. Tapering by splitting the path in two costs an element and reads
  -- better than a constant width, because a drip is fattest where it left.
  addLine(els, stPoly(ring, st, sw * 1.4), col(colour, alpha * 0.22), sw * 2.4)
  addLine(els, stPoly(ring, slice(st, 0, 0.55), sw * 0.6), col(colour, alpha * 0.85), sw * 1.15)
  addLine(els, stPoly(ring, slice(st, 0.45, 1), sw * 0.4), col(colour, alpha * 0.7), sw * 0.7)

  -- The bead at the end, where the run pooled and dried. Only when the drip
  -- ran out of momentum rather than being cut off by the limit.
  if not stopped and r.chance(0.5) then
    local e = st[#st]
    soft(els, ring, e.s, e.t, 0.035, colour, alpha * 0.5)
  end
end

--------------------------------------------------------------------
-- Notation
--
-- Twombly writes in the gaps: ticks, crosses, arrows, boxed fragments,
-- hatching, a scribbled-out knot. It looks like handwriting and says nothing.
--
-- Deliberately ASEMIC. He does write real numerals in some of these paintings
-- and it was tried here first; legible digits in a window frame stop being a
-- painting and start being a status readout, and the eye goes to them and
-- tries to read them instead of looking at the frame. Near-letters keep the
-- gesture and drop the reading.
--
-- Each glyph is a list of polylines in a local unit square, roughly
-- -0.5 .. 0.5 on both axes, +v being inward. `notate` maps that onto the ring
-- and puts it through stPoly like everything else.
--------------------------------------------------------------------

local function arcPts(cx, cy, rx, ry, a0, a1, n)
  local p = {}
  for i = 0, n do
    local a = a0 + (a1 - a0) * i / n
    p[#p + 1] = { cx + math.cos(a) * rx, cy + math.sin(a) * ry }
  end
  return p
end

local GLYPHS = {}

function GLYPHS.cross(r)
  local k = r.range(0.30, 0.5)
  return { { { -k, -k }, { k, k } }, { { k, -k * r.range(0.6, 1.1) }, { -k, k } } }
end

function GLYPHS.ticks(r)
  local n = r.int(3, 6)
  local out = {}
  for i = 1, n do
    local x = -0.45 + 0.9 * (i - 1) / math.max(1, n - 1) + r.range(-0.04, 0.04)
    out[#out + 1] = { { x, r.range(-0.42, -0.28) }, { x + r.range(-0.06, 0.06), r.range(0.28, 0.44) } }
  end
  return out
end

function GLYPHS.hatch(r)
  local n = r.int(4, 8)
  local out = {}
  local lean = r.range(0.3, 0.8) * r.sign()
  for i = 1, n do
    local x = -0.45 + 0.9 * (i - 1) / math.max(1, n - 1)
    out[#out + 1] = { { x - lean * 0.3, -0.38 }, { x + lean * 0.3, 0.38 } }
  end
  return out
end

function GLYPHS.arrow(r)
  local d = r.sign()
  local h = r.range(0.18, 0.30)
  return {
    { { -0.5 * d, r.range(-0.1, 0.1) }, { 0.5 * d, r.range(-0.06, 0.06) } },
    { { 0.5 * d - 0.28 * d, -h }, { 0.5 * d, 0 }, { 0.5 * d - 0.28 * d, h } },
  }
end

function GLYPHS.box(r)
  local w, h = r.range(0.34, 0.5), r.range(0.22, 0.42)
  -- Drawn as one open path that overshoots where it closes, the way a hand
  -- draws a box round something rather than the way a rectangle primitive is.
  return { {
    { -w, -h }, { w, -h + r.range(-0.03, 0.03) }, { w + r.range(-0.02, 0.03), h },
    { -w, h }, { -w, -h - r.range(0, 0.09) },
  } }
end

function GLYPHS.knot(r)
  -- A scribbled-out word: a tight back-and-forth that has been struck through.
  local out, p = {}, {}
  local n = r.int(9, 16)
  for i = 0, n do
    local u = i / n
    p[#p + 1] = { -0.48 + 0.96 * u, (i % 2 == 0 and -1 or 1) * r.range(0.16, 0.4) }
  end
  out[1] = p
  out[2] = { { -0.5, r.range(-0.12, 0.12) }, { 0.5, r.range(-0.12, 0.12) } }
  return out
end

function GLYPHS.curl(r)
  local a0 = r.range(0, 6.28)
  local p = arcPts(0, 0, r.range(0.22, 0.38), r.range(0.28, 0.45),
    a0, a0 + r.range(3.6, 6.0) * r.sign(), 16)
  p[#p + 1] = { p[#p][1] + r.range(-0.3, 0.3), p[#p][2] + r.range(0.2, 0.5) }
  return { p }
end

function GLYPHS.stack(r)
  -- Two or three short rules one above the other: the marginal note.
  local n = r.int(2, 3)
  local out = {}
  for i = 1, n do
    local y = -0.3 + 0.6 * (i - 1) / math.max(1, n - 1)
    local w = r.range(0.22, 0.5)
    out[#out + 1] = { { -w, y + r.range(-0.03, 0.03) }, { w * r.range(0.5, 1), y + r.range(-0.03, 0.03) } }
  end
  return out
end

local GLYPH_KINDS = { "cross", "ticks", "hatch", "arrow", "box", "knot", "curl", "stack" }

-- Place a glyph at (s, t) at a size given as a fraction of band thickness.
-- The local +v axis runs inward, so `size` in t is scaled by 1/th while in s
-- it is scaled by th -- otherwise a glyph on the 90pt top band and one on the
-- 40pt side band come out different shapes.
local function notate(els, ring, r, s0, kind, colour, alpha, sizeFrac)
  local th = ring.thickAt(s0)
  local size = th * sizeFrac
  local lim = ring.limitSpan(s0, size)
  local half = size / th * 0.5
  local hi = lim - half - 0.02
  local lo = OUT_CLAMP + half
  if lo > hi then return 0 end
  local t0 = lo + (hi - lo) * r.range(0.15, 0.95)

  local rot = r.range(-0.22, 0.22)
  local ca, sa = math.cos(rot), math.sin(rot)
  local sw = math.max(0.7, th * r.range(0.014, 0.026))
  local n = 0

  for _, poly in ipairs(GLYPHS[kind](r)) do
    local st = {}
    for _, p in ipairs(poly) do
      local u, v = p[1], p[2]
      local ru, rv = u * ca - v * sa, u * sa + v * ca
      st[#st + 1] = { s = s0 + ru * size, t = t0 + rv * size / th }
    end
    -- Twice over, lightly offset: a mark made quickly is never a single line.
    addLine(els, stPoly(ring, st, sw * 0.5, 2.5), col(colour, alpha), sw)
    n = n + 1
    if r.chance(0.45) then
      local st2 = {}
      for i, p in ipairs(st) do
        st2[i] = { s = p.s + r.range(-0.9, 0.9), t = p.t + r.range(-0.010, 0.010) }
      end
      addLine(els, stPoly(ring, st2, sw * 0.4, 2.5), col(colour, alpha * 0.55), sw * 0.8)
      n = n + 1
    end
  end
  return n
end

--------------------------------------------------------------------
-- Ground
--------------------------------------------------------------------

-- A brush drag along the band: a long, thin, slightly lighter or darker
-- streak in the house paint. Built as a closed ring-space quad -- out along
-- one t, back along another -- so it bends round corners and, being made by
-- stPoly, cannot cross the inner edge.
local function drag(els, ring, r, s0, len, t0, width, tint, alpha)
  local nEdge = makeNoise(r, r.int(3, 7))
  local top, bot = {}, {}
  local n = math.max(6, math.min(90, math.floor(len / 10)))
  for i = 0, n do
    local u = i / n
    local s = s0 + len * u
    -- Taper to nothing at both ends: a drag that stops square is a rectangle.
    local fade = math.min(1, math.sin(math.pi * u) * 1.35)
    local w = width * fade * (1 + 0.35 * nEdge(u))
    top[#top + 1] = { s = s, t = t0 - w * 0.5 }
    bot[#bot + 1] = { s = s, t = t0 + w * 0.5 }
  end
  local pts = stPoly(ring, top, 0, 6)
  local back = stPoly(ring, bot, 0, 6)
  for i = #back, 1, -1 do pts[#pts + 1] = back[i] end
  addFillPoly(els, pts, col(tint, alpha))
end

--------------------------------------------------------------------
-- The composition
--------------------------------------------------------------------

return function(ctx)
  local els = {}
  local r = newRng(ctx.seed or 7)
  local ring = buildRing(ctx.W, ctx.H, ctx.ix, ctx.iy, ctx.iw, ctx.ih, ctx.ox, ctx.oy)
  local L = ring.total
  local TH = ring.minTh
  if L <= 0 or TH <= 0 then return els end

  local sch = SCHEMES[r.int(1, #SCHEMES)]
  local CHALK, THIN, TONE = sch.chalk, sch.thin, sch.tone

  -- Nominal crayon width. Scales with the band so a 32pt gap gets a finer
  -- hand than a 90pt one, rather than the same line at a different density.
  --
  -- This wants to be FAT. A wax crayon on a two-metre canvas is a broad mark,
  -- and the first version of this file drew it at 2.8% of the band, which on
  -- a 60pt gap is a 1.7pt hairline -- a pen, not a crayon, and the frame came
  -- out looking like a doodle in biro.
  local SW = clamp(TH * 0.048, 1.2, 4.4)

  -- Element budget. hs.canvas redraws the WHOLE canvas whenever anything
  -- changes, at roughly 2.05 + 0.652ms per element (CLAUDE.md), and a static
  -- element costs exactly what a moving one does. Nothing here animates, so
  -- this is paid once per rebuild rather than per frame -- but a rebuild
  -- happens on every theme switch, screen change and gap change, and at 700
  -- elements that is most of half a second of stall each time.
  --
  -- The budget guards only the OPTIONAL layers: second registers, the
  -- wipe-and-rewrite, the chalk haze. The ground, the writing and the
  -- notation are the picture and are never skipped, so running into the
  -- budget costs richness in the overwriting and nothing else.
  local BUDGET = 380

  --------------------------------------------------------------
  -- 1. THE GROUND
  --
  -- House paint, rolled. Broad soft tonal blots first, then a few brush
  -- drags along the length. Everything here is a few per cent away from the
  -- fill colour: this is a surface with light on it, not a pattern.
  --------------------------------------------------------------
  local DARK = mix(GROUND, { 0.02, 0.03, 0.04 }, 0.55)
  local nBlot = 10 + r.int(0, 5)
  for i = 1, nBlot do
    local s = (i - 1 + r.range(-0.4, 0.4)) * L / nBlot
    local lighter = r.chance(0.55)
    soft(els, ring, s, r.range(-0.4, 0.28), r.range(0.34, 0.60),
      lighter and TONE or DARK,
      lighter and r.range(0.34, 0.62) or r.range(0.22, 0.42))
  end

  for _ = 1, 5 + r.int(0, 4) do
    local len = L * r.range(0.05, 0.22)
    drag(els, ring, r, r.range(0, L), len, r.range(-0.4, 0.30),
      r.range(0.16, 0.45), r.chance(0.6) and TONE or DARK,
      r.range(0.14, 0.30))
  end

  --------------------------------------------------------------
  -- 2. THE LAYOUT
  --
  -- Runs of writing laid end to end round the ring with gaps between them,
  -- until the wrap point is passed. Density comes from the scheme: at
  -- `bolsena` half the band is bare slate and the gaps carry notation
  -- instead; at `new-york` the writing is almost continuous.
  --
  -- Gap and run lengths are measured in `unit`, not in points, so the rhythm
  -- looks the same on a 1512pt laptop panel and a 3440pt ultrawide -- in
  -- points, the wide screen would get one long unbroken paragraph.
  --
  -- `unit` is normally the band thickness, but not on a THIN band. Sized
  -- purely in thicknesses, a 24pt gap round a 1920pt screen wants about
  -- twenty-seven runs where a 60pt gap wants eleven, and each of those runs
  -- costs the same handful of canvas elements: the sweep measured 737
  -- elements at gap 24 against 226 at gap 60, for a picture that looks the
  -- same but takes three times as long to draw. Holding the run COUNT roughly
  -- constant instead means a narrow band gets one long line of small writing,
  -- which is also the truer answer -- a narrow register does not get chopped
  -- into more paragraphs, it gets more words to the line.
  --
  -- The loop pitch stays tied to TH: how big the writing is, is set by how
  -- much band there is to write in. Only how MUCH of it there is scales here.
  --------------------------------------------------------------
  local unit = math.max(TH, L / 95)
  local runs = {}
  local cursor = r.range(0, L)
  local travelled = 0
  local guard = 0
  while travelled < L and guard < 200 do
    guard = guard + 1
    local gap = unit * r.range(0.3, 3.2) / math.max(sch.density, 0.25)
    local pitch = TH * r.range(0.20, 0.62)
    -- Runs are sized in POINTS, not in loops. Fixing the number of loops
    -- makes a run of tight small loops a quarter the length of a run of
    -- loose big ones, so the tight passages come out as short isolated
    -- clumps instead of the long dense paragraphs they are in the paintings.
    local len = unit * r.range(2.2, 12.0)
    local turns = math.max(3, math.floor(len / pitch))
    len = turns * pitch
    runs[#runs + 1] = {
      s0 = cursor + gap, len = len, turns = turns, pitch = pitch,
      gapBefore = gap,
    }
    travelled = travelled + gap + len
    cursor = cursor + gap + len
  end

  -- Fresh parameters for each run. `over` is the loop fatness; `dir` flips
  -- whether the loops hang below the line of writing or stand on it, which
  -- is the difference between a row of `e`s and a row of `l`s.
  --
  -- `shear` is the lean of the writing and it is kept CONSISTENT along the
  -- ring, not randomised per run: one hand wrote all of this, and a frame
  -- where each passage slopes a different way reads as several people's
  -- handwriting stuck together. It is allowed to drift a little.
  local handLean = r.range(-0.8, 0.8)
  for _, run in ipairs(runs) do
    run.over    = r.range(3.8, 9.0)
    run.amp     = r.range(0.22, 0.46)
    run.ampVar  = r.range(0.30, 0.75)
    run.sag     = r.range(0.02, 0.08)
    run.drift   = r.range(-0.14, 0.14)
    run.shear   = handLean + r.range(-0.25, 0.25)
    run.trem    = r.range(0.5, 1.8)
    run.phase   = r.range(0, 6.283)
    run.dir     = r.sign()
    run.step    = 3.4
    run.sw      = SW * r.range(0.65, 1.55)
    -- One run in four is written half off the edge; the rest stay in the band.
    run.outer   = r.chance(0.25) and r.range(-0.80, -0.64) or r.range(-0.56, -0.48)
  end

  --------------------------------------------------------------
  -- 3. UNDERWRITING
  --
  -- What was on the board before. Drawn in `thin` at low alpha, at a
  -- different height and pitch from the writing that will cover it, so the
  -- two do not simply thicken each other.
  --------------------------------------------------------------
  local under = {}
  for _, run in ipairs(runs) do
    if r.chance(0.58) then
      local g = {}
      for k, v in pairs(run) do g[k] = v end
      g.s0 = run.s0 + r.range(-TH, TH) * 1.5
      g.amp = run.amp * r.range(0.55, 1.05)
      g.t0 = nil
      g.phase = r.range(0, 6.283)
      g.shear = r.range(-0.8, 0.8)
      g.turns = math.max(3, math.floor(run.turns * r.range(0.5, 1.0)))
      g.len = g.turns * g.pitch
      local st = placeRun(r, ring, g)
      if st then
        chalk(els, ring, r, st, {
          colour = THIN, sw = run.sw * 0.9, alpha = r.range(0.35, 0.62),
          passes = 2, dust = false, bite = false,
        })
        under[#under + 1] = g
      end
    end
  end

  --------------------------------------------------------------
  -- 4. WIPE-BACK
  --
  -- The rag. Ground-coloured smears at strength, dragged along the
  -- underwriting, so it survives as a ghost rather than as a second row of
  -- legible loops. This is the step that makes the whole thing read as a
  -- blackboard; skip it and the underwriting just looks like a faint copy.
  --------------------------------------------------------------
  for _, g in ipairs(under) do
    local a = r.range(0.62, 0.92) * clamp(sch.erase, 0.4, 2)
    local s0 = g.s0 + g.len * r.range(-0.05, 0.35)
    local s1 = s0 + g.len * r.range(0.45, 0.95)
    -- Wide enough to swallow the whole register. A rag is not a fine tool,
    -- and a wipe narrower than the writing under it leaves the tops and
    -- bottoms of the loops sticking out of it in a tidy stripe.
    wipe(els, ring, r, s0, s1, (g.t0 or 0) + r.range(-0.06, 0.06),
      r.range(0.30, 0.46), math.min(a, 0.9), CHALK)
  end

  -- One or two wipes that are not over anything in particular -- the board
  -- was cleaned before it was written on, and the cleaning shows.
  for _ = 1, r.int(1, 2) do
    local s0 = r.range(0, L)
    smear(els, ring, r, s0, s0 + L * r.range(0.03, 0.10), r.range(-0.25, 0.15),
      r.range(0.26, 0.42), CHALK, r.range(0.05, 0.11) * sch.erase)
  end

  --------------------------------------------------------------
  -- 5. THE WRITING
  --------------------------------------------------------------
  for _, run in ipairs(runs) do
    local st = placeRun(r, ring, run)
    if st then
      chalk(els, ring, r, st, {
        colour = CHALK, sw = run.sw, alpha = r.range(0.72, 1.0),
        passes = r.int(2, 3),
      })
      run.st = st

      -- A second row, tucked against the first. Twombly stacks registers;
      -- on a band there is only room for two, and only sometimes.
      if #els < BUDGET and r.chance(0.30) then
        local g = {}
        for k, v in pairs(run) do g[k] = v end
        g.st, g.t0 = nil, nil
        g.amp = run.amp * r.range(0.35, 0.6)
        g.pitch = run.pitch * r.range(0.5, 0.85)
        g.turns = math.max(4, math.floor(run.len / g.pitch))
        g.len = g.turns * g.pitch
        g.phase = r.range(0, 6.283)
        g.bias = (run.t0 or 0) > 0 and r.range(0.0, 0.25) or r.range(0.75, 1.0)
        local st2 = placeRun(r, ring, g)
        if st2 then
          chalk(els, ring, r, st2, {
            colour = mix(CHALK, THIN, r.range(0.2, 0.6)),
            sw = run.sw * 0.75, alpha = r.range(0.5, 0.8), passes = 2, bite = false,
          })
        end
      end
    end
  end

  --------------------------------------------------------------
  -- 6. WIPED, AND WRITTEN AGAIN
  --
  -- The step that separates a blackboard from a drawing of one.
  --
  -- Erasing the UNDERWRITING (step 4) only buys depth behind the picture --
  -- it can read as nothing more than a faint first draft. What these
  -- paintings actually do is erase the thing you are looking at: a passage of
  -- finished writing is rubbed back with the rag, mid-word, and new writing
  -- goes over the top of the haze. So the same register is simultaneously in
  -- front of and behind itself, and the eye cannot settle on which pass is
  -- the real one.
  --
  -- Order is the whole mechanism here, and it is the one thing a static
  -- canvas can express perfectly: wipe AFTER the writing, rewrite AFTER the
  -- wipe. Both of the earlier attempts at this file put every erasure in one
  -- layer underneath everything, and the frame came out looking like clean
  -- chalk on a slightly dirty board.
  --------------------------------------------------------------
  for _, run in ipairs(runs) do
    if run.st and #els < BUDGET and r.chance(0.5 * clamp(sch.erase, 0.4, 2)) then
      local a0 = r.range(0, 0.55)
      local s0 = run.s0 + run.len * a0
      local s1 = s0 + run.len * r.range(0.22, 0.5)
      wipe(els, ring, r, s0, s1, (run.t0 or 0) + r.range(-0.05, 0.05),
        r.range(0.30, 0.46), r.range(0.5, 0.8), CHALK)

      -- What went back on top. Shorter, and at a different pitch, so it is a
      -- second thought rather than a retrace of the first.
      if r.chance(0.7) then
        local g = {}
        for k, v in pairs(run) do g[k] = v end
        g.st, g.t0 = nil, nil
        g.s0 = s0 + r.range(-TH * 0.5, TH * 0.5)
        g.pitch = run.pitch * r.range(0.6, 1.5)
        g.len = (s1 - s0) * r.range(0.7, 1.2)
        g.turns = math.max(3, math.floor(g.len / g.pitch))
        g.len = g.turns * g.pitch
        g.phase = r.range(0, 6.283)
        g.amp = run.amp * r.range(0.6, 1.15)
        local st2 = placeRun(r, ring, g)
        if st2 then
          chalk(els, ring, r, st2, {
            colour = CHALK, sw = run.sw * r.range(0.8, 1.2),
            alpha = r.range(0.75, 1.0), passes = 2,
          })
        end
      end
    end
  end

  --------------------------------------------------------------
  -- 7. DUST
  --
  -- Chalk haze lying over the finished writing, where a hand or a sleeve has
  -- been across it. Light, and never enough to grey the whole band.
  --------------------------------------------------------------
  for _ = 1, math.floor(1 + 2 * sch.erase) do
    if #els > BUDGET + 40 then break end
    local s0 = r.range(0, L)
    smear(els, ring, r, s0, s0 + TH * r.range(1.5, 6), r.range(-0.3, 0.2),
      r.range(0.22, 0.38), CHALK, r.range(0.04, 0.10))
  end

  --------------------------------------------------------------
  -- 8. DRIPS
  --------------------------------------------------------------
  for _, run in ipairs(runs) do
    if run.st and r.chance(0.26 * sch.drip * 2) then
      local p = run.st[r.int(1, #run.st)]
      drip(els, ring, r, p.s, p.t, TH * r.range(0.35, 1.1),
        CHALK, SW * r.range(0.7, 1.1), r.range(0.45, 0.8))
    end
  end

  --------------------------------------------------------------
  -- 9. NOTATION
  --
  -- In the gaps, not on top of the writing -- Twombly's marginalia sits in
  -- the bare passages. Each run remembers the gap that preceded it, so the
  -- glyphs land in real space rather than being scattered and hoping.
  --------------------------------------------------------------
  local glyphBudget = math.floor(10 * sch.notation)
  local placed = 0
  for _, run in ipairs(runs) do
    if placed >= glyphBudget then break end
    local gap = run.gapBefore
    if gap > TH * 0.9 and r.chance(0.62) then
      local n = clamp(math.floor(gap / (TH * 0.9)), 1, 3)
      for i = 1, n do
        if placed >= glyphBudget then break end
        local s = run.s0 - gap + gap * ((i - 0.5) / n) + r.range(-TH * 0.12, TH * 0.12)
        notate(els, ring, r, s, r.pick(GLYPH_KINDS),
          r.chance(0.75) and CHALK or THIN,
          r.range(0.5, 0.9), r.range(0.34, 0.62))
        placed = placed + 1
      end
    end
  end

  --------------------------------------------------------------
  -- 10. A RULE OR TWO
  --
  -- Some of the blackboards are ruled first, faintly, and the writing sits
  -- on the rule. Kept rare and kept faint: a crisp line running the length of
  -- the band is window chrome, and the moment it reads as chrome the painting
  -- is gone. It is drawn with the crayon wander, so it is not crisp.
  --------------------------------------------------------------
  for _ = 1, r.int(0, 2) do
    local s0 = r.range(0, L)
    local len = L * r.range(0.06, 0.22)
    local t = r.range(-0.3, 0.18)
    local n = math.max(8, math.floor(len / 12))
    local nt = makeNoise(r, r.int(3, 6))
    local st = {}
    for i = 0, n do
      local u = i / n
      st[#st + 1] = { s = s0 + len * u, t = t + 0.02 * nt(u) }
    end
    addLine(els, stPoly(ring, st, SW * 0.5, 6),
      col(THIN, r.range(0.18, 0.32)), SW * r.range(0.5, 0.8))
  end

  return els
end
