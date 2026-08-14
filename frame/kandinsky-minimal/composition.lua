--------------------------------------------------------------------
-- kandinsky-minimal -- Gentle Accent, 1934.
--
-- Re-derived for a PALE PAPER GROUND. This file used to read Several Circles
-- (1926): a deep slate blue-black field with a few big concentric circles
-- glowing out of it. This version uses a white ground, and almost nothing in
-- that reading survives the inversion -- see WHAT INVERTS below. The anchor
-- is now Gentle Accent (Accent gracieux, 1934), from the Paris period, which
-- the user supplied as the reference for exactly this problem.
--
-- What that painting is: a warm cream field, most of it bare, with small
-- chalky signs written along HORIZONTAL REGISTERS -- long thin ruled lines
-- that the signs stand on, straddle and hang from, like marks on staves.
-- The signs are biomorphic rather than geometric: bowls and half-moons,
-- kidney-shaped scallops, little domes on stems, nested arches, bicolour
-- diamonds, rows of evenly spaced dots, comb ticks standing on a rule, fine
-- crosshatch, small flat rectangles. Colour is soft and matte throughout --
-- dusty pink, peach, coral, salmon, turquoise, teal, mint, lilac, pale
-- yellow, muted brick, olive. Black appears only as HAIRLINES: the rules and
-- the ticks. There is no black mass anywhere in the picture.
--
-- Six things drive the design:
--
--   1. THE BAND IS A REGISTER. This is the structural find, and the reason
--      this painting fits the problem better than anything tried before. A
--      window frame is a long thin strip; Gentle Accent is built out of long
--      thin strips. Each group is a ruled line with signs written along it.
--   2. SIGNS, SMALL AND MANY. Not a few big forms but a lot of little ones,
--      each simple enough to read at a glance, varied in kind, aligned to
--      their register so the group scans as writing rather than as scatter.
--   3. CONCENTRIC CIRCLES STAY -- they are the user's favourite motif, and
--      they are in this painting too (the magenta disc with its blue core,
--      the green disc inside the yellow square, the pink haloed arch). But
--      SOFTER and SMALLER, among the signs rather than dominating them.
--   4. COLOUR IS CHALKY, NEVER PUNCHY. Matte, slightly greyed pigments laid
--      flat. No cadmium/vermilion/cobalt fanfare: even the strongest note in
--      the picture, the orange-red rectangle, is muted.
--   5. THE GROUND IS MOSTLY LEFT ALONE, and where it is not it carries very
--      faint blooms of pink, peach and blue-grey diffused into the cream --
--      never a wash of grey.
--   6. DENSITY IS LOW AND VERY IRREGULAR: dense clusters of signs, then long
--      stretches of nothing. Half of Gentle Accent is bare canvas.
--
-- WHAT INVERTS, going from the dark ground to paper:
--
--   * GLOW STOPS WORKING. A halo is light leaking into dark; it needs
--     somewhere darker than itself to leak into. On paper the same gradient
--     can only grey the sheet down, and every form ends up thumbprinted.
--     Replaced -- see `bloom` and the flat, hard-edged fills.
--   * PALE COLOURS DISAPPEAR. Ivory, cream, light grey and pale yellow were
--     the whole luminous end of the old palette and are now invisible. Gone,
--     except for PAPER used as a core inside a ring of colour, where it reads
--     as a hole punched through the form.
--   * TRANSPARENCY STOPS MIXING AND STARTS BLEACHING. Discs at alpha 0.6 on
--     slate deepened where they overlapped; on paper they just go chalky.
--     Fills are now near-opaque.
--   * THE LINE CHANGES SIDES. Marks were ivory because black sank into the
--     ground. Now the drawn line is dark and it is the drawing.
--
-- Around 90 canvas elements, against ~420 for the older procedural theme.
--
-- Placement is in ring coordinates (s, t):
--   s  distance along the band's centre line, wrapping at the perimeter
--   t  position across the band, -0.5 outer edge .. +0.5 inner edge
-- The centre line is a rounded rectangle, so long forms bend around corners
-- instead of breaking at them.
--
-- CONTAINMENT. hs.canvas cannot clip to the outside of a shape, so nothing
-- trims overspill: any shape crossing t = +0.5 draws on top of a window.
-- Overspill the other way, past t = -0.5, is harmless -- it falls off the
-- panel or behind the menu bar. So the rule is one-sided, and four mechanisms
-- enforce it:
--   fitPlace()  caps a form's SIZE, then picks a POSITION that fits it
--   ringPt()    clamps every polyline vertex as it is created
--   ringRun()   samples long runs so they FOLLOW the ring round a corner
--   markPath()  the same, for paths given in a mark's local coordinates
--   fitLocal()  shrinks a mark to the bounding CIRCLE placement assumes
--   addDisc()   re-applies the size/position cap for every circle drawn
-- All consult ring.limitAt(s), which is tighter on corners than on straight
-- runs. See NOTES.md, and sweep.py in this folder, which measures it.
--
-- Returns f(ctx) -> { canvas elements }.
--------------------------------------------------------------------

-- THE INK. Not black: a warm charcoal, the colour the rules and ticks in
-- Gentle Accent actually are. It is used ONLY as a hairline -- rules, ticks,
-- stems, keylines, the drawn marks. Nothing in this file is a black mass,
-- because nothing in the painting is. A field of black on a pale ground is a
-- hole, and this picture has none; the old dark-ground version reached for
-- black discs constantly and every one of them would now punch through the
-- paper.
local INK = { 0.212, 0.184, 0.176 }

-- The paper. Kept identical to ../kandinsky/theme.lua and ../kandinsky-gentle-accent/
-- so the three Kandinsky themes share one ground -- see NOTES.md. Warm, not
-- screen white: the lightest passages of Gentle Accent, and of the sheets the
-- works on paper are drawn on.
local PAPER = { 0.985, 0.982, 0.976 }

-- SAMPLED FROM THE PAINTING. Every value here was measured off a photograph
-- of Gentle Accent (1934) -- k-means over the non-ground pixels, then a
-- partial von Kries adaptation to carry the colours from the canvas's warm
-- cream field onto our near-white one. A full adaptation was tried first and
-- is wrong: it drives the teals to electric cyan, because the reproduction's
-- yellowing is being removed from the pigment as well as from the ground. At
-- 55% the relationships hold.
--
-- Everything is CHALKY. These are matte, slightly greyed, slightly dusty
-- colours -- Kandinsky is working thin here, and even the hottest note in the
-- picture (the orange-red rectangle, `brick`) is well short of vermilion.
-- Nothing pale enough to vanish on paper survived: the palest thing in the
-- painting is `sky`, and it is still a good deal darker than the ground.
local C = {
  coral     = { 0.855, 0.478, 0.365 },  -- the scallops, the striped rectangle
  salmon    = { 0.902, 0.616, 0.494 },  -- the dot rows, the pale rectangle
  brick     = { 0.839, 0.325, 0.220 },  -- the red rectangle, the hottest note
  rose      = { 0.855, 0.588, 0.706 },  -- the arch haloes, the pink dome
  magenta   = { 0.722, 0.365, 0.557 },  -- the big disc, the second scallop
  lilac     = { 0.635, 0.518, 0.694 },  -- the mauve bowls
  teal      = { 0.055, 0.518, 0.545 },  -- the deep blob, the three discs
  turquoise = { 0.075, 0.655, 0.760 },  -- the arches
  sky       = { 0.475, 0.769, 0.843 },  -- their pale companions
  mint      = { 0.541, 0.769, 0.706 },  -- the kidney at bottom centre
  green     = { 0.259, 0.588, 0.427 },  -- the disc inside the yellow square
  olive     = { 0.545, 0.545, 0.361 },  -- the green rectangle, top left
  yellow    = { 0.886, 0.792, 0.290 },  -- the yellow square, the diamonds
  ochre     = { 0.839, 0.612, 0.220 },  -- the disc on the top register
  orange    = { 0.878, 0.529, 0.243 },  -- the cones and the amber rectangle
  umber     = { 0.545, 0.325, 0.212 },  -- the crenellated rule
  slate     = { 0.400, 0.451, 0.478 },  -- the blue-grey drop lines
}

-- One scheme per composition, five or six pigments, each a group that
-- actually occurs together somewhere in the painting -- Gentle Accent is
-- large and its registers are locally quite restrained, so its own
-- neighbourhoods make better schemes than an evenly spread selection would.
-- [1] is the lead, [2] its foil.
local SCHEMES = {
  -- the top two registers: cones, bowls and scallops
  { C.coral, C.turquoise, C.magenta, C.ochre, C.sky, C.olive },
  -- the arch register: turquoise horseshoes with rose haloes
  { C.turquoise, C.rose, C.teal, C.salmon, C.green, C.sky },
  -- the centre: red and amber rectangles against the yellow square
  { C.brick, C.yellow, C.teal, C.salmon, C.green, C.slate },
  -- the left: the dot row, the salmon rectangle, the teal blob
  { C.salmon, C.teal, C.umber, C.coral, C.olive, C.sky },
  -- the lower right: domes on stems, the crosshatch, the lilac bowls
  { C.lilac, C.mint, C.rose, C.salmon, C.slate, C.teal },
  -- the diamonds: bicolour rhombi, sky and pink and green
  { C.sky, C.rose, C.green, C.orange, C.magenta, C.olive },
  -- the quietest reading: olive, ochre and umber with one cool note
  { C.ochre, C.olive, C.umber, C.teal, C.salmon, C.brick },
}

-- How far across the band a shape may reach INWARD. Straight runs allow more
-- than corners: on a corner the band bends, so a point pushed inward along
-- the arc normal closes on the window's rounded corner faster than a flat
-- offset suggests. Measured overshoot at t = 0.46 on a corner was ~4.7pt.
local STRAIGHT_LIMIT = 0.46
local ARC_LIMIT = 0.34

-- How far OUTWARD a form's centre may sit. Past t = -0.5 the panel edge (or,
-- along the top, the menu bar the canvas sits under) crops the form, which is
-- what gives the big bleeding circles of his canvases. Nothing is at risk out
-- there, so this is a composition choice, not a safety limit.
local OUT_T = -0.5

local function col(c, a)
  return { red = c[1], green = c[2], blue = c[3], alpha = a or 1 }
end

-- Perceived lightness, used to decide which way round a gradient runs and
-- whether a form is dark enough to carry a light mark.
local function lum(c) return 0.299 * c[1] + 0.587 * c[2] + 0.114 * c[3] end

local function mix(a, b, f)
  return { a[1] + (b[1] - a[1]) * f,
           a[2] + (b[2] - a[2]) * f,
           a[3] + (b[3] - a[3]) * f }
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
  function r.sign() return r.next() < 0.5 and -1 or 1 end
  function r.shuffle(t)
    for i = #t, 2, -1 do
      local j = r.int(1, i)
      t[i], t[j] = t[j], t[i]
    end
    return t
  end
  -- Warm up. A Lehmer generator's first output is seed * 16807 / 2^31, which
  -- for the small seeds a theme.lua actually uses is a number very close to
  -- zero -- so without this every seed picks the same palette and starts in
  -- the same place. Measured: seeds 3, 7 and 11 all chose scheme 1.
  for _ = 1, 12 do r.next() end
  return r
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
  -- tapers to the corner value within one band thickness of each end, so a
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
-- Containment
--
-- A motif occupies a stretch of s, not a point, so it has to respect the
-- tightest limit anywhere under it -- otherwise a disc sitting on the last
-- straight before a corner reaches into the window with its leading edge.
--------------------------------------------------------------------

-- Tightest inward limit within +/- halfPts of s.
local function limSpan(ring, s, halfPts)
  local L = ring.limitAt(s)
  if halfPts and halfPts > 0 then
    for i = -4, 4 do
      if i ~= 0 then
        local v = ring.limitAt(s + halfPts * i / 4)
        if v < L then L = v end
      end
    end
  end
  return L
end

-- Cap a round form's size to what fits here, then place its centre.
--
-- Two passes: the first probes a full band thickness either side, which is
-- the widest footprint any form here can have, and gives a size; the second
-- re-probes at the size actually chosen, which is usually narrower and so
-- allows the form a little further inboard.
--
-- `bias` in [0,1] slides the centre from fully outboard (0, so the panel edge
-- crops the form) to as far inboard as it will go (1). nil randomises.
--
-- `inside` asks for a form that CLEARS THE OUTER EDGE TOO, so the whole
-- circle is visible. On a dark ground a half-cropped disc still read as a
-- disc, because its glow carried past the cut; on white a cropped disc is
-- just a flat lump against the panel edge, and a frame made of them was the
-- single loudest complaint about this theme. Concentric circles are the
-- subject and a concentric circle has to be seen whole to be concentric, so
-- most of them now sit clear of both edges and cropping is a deliberate
-- minority. Where the form is too big to fit, this falls back to the old
-- behaviour rather than shrinking it.
-- Returns frac (radius as a fraction of band thickness) and t.
local function fitPlace(r, ring, s, want, reserve, bias, inside)
  local th = ring.thickAt(s)
  local pad = reserve or 0
  local frac = math.min(want, limSpan(ring, s, th) - pad - OUT_T)
  if frac <= 0.008 then return 0, 0 end
  local inner = limSpan(ring, s, th * frac) - pad
  frac = math.min(frac, inner - OUT_T)
  local hi = inner - frac
  local lo = math.min(OUT_T, hi)
  if inside then
    local li = OUT_T + frac
    if li <= hi then lo = li end
  end
  -- Squared, so the default lands outboard more often than inboard: forms
  -- that overhang the panel edge get cropped, which is what stops the frame
  -- reading as beads threaded on a wire.
  local b = bias
  if not b then b = r.next() ^ 1.3 end
  return frac, lo + (hi - lo) * b
end

-- Clamp a given t so a form of half-extent `half` cannot reach past the
-- inward limit. The outward side is left free, bar a sanity stop.
local function clampT(t, half, ring, s)
  local hi = limSpan(ring, s, ring.thickAt(s) * math.max(half, 0.5)) - half
  if t > hi then return hi end
  if t < -1.0 then return -1.0 end
  return t
end

-- The only way a polyline vertex is ever made. `margin` reserves half the
-- stroke width, so a stroked path cannot bleed past the limit either.
local function ringPt(ring, s, t, margin)
  local room = ring.limitAt(s) - (margin or 0)
  if t > room then t = room elseif t < -1.0 then t = -1.0 end
  local x, y = ring.at(s, t)
  return { x = x, y = y }
end

-- A straight run in ring space, sampled so it FOLLOWS the ring.
--
-- This is not decoration. A two-point polyline whose ends straddle a corner
-- draws a chord across that corner -- and the chord cuts diagonally through
-- the window, tens of points deep, even though both endpoints sit safely
-- inside the band. Measured at 34pt on a 60pt band before this existed.
-- Anything spanning more than a few points of s must go through here.
local function ringRun(ring, s1, t1, s2, t2, margin)
  local n = math.max(2, math.min(80, math.ceil(math.abs(s2 - s1) / 4)))
  local pts = {}
  for i = 0, n do
    local u = i / n
    pts[#pts + 1] = ringPt(ring, s1 + (s2 - s1) * u, t1 + (t2 - t1) * u, margin)
  end
  return pts
end

--------------------------------------------------------------------
-- Drawing helpers
--------------------------------------------------------------------

local function addPoly(els, pts, fill, stroke, sw, closed)
  els[#els + 1] = {
    type = "segments", coordinates = pts, closed = closed ~= false,
    action = (fill and stroke) and "strokeAndFill" or (fill and "fill" or "stroke"),
    fillColor = fill, strokeColor = stroke, strokeWidth = sw or 2,
  }
end

-- A disc placed by (s, t), re-capped on the way in so a caller's arithmetic
-- can never push it into a window. Returns the radius fraction and the t
-- actually used, so callers can hang further forms off it.
local function addDisc(els, ring, s, t, frac, fill, stroke, swFrac)
  local pad = (swFrac or 0) * 0.5
  local th = ring.thickAt(s)
  local f = math.min(frac, limSpan(ring, s, th) - pad - OUT_T)
  if f <= 0.008 then return 0, t end
  local tt = clampT(t, f + pad, ring, s)
  local x, y = ring.at(s, tt)
  els[#els + 1] = {
    type = "circle", center = { x = x, y = y }, radius = th * f,
    action = (fill and stroke) and "strokeAndFill" or (fill and "fill" or "stroke"),
    fillColor = fill, strokeColor = stroke,
    strokeWidth = stroke and (ring.minTh * (swFrac or 0.03)) or nil,
  }
  return f, tt
end

-- WHAT REPLACED THE GLOW.
--
-- On the old slate ground every group sat in a soft radial halo -- colour at
-- the centre fading to nothing at the rim -- and broad washes drifted along
-- the field. That device only works one way round. A halo is LIGHT LEAKING
-- INTO DARK: it needs somewhere darker than itself to leak into. Put the same
-- gradient on paper and there is nothing for it to do but grey the sheet
-- down, and every form ends up thumbprinted. Rendered on white, the old
-- washes made the frame look foxed.
--
-- Two things take its place, and neither is a halo.
--
-- THE FIRST is simply flat colour with a hard edge. Every fill in this file
-- is now opaque or nearly so, and it is the boundary, not a gradient, that
-- holds a form off the ground. That is how Gentle Accent is painted: thin,
-- matte, definite, with drawn edges.
--
-- THE SECOND is `bloom`, below -- and note carefully what it is NOT. It is
-- not attached to a form, it does not sit under one, and it is not there to
-- make anything glow. It is GROUND MOTTLING: the canvas of Gentle Accent is
-- not a flat cream but a breathing one, with very faint clouds of pink,
-- peach and blue-grey diffused into it, quite independent of where the signs
-- happen to be. The distinction matters, because a halo round a form and a
-- bloom on bare ground are the same gradient and read as opposite things.
-- Alpha is kept to about a tenth: at that strength a warm tint is a change of
-- light on the paper, and only a NEUTRAL grey would read as dirt. So blooms
-- are always tinted, never grey.
local function bloom(els, ring, s, t, frac, tint, alpha)
  local th = ring.thickAt(s)
  local f = math.min(frac, limSpan(ring, s, th) - OUT_T)
  if f <= 0.03 then return end
  local x, y = ring.at(s, clampT(t, f, ring, s))
  els[#els + 1] = {
    type = "circle", center = { x = x, y = y }, radius = th * f,
    action = "fill",
    -- Flat fallback at a third strength, in case the gradient is unavailable:
    -- a bloom must degrade to a faint tint, never to an opaque blob.
    fillColor = col(tint, alpha * 0.3),
    fillGradient = "radial",
    fillGradientCenter = { x = 0, y = 0 },
    fillGradientColors = { col(tint, alpha), col(tint, 0) },
  }
end

--------------------------------------------------------------------
-- Armature -- UNUSED, KEPT AS THE RECORD OF A FINDING
--
-- This used to be a DRAWN line -- an angular polyline riding the band, one per
-- group plus a free one over the top. The user's verdict was that it "makes it
-- feel more cluttered without adding much visual complexity / appeal", and he
-- was right: the bending-round-corners behaviour existed to DEMONSTRATE that
-- the ring parameterisation could flow across a corner. It optimised for
-- continuity, which is a property of the machinery, not a virtue of the
-- picture. A long line dragged round a corner reads as window furniture,
-- because tracking the window's outline is exactly what window furniture does.
--
-- It survived for a while as an invisible spine for groups to hang on. The
-- registers replaced that too, so nothing calls this now. It is left in place
-- because the two numbers inside it are the finding, and they govern any
-- future attempt to draw a travelling line here:
--
--   PITCH -- how far along the band the line goes between reversals. At five
--   band thicknesses the slope is about 1:5 and the stroke hugs the edge for
--   hundreds of points; the frame looks like UI chrome. Near two, the same
--   stroke crosses the band repeatedly and reads as drawn.
--
--   AMPLITUDE -- strict alternation at a constant amplitude is a chevron, a
--   decorative sawtooth border, which is the other failure mode a line in a
--   band falls into. Vary it widely and reverse only about four times in five.
--
-- The register rule drawn in the composition below is long and does not offend,
-- and the difference is not length: it is straight, hairline, never turns a
-- corner, and has signs written on it. A ruled line with things on it reads as
-- a stave.
--------------------------------------------------------------------

local function makeLine(ring, r, s0, len, sw, pitch)
  local sp = { sw = sw, len = len, s0 = s0 }
  sp.margin = sw * 0.5 + 0.015

  local k = math.max(2, math.min(14, math.floor(len / pitch + 0.5)))
  local us, ns = { 0 }, {}
  for i = 1, k - 1 do
    us[#us + 1] = i / k + r.range(-0.35, 0.35) / k
  end
  us[#us + 1] = 1
  -- Amplitudes vary a lot and only mostly alternate. Strict alternation at a
  -- constant amplitude draws a chevron -- a decorative sawtooth border, which
  -- is the other failure mode a line in a band falls into.
  local sgn = r.sign()
  for i = 1, #us do
    ns[i] = sgn * r.range(0.12, 1.0)
    if r.chance(0.82) then sgn = -sgn end
  end

  local function shape(u)
    if u <= 0 then return ns[1] end
    if u >= 1 then return ns[#ns] end
    for i = 1, #us - 1 do
      if u <= us[i + 1] then
        local f = (u - us[i]) / (us[i + 1] - us[i])
        return ns[i] + (ns[i + 1] - ns[i]) * f
      end
    end
    return ns[#ns]
  end

  -- t of the line at s, or nil where the line does not reach.
  function sp.tAt(s)
    local d = (s - sp.s0) % ring.total
    if d > sp.len then return nil end
    local room = ring.limitAt(s) - sp.margin
    if room < 0 then room = 0 end
    return shape(d / sp.len) * room
  end

  return sp
end

--------------------------------------------------------------------
-- Gestures -- the squiggles
--
-- The line work of the WATERCOLOURS AND INK DRAWINGS rather than of the big
-- oils. In the works on paper -- Small Worlds (1922), Delicate Tensions
-- (1923), Capricious Line (1924), Free Curve to the Point (1925), Whimsical
-- (1930), Capricious Forms (1937), Thirty (1937), Fifteen (1938), the late
-- Paris gouaches -- the marks are SHORT and internally complicated: volutes,
-- hooks, whips, S-curves, lassoed loops, little combs and hatch bundles.
-- Each has a beginning and an end and a change of mind in the middle. None
-- of them travels anywhere.
--
-- The complexity is therefore INSIDE a mark, not a function of how far it
-- goes. Everything here is comfortably under two band thicknesses end to
-- end, so a mark never has to negotiate a corner, and is placed where the
-- corner arc is not under it wherever there is room.
--
-- Point and Line to Plane (1926) sorts his lines by how their direction
-- behaves: straight, angular (direction jumps), "geometric" curve (constant
-- bend), and "free" curve (bend that varies). Only the last is a squiggle,
-- so that is what the generator produces: a centreline is built by
-- INTEGRATING A CURVATURE PROFILE, not by plotting a formula. A flat profile
-- is an arc; a rising one coils; one that changes sign is an S; one that
-- holds at zero and then slams over is a lasso.
--------------------------------------------------------------------

-- Unit arc length. `turns` is total absolute turning in revolutions, which
-- is the honest measure of how hard a mark curls; the result is rescaled to
-- the wanted size afterwards, so only the profile's SHAPE matters here.
local function integrate(shape, turns, n)
  n = n or 72
  local sum = 0
  for i = 0, n do sum = sum + math.abs(shape(i / n)) end
  if sum <= 0 then sum = 1 end
  local amp = turns * 2 * math.pi * n / sum
  local pts, x, y, a = {}, 0, 0, 0
  for i = 0, n do
    pts[#pts + 1] = { x, y }
    a = a + amp * shape(i / n) / n
    x = x + math.cos(a) / n
    y = y + math.sin(a) / n
  end
  return pts
end

-- Scale a centreline to fit a box `size` band-thicknesses across, centred on
-- the origin, so the caller can treat the mark as a disc of radius size/2
-- for placement and containment.
local function normalise(pts, size)
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for _, p in ipairs(pts) do
    if p[1] < x0 then x0 = p[1] end
    if p[1] > x1 then x1 = p[1] end
    if p[2] < y0 then y0 = p[2] end
    if p[2] > y1 then y1 = p[2] end
  end
  local sc = size / math.max(1e-6, math.max(x1 - x0, y1 - y0))
  local cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5
  for _, p in ipairs(pts) do
    p[1] = (p[1] - cx) * sc
    p[2] = (p[2] - cy) * sc
  end
  return pts
end

-- The vocabulary. Returns a centreline and a width profile in [0,1] -- the
-- pressure along the stroke, thin where the pen lifts.
local function gestureOf(r, kind)
  local d = r.sign()
  if kind == "volute" then
    -- A coil that tightens as it goes in. The snail form all over the Small
    -- Worlds lithographs and the 1937-38 gouaches.
    local p = r.range(0.82, 0.93)
    return integrate(function(u) return d / (1 - p * u) end, r.range(1.8, 2.9)),
      function(u) return 0.16 + 0.84 * (1 - u) ^ 1.2 end
  elseif kind == "hook" then
    -- Straight out of the shoulder, then a curled terminus. The commonest
    -- single mark in the ink drawings.
    return integrate(function(u) return d * u ^ 2.4 end, r.range(0.7, 1.15)),
      function(u) return 0.10 + 0.90 * (1 - u) ^ 0.9 end
  elseif kind == "whip" then
    -- The reverse: a tight curl at the start flicking out into a straight
    -- tail. Reads as speed, which is what Tempered Elan (1944) is made of.
    return integrate(function(u) return d * (1 - u) ^ 2.6 end, r.range(0.8, 1.3)),
      function(u) return 0.08 + 0.92 * (1 - u) ^ 1.4 end
  elseif kind == "ess" then
    -- Curvature crosses zero once: the calligraphic S, thin at both ends and
    -- loaded in the middle. Free Curve to the Point, 1925. Held under about
    -- 1.2 turns -- past that the two lobes close up and it stops being an S
    -- and becomes a figure eight, which is the lasso's job.
    return integrate(function(u) return d * math.sin(2 * math.pi * u) end,
      r.range(0.8, 1.2)),
      function(u) return 0.16 + 0.84 * math.sin(math.pi * u) ^ 0.6 end
  elseif kind == "wave" then
    -- Two and a half reversals -- his "wave line", but drawn short so it
    -- stays a gesture rather than becoming a border.
    return integrate(function(u) return d * math.sin(3 * math.pi * u) end,
      r.range(1.2, 1.9)),
      function(u) return 0.25 + 0.75 * math.sin(math.pi * u) ^ 0.5 end
  elseif kind == "clef" then
    -- Curls at BOTH ends turning opposite ways: the ram's-horn / treble-clef
    -- flourish of Capricious Forms, 1937.
    return integrate(function(u) return d * math.cos(2 * math.pi * u) end,
      r.range(1.9, 2.8)),
      function(u) return 0.20 + 0.80 * math.sin(math.pi * u) ^ 0.7 end
  elseif kind == "lasso" then
    -- A stalk that suddenly closes into a loop and crosses itself. Straight
    -- for a third of its length, then a full turn.
    local hold = r.range(0.26, 0.40)
    return integrate(function(u) return (u < hold) and d * 0.03 or d end,
      r.range(1.05, 1.30)),
      function(u) return 0.30 + 0.70 * math.min(1, u / 0.5) end
  else -- coil
    -- Cursive: curvature stays one side of zero but pulses, so the stroke
    -- runs through two or three loops joined by cusps.
    local m = r.int(2, 3)
    return integrate(function(u)
        return d * (0.62 + math.sin(2 * math.pi * m * u))
      end, r.range(2.0, 3.2)),
      function(u) return 0.55 + 0.45 * math.sin(math.pi * u) end
  end
end

-- Draw a centreline as a FILLED RIBBON rather than as a stroked polyline.
-- One canvas element either way, but a ribbon can change width along its
-- length, and a stroked path cannot -- hs.canvas has one strokeWidth per
-- element. Varying weight is most of what makes a mark read as drawn by a
-- hand rather than plotted, so it is worth the offsetting arithmetic.
--
-- Both offset sides go through ringPt, so a ribbon is contained exactly like
-- any other polyline, and its samples are dense enough that no edge of the
-- polygon can cut a chord across a corner.
local function ribbon(els, ring, s, t, th, rot, cl, wfn, w0, colour, alpha)
  local ca, sa = math.cos(rot), math.sin(rot)
  local n = #cl
  if n < 2 then return end
  local function put(a, b)
    return ringPt(ring, s + th * (a * ca - b * sa), t + (a * sa + b * ca), 0)
  end
  local up, dn = {}, {}
  for i = 1, n do
    local p0, p1 = cl[math.max(1, i - 1)], cl[math.min(n, i + 1)]
    local dx, dy = p1[1] - p0[1], p1[2] - p0[2]
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 1e-9 then dx, dy, d = 1, 0, 1 end
    local hw = w0 * wfn((i - 1) / (n - 1))
    up[i] = put(cl[i][1] - dy / d * hw, cl[i][2] + dx / d * hw)
    dn[i] = put(cl[i][1] + dy / d * hw, cl[i][2] - dx / d * hw)
  end
  local pts = {}
  for i = 1, n do pts[#pts + 1] = up[i] end
  for i = n, 1, -1 do pts[#pts + 1] = dn[i] end
  addPoly(els, pts, col(colour, alpha))
end

-- Shrink local paths so they fit inside a circle of radius `rad` about the
-- mark's origin.
--
-- This matters more than it looks. Placement treats a mark as a DISC of that
-- radius and positions it so the disc clears the inward limit -- but a mark
-- is not a disc, and a long thin one rotated the wrong way reaches further
-- than its half-size. Whatever pokes out gets flattened against the limit by
-- ringPt, and a comb clipped that way reads as a row of stubs rather than as
-- a comb. Bounding the box is not enough; the bounding CIRCLE is what the
-- placement arithmetic actually assumes.
--
-- Only the inward side is at stake. Marks may still hang off the outer edge,
-- where the panel crops them, which is the intended effect.
-- `lists` is an array of point lists, all scaled by the SAME factor, so a
-- bundle of strokes keeps its shape instead of having its outer members
-- squeezed harder than its inner ones.
local function fitLocal(rad, lists)
  local m = 0
  for _, L in ipairs(lists) do
    for _, p in ipairs(L) do
      local d = math.sqrt(p[1] * p[1] + p[2] * p[2])
      if d > m then m = d end
    end
  end
  if m > rad and m > 1e-9 then
    local k = rad / m
    for _, L in ipairs(lists) do
      for _, p in ipairs(L) do p[1] = p[1] * k; p[2] = p[2] * k end
    end
  end
end

-- Map a path given in mark-local coordinates (both axes in band thicknesses,
-- so the mark is not distorted) into ring space, subdividing every segment.
-- This is the ringRun rule applied in mark space: a straight local segment
-- becomes a straight CHORD on the canvas, and a chord that straddles a
-- corner cuts through the window.
local function markPath(ring, s, t, th, rot, loc, margin)
  local ca, sa = math.cos(rot), math.sin(rot)
  local pts = {}
  local function put(a, b)
    pts[#pts + 1] = ringPt(ring, s + th * (a * ca - b * sa), t + (a * sa + b * ca),
      margin)
  end
  put(loc[1][1], loc[1][2])
  for i = 2, #loc do
    local x0, y0 = loc[i - 1][1], loc[i - 1][2]
    local x1, y1 = loc[i][1], loc[i][2]
    local k = math.max(1, math.ceil(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) / 0.07))
    for j = 1, k do
      local u = j / k
      put(x0 + (x1 - x0) * u, y0 + (y1 - y0) * u)
    end
  end
  return pts
end

-- Weighted by how often each actually occurs on his paper, which is NOT how
-- one would guess. The three "alphabet" pictures -- Thirty (1937), Bagatelles
-- douces (1937), Fifteen (1938) -- are grids of isolated signs, one per cell,
-- and are effectively his own catalogue of this vocabulary; counting across
-- them, the Kleine Welten portfolio (1922) and the late Paris gouaches gives
-- the ordering below.
--
-- Two surprises worth recording, because both cut against instinct:
--
--   * COMBS, HATCH BUNDLES AND NESTED-ARC WHISKS ARE THE WORKHORSES. The
--     mark most people picture -- and the one this file reached for first --
--     is the spiral, and the spiral is RARE: two plates out of twelve in
--     Kleine Welten, one clear instance in Thirty. It is kept here at about
--     one draw in fifty, as an accent.
--   * ROUGHLY HALF HIS SHORT MARKS ARE BUILT, NOT SWEPT -- rakes, ladders,
--     tallies, ticked bands, bead chains. The free curve is the other half.
--     A vocabulary of nothing but curls would be as wrong as a vocabulary of
--     nothing but lines.
--
-- REWEIGHTED FOR GENTLE ACCENT. That painting is nearly all built marks: comb
-- ticks standing on the rules, ladders, tallies, crosshatch, dot chains. Its
-- free curves can be counted on one hand -- a yellow crescent, a blue arc, a
-- small orange flick -- so the swept half of the vocabulary is now the
-- minority here, and the tightest of them (volute, coil, lasso) are rarer
-- still, because a coiled spiral is a louder gesture than anything in this
-- picture.
local KINDS = {
  -- built marks (bundles of straight lines and arcs, carried on a curve)
  "comb", "comb", "comb", "comb", "comb", "comb",
  "ticked", "ticked", "ticked", "ticked",
  "ladder", "ladder", "ladder",
  "whisk", "whisk", "whisk",
  "hatch", "hatch", "hatch",
  "beads", "beads", "beads",
  "barb", "barb", "arcdot", "arcdot",
  "zigzag", "zigzag", "whisker",
  -- free curves (his "free curved line": bend that varies along the stroke)
  "hook", "hook", "hook",
  "ess", "ess", "wave", "wave", "clef", "whip", "lasso", "coil", "volute",
}

-- One mark. `size` is its full extent in band thicknesses -- kept small, and
-- capped by the room available. Pass t = nil to have it placed like any
-- other form (which lets it hang off the outer edge and be cropped).
local function mark(els, ring, r, s, t, size, colour, alpha, kind)
  local th = ring.thickAt(s)
  kind = kind or r.pick(KINDS)
  local half = math.min(size * 0.5, limSpan(ring, s, th) - OUT_T)
  if half <= 0.05 then return end
  if t then
    t = clampT(t, half, ring, s)
  else
    local f
    f, t = fitPlace(r, ring, s, half, 0, nil)
    if f <= 0.05 then return end
    half = f
  end
  size = half * 2
  local rot = r.range(0, math.pi * 2)
  local ca, sa = math.cos(rot), math.sin(rot)
  alpha = alpha or r.range(0.85, 1)

  -- Everything with a straight part is drawn FREEHAND. Kandinsky ruled
  -- almost nothing: his grids wobble, his crossings overshoot the form they
  -- fill, and his "parallel" bundles fan by a few degrees. Barnett on the
  -- 1940 gouaches -- he "drew most of the imaginative, rounded forms
  -- freehand, using a compass only for the circles". Delicate Tension (1923)
  -- is the exception that proves it: drawn with ruler and compasses, and
  -- noticeably the coldest thing in the group.
  local function wob(v) return v + half * r.range(-0.05, 0.05) end

  -- Rake family: a spine carrying a row of short strokes. One retracing
  -- polyline -- out along a tooth, back to the spine, on to the next -- so a
  -- seven-toothed comb costs one canvas element, not seven.
  --   comb    teeth one side, square to the spine
  --   ticked  teeth both sides (the fishbone)
  --   barb    teeth swept back and graded in length (the feather)
  --   ladder  comb plus a rail joining the tips
  if kind == "comb" or kind == "ticked" or kind == "barb" or kind == "ladder" then
    local nt = (kind == "barb") and r.int(6, 9) or r.int(5, 8)
    local sw = r.range(0.030, 0.052)
    -- A feather wants a nearly straight quill; a rake may bow, but only
    -- gently: once the spine's sag approaches the tooth length the whole
    -- thing folds up and reads as a crumpled polygon rather than as a comb.
    local bend = (kind == "barb") and r.range(-0.4, 0.4) or r.range(-0.6, 0.6)
    local lean = (kind == "barb") and r.range(0.5, 0.9) * r.sign() or 0
    local cl_, sl_ = math.cos(lean), math.sin(lean)
    local L = size * 0.8
    local loc, tips = {}, {}
    for i = 0, nt - 1 do
      local u = (nt > 1) and i / (nt - 1) or 0.5
      local x = (u - 0.5) * L
      local y = bend * L * ((u - 0.5) ^ 2 - 0.0833)
      -- Spine tangent and normal, so teeth stay square to a bent spine.
      local dy = 2 * bend * (u - 0.5)
      local nl = math.sqrt(1 + dy * dy)
      local dx1 = (-dy * cl_ + sl_) / nl
      local dy1 = (cl_ + dy * sl_) / nl
      -- Barbs are graded down the quill; comb teeth are near enough equal.
      local g = (kind == "barb") and (0.45 + 0.85 * (1 - u)) or r.range(0.86, 1.0)
      local tl = half * r.range(0.4, 0.62) * g
      loc[#loc + 1] = { x, y }
      loc[#loc + 1] = { wob(x + dx1 * tl), wob(y + dy1 * tl) }
      loc[#loc + 1] = { x, y }
      if kind == "ticked" then
        local bl = tl * r.range(0.6, 1.0)
        loc[#loc + 1] = { wob(x - dx1 * bl), wob(y - dy1 * bl) }
        loc[#loc + 1] = { x, y }
      end
      tips[#tips + 1] = { x + dx1 * tl, y + dy1 * tl }
    end
    fitLocal(half - sw * 0.5, { loc, tips })
    addPoly(els, markPath(ring, s, t, th, rot, loc, sw * 0.5), nil,
      col(colour, alpha), ring.minTh * sw, false)
    if kind == "ladder" then
      addPoly(els, markPath(ring, s, t, th, rot, tips, sw * 0.5), nil,
        col(colour, alpha), ring.minTh * sw * 0.85, false)
    end
    return
  end

  -- Nested arcs sharing a centre -- ribs, eyebrows, a rainbow. Drawn
  -- boustrophedon, each arc reversing the last, so the radial jumps between
  -- them read as a spine and the whole whisk is one element.
  if kind == "whisk" then
    local n = r.int(4, 6)
    local sw = r.range(0.029, 0.049)
    local sweep = r.range(1.5, 3.0)
    local loc = {}
    for k = 1, n do
      local rad = half * (0.28 + 0.72 * (k - 1) / math.max(1, n - 1))
      for i = 0, 12 do
        local u = (k % 2 == 0) and (1 - i / 12) or (i / 12)
        local a = -sweep * 0.5 + sweep * u
        loc[#loc + 1] = { math.cos(a) * rad, math.sin(a) * rad }
      end
    end
    fitLocal(half - sw * 0.5, { loc })
    addPoly(els, markPath(ring, s, t, th, rot, loc, sw * 0.5), nil,
      col(colour, alpha), ring.minTh * sw, false)
    return
  end

  -- Filaments radiating from a common point, hair-thin and slightly curved.
  -- Retraced back to the origin between filaments, so again one element.
  if kind == "whisker" then
    local n = r.int(4, 6)
    local sw = r.range(0.021, 0.035)
    -- Wide enough that the filaments read as a splay and not as an outline:
    -- at a narrow spread the retraced path closes up into a thin triangle.
    local spread = r.range(1.1, 2.3)
    local loc = { { 0, 0 } }
    for k = 1, n do
      local a0 = -spread * 0.5 + spread * (k - 1) / math.max(1, n - 1)
        + r.range(-0.10, 0.10)
      local len = half * r.range(0.62, 1.0)
      local bend = r.range(-0.35, 0.35)
      for i = 1, 8 do
        local u = i / 8
        local a = a0 + bend * u * u
        loc[#loc + 1] = { math.cos(a) * len * u, math.sin(a) * len * u }
      end
      for i = 7, 0, -1 do
        local u = i / 8
        local a = a0 + bend * u * u
        loc[#loc + 1] = { math.cos(a) * len * u, math.sin(a) * len * u }
      end
    end
    fitLocal(half - sw * 0.5, { loc })
    addPoly(els, markPath(ring, s, t, th, rot, loc, sw * 0.5), nil,
      col(colour, alpha), ring.minTh * sw, false)
    return
  end

  -- The angular line of Point and Line to Plane: direction jumps rather than
  -- bending. Unequal segments, or it becomes the decorative sawtooth that
  -- this theme has fallen into before.
  if kind == "zigzag" then
    local n = r.int(3, 6)
    local sw = r.range(0.034, 0.058)
    local loc = {}
    for i = 0, n do
      local u = i / n + ((i > 0 and i < n) and r.range(-0.12, 0.12) or 0)
      loc[#loc + 1] = { (u - 0.5) * size,
        ((i % 2 == 0) and 1 or -1) * half * r.range(0.45, 1.0) }
    end
    fitLocal(half - sw * 0.5, { loc })
    addPoly(els, markPath(ring, s, t, th, rot, loc, sw * 0.5), nil,
      col(colour, alpha), ring.minTh * sw, false)
    return
  end

  -- Hatch bundle: three or four short strokes, fanned a few degrees. The one
  -- mark that cannot be a single element -- the strokes must be detached --
  -- so it pays an element per stroke and is weighted accordingly.
  if kind == "hatch" then
    local nb = r.int(3, 4)
    local sw = r.range(0.027, 0.044)
    local lean = r.range(-0.35, 0.35)
    local strokes = {}
    for i = 1, nb do
      local u = (i - 0.5) / nb - 0.5
      local h = half * r.range(0.75, 1.0)
      local x = u * size * r.range(0.85, 1.0)
      strokes[i] = { { wob(x - lean * h), -h }, { wob(x + lean * h), h } }
    end
    -- Fitted as one bundle, so the outer strokes are not shrunk more than
    -- the inner ones and the fan keeps its shape.
    fitLocal(half - sw * 0.5, strokes)
    for i = 1, nb do
      addPoly(els, markPath(ring, s, t, th, rot, strokes[i], sw * 0.5),
        nil, col(colour, alpha), ring.minTh * sw, false)
    end
    return
  end

  -- Bead chain: points on an implied line, graded in size and alternating
  -- solid with open rings. The falling columns of Tempered Elan (1944), the
  -- diminishing dot line of the Last Watercolour (1944).
  if kind == "beads" then
    local n = r.int(4, 5)
    local drift = r.range(-0.35, 0.35)
    local rad = half * r.range(0.22, 0.32)
    -- Spaced at a little over a diameter, so they read as a chain rather
    -- than as unrelated dots that happen to line up.
    local reach = r.range(0.72, 1.0)
    local centres, rads = {}, {}
    for i = 1, n do
      local u = (i - 1) / math.max(1, n - 1)
      centres[i] = { (u - 0.5) * size * reach, drift * size * (u - 0.5) }
      rads[i] = rad * (1 - 0.45 * u)
    end
    fitLocal(half - rad, { centres })
    for i = 1, n do
      if rads[i] >= 0.02 then
        local p = centres[i]
        local open = r.chance(0.35)
        addDisc(els, ring, s + th * (p[1] * ca - p[2] * sa),
          t + (p[1] * sa + p[2] * ca), rads[i],
          not open and col(colour, alpha) or nil,
          open and col(colour, alpha) or nil, open and 0.035 or nil)
      end
    end
    return
  end

  -- Point and line in one gesture: a tapering arc with a point seated at its
  -- heavy end. Free Curve to the Point (1925) is the whole principle in one
  -- sheet -- a swelling free curve, some accompanying geometric arcs, and a
  -- single solid disc alone at the bottom left.
  if kind == "arcdot" then
    local d = r.sign()
    local cl = normalise(integrate(function() return d end, r.range(0.3, 0.55)),
      size * 0.92)
    local w0 = size * r.range(0.062, 0.10)
    fitLocal(half - w0 * 2.1, { cl })
    ribbon(els, ring, s, t, th, rot, cl, function(u) return 0.2 + 0.8 * (1 - u) end,
      w0, colour, alpha)
    local p = cl[1]
    addDisc(els, ring, s + th * (p[1] * ca - p[2] * sa), t + (p[1] * sa + p[2] * ca),
      w0 * r.range(1.4, 2.0), col(colour, alpha))
    return
  end

  local cl, wfn = gestureOf(r, kind)
  normalise(cl, size)
  -- Ribbon weight: heavy enough to read at a glance, light enough that a
  -- volute's coils do not merge into a disc.
  local w0 = size * r.range(0.058, 0.095)
  if kind == "volute" or kind == "coil" then w0 = size * r.range(0.044, 0.066) end
  fitLocal(half - w0, { cl })
  ribbon(els, ring, s, t, th, rot, cl, wfn, w0, colour, alpha)
end


-- The free-curve half of the vocabulary, for the one accented "hero" stroke
-- each composition is allowed.
local CURVES = { "hook", "ess", "wave", "clef", "whip", "lasso" }

-- MARK COLOUR, INVERTED.
--
-- On the slate ground marks were mostly ivory, because black sank into it,
-- and black was rationed to marks lying on a form bright enough to carry it.
-- Both polarities are real regimes of his -- ink on cream paper in the
-- drawings, white gouache on the black sheets he worked on from 1935,
-- "filaments phosphorescents de gouache blanche" in Derouet's phrase. This
-- frame is now the first one: the drawn line is dark and it is the drawing.
--
-- But dark is not the same as heavy. In Gentle Accent the ink appears ONLY as
-- hairline -- rules, ticks, stems, the odd keyline -- and never as mass, so
-- the line here organises the picture without weighing it down. The one thing
-- never allowed is a pale mark on bare paper: the ivory that carried this
-- vocabulary on slate is simply not visible now.
local function markColour(r, pal)
  if r.chance(0.62) then return INK end
  local c = pal[r.int(1, #pal)]
  if lum(c) > 0.74 then return INK end
  return c
end

--------------------------------------------------------------------
-- Signs
--
-- The vocabulary of Gentle Accent, as opposed to the vocabulary of the ink
-- drawings that `mark()` above covers. These are not gestures; they are
-- SIGNS -- flat, small, made of two or three parts, and set square to their
-- register the way letters are set on a line. Each is cheap: most cost one
-- canvas element, none costs more than about five.
--
-- All of them live in a local frame whose x runs ALONG the band in band
-- thicknesses and whose y runs ACROSS it, y = 0 on the rule, negative
-- outward (a sign "standing on" the line), positive inward ("hanging from"
-- it). There is no rotation: the alignment is the point. That is what makes a
-- run of them read as writing rather than as scatter, and it is the single
-- most distinctive thing about the painting.
--
-- Containment comes free, because every point goes through markPath (which
-- subdivides, so no local straight edge can cut a chord across a corner) or
-- through addDisc (which re-caps every circle). Nothing here needs its own
-- containment arithmetic.
--------------------------------------------------------------------

-- Hairline weight, as a fraction of the thinnest band. About 1.5pt on a 60pt
-- band, which is what the rules in the painting measure once scaled.
local HAIR = 0.026

-- Local path -> contained polyline. rot is always zero for a sign.
local function lp(ring, s, t, th, loc, margin)
  return markPath(ring, s, t, th, 0, loc, margin or 0)
end

local function stroke1(els, ring, s, t, th, loc, colour, sw, alpha)
  addPoly(els, lp(ring, s, t, th, loc, sw * 0.5), nil, col(colour, alpha or 0.95),
    ring.minTh * sw, false)
end

local function fill1(els, ring, s, t, th, loc, colour, alpha)
  addPoly(els, lp(ring, s, t, th, loc, 0), col(colour, alpha or 1))
end

-- A disc given in the sign's local frame.
local function discL(els, ring, s, t, th, x, y, rad, fill, stroke, swf)
  return addDisc(els, ring, s + th * x, t + y, rad, fill, stroke, swf)
end

-- Half disc with its flat edge on y = cy, bulging by `dir` (-1 out, +1 in).
local function halfDisc(cx, cy, w, h, dir, n)
  local p = {}
  for i = 0, n do
    local a = math.pi * (1 - i / n)
    p[#p + 1] = { cx + w * math.cos(a), cy + dir * h * math.sin(a) }
  end
  return p
end

-- How much room is left toward the window from a register at t.
local function roomIn(ring, s, t, halfPts)
  return math.max(0.02, limSpan(ring, s, halfPts) - t - HAIR)
end

-- And how much going the other way, before the panel edge crops the sign. A
-- LITTLE overhang is wanted -- his forms run off the sheet, and the outer
-- edge is the one side of this band where overspill is free -- but only a
-- little. Untamed, a cone can be 1.7 band thicknesses tall against about 0.6
-- of room, and the first rendering of these registers came out as a row of
-- stumps sawn off along the panel edge.
local function roomOut(t) return t + 0.5 + 0.06 end

local S = {}

-- Comb ticks standing on the rule. The commonest event in the painting: it
-- happens on nearly every register, usually in threes and fours.
function S.ticks(els, ring, r, s, t, th, w, pal)
  local n = r.int(3, 5)
  local h = r.range(0.16, 0.34)
  local dir = r.chance(0.78) and -1 or 1
  h = math.min(h, (dir > 0) and roomIn(ring, s, t, th * w) or roomOut(t))
  local loc = {}
  for i = 1, n do
    local x = (i - (n + 1) / 2) * (w / n)
    loc[#loc + 1] = { x, 0 }
    loc[#loc + 1] = { x, dir * h * r.range(0.82, 1.0) }
    loc[#loc + 1] = { x, 0 }
  end
  stroke1(els, ring, s, t, th, loc, INK, HAIR)
end

-- Long thin lines dropping from the rule. In the picture these fall from the
-- striped rectangle and from the dot row, and they are what makes a register
-- read as a line something is suspended from rather than as a border.
function S.fringe(els, ring, r, s, t, th, w, pal)
  local n = r.int(3, 5)
  local h = math.min(r.range(0.30, 0.62), roomIn(ring, s, t, th * w))
  local loc = {}
  for i = 1, n do
    local x = (i - (n + 1) / 2) * (w / n)
    loc[#loc + 1] = { x, 0 }
    loc[#loc + 1] = { x, h * r.range(0.7, 1.0) }
    loc[#loc + 1] = { x, 0 }
  end
  stroke1(els, ring, s, t, th, loc, r.chance(0.7) and INK or C.slate, HAIR * 0.85)
end

-- A bowl hanging under the rule with two or three ticks over it. The pink,
-- magenta and mauve half-moons along the top registers.
function S.bowl(els, ring, r, s, t, th, w, pal)
  local h = math.min(w * r.range(0.45, 0.62), roomIn(ring, s, t, th * w * 0.5))
  if h < 0.06 then return end
  fill1(els, ring, s, t, th, halfDisc(0, 0, w * 0.5, h, 1, 16), r.pick(pal))
  local n = r.int(2, 4)
  local up = math.min(h * 1.1, roomOut(t))
  local loc = {}
  for i = 1, n do
    local x = (i - (n + 1) / 2) * (w * 0.34 / n)
    loc[#loc + 1] = { x, 0 }
    loc[#loc + 1] = { x, -up * r.range(0.65, 1.0) }
    loc[#loc + 1] = { x, 0 }
  end
  stroke1(els, ring, s, t, th, loc, INK, HAIR)
end

-- The same thing turned over: a dome standing on the rule on two or three
-- short legs. The row of three at the bottom right of the painting.
function S.dome(els, ring, r, s, t, th, w, pal)
  local h = math.min(w * r.range(0.42, 0.60), roomOut(t))
  fill1(els, ring, s, t, th, halfDisc(0, 0, w * 0.5, h, -1, 16), r.pick(pal))
  local leg = math.min(h * r.range(0.5, 0.85), roomIn(ring, s, t, th * w * 0.5))
  local n = r.int(2, 3)
  local loc = {}
  for i = 1, n do
    local x = (i - (n + 1) / 2) * (w * 0.5 / n)
    loc[#loc + 1] = { x, 0 }
    loc[#loc + 1] = { x, leg }
    loc[#loc + 1] = { x, 0 }
  end
  stroke1(els, ring, s, t, th, loc, INK, HAIR)
end

-- The kidney. A crescent with a bite taken out of its back, so it reads as
-- two lobes joined by a waist -- the coral and magenta scallops on the second
-- register, and the mint one at the bottom. One filled polygon.
function S.scallop(els, ring, r, s, t, th, w, pal)
  local dir = r.chance(0.6) and 1 or -1
  local h = w * r.range(0.42, 0.58)
  h = math.min(h, (dir > 0) and roomIn(ring, s, t, th * w * 0.5) or roomOut(t))
  if h < 0.06 then return end
  local bite = r.range(0.42, 0.62)
  local n, loc = 14, {}
  for i = 0, n do
    local u = i / n
    loc[#loc + 1] = { (u - 0.5) * w, dir * h * math.sin(math.pi * u) }
  end
  for i = n, 0, -1 do
    local u = i / n
    loc[#loc + 1] = { (u - 0.5) * w, dir * h * bite * math.sin(math.pi * u) }
  end
  fill1(els, ring, s, t, th, loc, r.pick(pal))
end

-- A horseshoe: a filled half-disc with a smaller one in paper cut out of it.
-- The turquoise arches with their pale cores, third register down. Two
-- elements, and the inner one is the ground colour rather than a hole,
-- because hs.canvas cannot punch one.
function S.arch(els, ring, r, s, t, th, w, pal)
  local h = math.min(w * r.range(0.5, 0.68), roomOut(t))
  local c = pal[r.int(1, math.min(3, #pal))]
  fill1(els, ring, s, t, th, halfDisc(0, 0, w * 0.5, h, -1, 16), c)
  local k = r.range(0.38, 0.55)
  fill1(els, ring, s, t, th, halfDisc(0, 0, w * 0.5 * k, h * k, -1, 12),
    r.chance(0.55) and PAPER or C.rose)
end

-- A narrow cone standing on the rule, point up or down. Teal, blue, orange
-- and yellow ones stud the top two registers.
function S.cone(els, ring, r, s, t, th, w, pal)
  local up = r.chance(0.7)
  local h = w * r.range(1.0, 1.7)
  h = math.min(h, up and roomOut(t) or roomIn(ring, s, t, th * w * 0.5))
  if h < 0.08 then return end
  local d = up and -1 or 1
  local narrow = r.range(0.25, 0.5)
  fill1(els, ring, s, t, th,
    { { -w * 0.5, 0 }, { w * 0.5, 0 }, { w * 0.5 * narrow * d, d * h } },
    r.pick(pal))
end

-- A pointed oval standing upright. The teal and blue leaves beside the arches.
function S.lens(els, ring, r, s, t, th, w, pal)
  local h = math.min(w * r.range(1.3, 2.0), 0.9)
  local top = -math.min(h * r.range(0.55, 0.8), roomOut(t))
  local bot = math.min(h + top, roomIn(ring, s, t, th * w * 0.5))
  if bot - top < 0.1 then return end
  local n, loc = 10, {}
  for i = 0, n do
    local u = i / n
    loc[#loc + 1] = { w * 0.5 * math.sin(math.pi * u) ^ 0.75, top + (bot - top) * u }
  end
  for i = n, 0, -1 do
    local u = i / n
    loc[#loc + 1] = { -w * 0.5 * math.sin(math.pi * u) ^ 0.75, top + (bot - top) * u }
  end
  fill1(els, ring, s, t, th, loc, r.pick(pal))
end

-- A row of equal dots strung on the rule. Twice in the painting -- salmon
-- dots on the left, orange ones on the right -- and instantly recognisable,
-- so it is allowed once per composition and weighted accordingly (it is the
-- most expensive sign here, one element per dot).
function S.dots(els, ring, r, s, t, th, w, pal)
  local n = r.int(4, 6)
  local rad = w / n * r.range(0.30, 0.40)
  local c = r.pick(pal)
  for i = 1, n do
    discL(els, ring, s, t, th, (i - (n + 1) / 2) * (w / n), 0, rad, col(c, 1))
  end
end

-- A rhombus split along its horizontal diagonal into two colours. Four of
-- them hang off the registers; they are the sharpest thing in the picture.
function S.diamond(els, ring, r, s, t, th, w, pal)
  local up = math.min(r.range(0.30, 0.55), roomOut(t))
  local dn = math.min(r.range(0.30, 0.55), roomIn(ring, s, t, th * w * 0.5))
  local a, b = pal[r.int(1, #pal)], pal[r.int(1, #pal)]
  fill1(els, ring, s, t, th, { { -w * 0.5, 0 }, { 0, -up }, { w * 0.5, 0 } }, a)
  fill1(els, ring, s, t, th, { { -w * 0.5, 0 }, { 0, dn }, { w * 0.5, 0 } }, b)
end

-- A small flat rectangle sitting on the rule, sometimes ruled through with
-- vertical hairlines: the orange striped panel at the top right, the yellow
-- and salmon and pink ones through the middle.
function S.rect(els, ring, r, s, t, th, w, pal)
  local up = math.min(r.range(0.24, 0.46), roomOut(t))
  local dn = math.min(r.range(0.0, 0.3), roomIn(ring, s, t, th * w * 0.5))
  local x0, x1 = -w * 0.5, w * 0.5
  fill1(els, ring, s, t, th,
    { { x0, -up }, { x1, -up }, { x1, dn }, { x0, dn } }, r.pick(pal))
  if r.chance(0.45) then
    local n = r.int(3, 5)
    local loc = {}
    for i = 1, n do
      local x = x0 + (x1 - x0) * i / (n + 1)
      loc[#loc + 1] = { x, -up * 1.05 }
      loc[#loc + 1] = { x, dn * 1.05 }
      loc[#loc + 1] = { x, -up * 1.05 }
    end
    stroke1(els, ring, s, t, th, loc, INK, HAIR * 0.8)
  end
end

-- A stack of short parallel rules, drawn boustrophedon so the whole stave is
-- one element. The yellow-and-ink fan beside the teal blob.
function S.stave(els, ring, r, s, t, th, w, pal)
  local n = r.int(4, 6)
  local gap = r.range(0.055, 0.085)
  local top = -math.min(gap * (n - 1) * r.range(0.3, 0.8), roomOut(t) - gap * n)
  local loc = {}
  for i = 0, n - 1 do
    local y = top + i * gap
    local hw = w * 0.5 * r.range(0.7, 1.0)
    if i % 2 == 0 then
      loc[#loc + 1] = { -hw, y }; loc[#loc + 1] = { hw, y }
    else
      loc[#loc + 1] = { hw, y }; loc[#loc + 1] = { -hw, y }
    end
  end
  stroke1(els, ring, s, t, th, loc, r.chance(0.65) and INK or r.pick(pal), HAIR * 0.85)
end

-- The battlement: the rule itself steps up and down. Drawn in umber in the
-- painting, with tick clusters standing on the upper treads.
function S.crenel(els, ring, r, s, t, th, w, pal)
  local n = r.int(3, 5)
  local h = r.range(0.14, 0.26)
  local loc, x = { { -w * 0.5, 0 } }, -w * 0.5
  local step = w / n
  for i = 1, n do
    local y = (i % 2 == 0) and 0 or -h
    loc[#loc + 1] = { x, y }
    x = x + step
    loc[#loc + 1] = { x, y }
  end
  loc[#loc + 1] = { x, 0 }
  stroke1(els, ring, s, t, th, loc, r.chance(0.5) and C.umber or INK, HAIR)
end

-- Fine crosshatch. Two elements: the verticals retraced along a bottom rail,
-- the horizontals along a left one.
function S.grid(els, ring, r, s, t, th, w, pal)
  local up = math.min(r.range(0.24, 0.42), roomOut(t))
  local nv, nh = r.int(3, 5), r.int(3, 4)
  local c = r.chance(0.5) and INK or C.teal
  local v = {}
  for i = 0, nv do
    local x = -w * 0.5 + w * i / nv
    v[#v + 1] = { x, 0 }; v[#v + 1] = { x, -up }; v[#v + 1] = { x, 0 }
  end
  stroke1(els, ring, s, t, th, v, c, HAIR * 0.75)
  local hz = {}
  for i = 0, nh do
    local y = -up * i / nh
    hz[#hz + 1] = { -w * 0.5, y }; hz[#hz + 1] = { w * 0.5, y }
    hz[#hz + 1] = { -w * 0.5, y }
  end
  stroke1(els, ring, s, t, th, hz, c, HAIR * 0.75)
end

-- A disc raised over the rule on a stalk, often with something under it. The
-- blue and magenta discs on stems along the top register.
function S.stemdisc(els, ring, r, s, t, th, w, pal)
  local rad = w * r.range(0.28, 0.40)
  local lift = -math.min(rad + r.range(0.10, 0.26), math.max(0.05, roomOut(t) - rad))
  stroke1(els, ring, s, t, th, { { 0, 0 }, { 0, lift } }, INK, HAIR)
  discL(els, ring, s, t, th, 0, lift, rad, col(r.pick(pal), 1))
end

-- CONCENTRIC CIRCLES, AS A SIGN. The user's favourite motif, and the reason
-- it is here in this size rather than only as the big `target` motif: in
-- Gentle Accent the concentric circles are small and take their turn among
-- everything else -- the magenta disc with its blue core, the green disc
-- inside the yellow square, the pink halo round the arch. Two or three rings,
-- flat, no glow, sometimes a paper core so it reads as a washer.
function S.rings(els, ring, r, s, t, th, w, pal)
  -- Capped at 0.40 of a band thickness in radius, so a ring sign is never
  -- wider than the band it sits in and can never be cropped by the panel.
  local rad = math.min(w * r.range(0.42, 0.58), 0.40)
  local n = r.int(2, 3)
  local a = pal[r.int(1, math.min(3, #pal))]
  local b = pal[r.int(1, #pal)]
  local ty = -math.min(rad * r.range(0.0, 0.7), math.max(0, roomOut(t) - rad))
  local f, ct = discL(els, ring, s, t, th, 0, ty, rad, col(a, 1),
    r.chance(0.25) and col(INK, 0.9) or nil, HAIR)
  if f <= 0.02 then return end
  local rr = f
  for i = 2, n do
    rr = rr * ((i == n) and r.range(0.34, 0.5) or r.range(0.6, 0.74))
    if rr < 0.015 then return end
    local c = (i == n and r.chance(0.45)) and PAPER or mix(a, b, (i - 1) / (n - 1))
    discL(els, ring, s, ct, th, 0, 0, rr, col(c, 1))
  end
end

-- Which signs, and how often. Weighted the way they actually occur across the
-- registers of the painting: ticks and bowls and cones everywhere, dot rows
-- and crenellations twice each in the whole canvas.
local SIGN_KINDS = {
  "ticks", "ticks", "ticks", "ticks", "ticks",
  "bowl", "bowl", "bowl", "bowl",
  "cone", "cone", "cone", "cone",
  "rings", "rings", "rings", "rings",
  "dome", "dome", "dome",
  "scallop", "scallop", "scallop",
  "fringe", "fringe", "fringe",
  "rect", "rect", "rect",
  "arch", "arch",
  "stemdisc", "stemdisc",
  "lens", "lens",
  "stave", "stave",
  "diamond", "diamond",
  "grid",
  "crenel",
  "dots",
}

--------------------------------------------------------------------
-- Motifs
--
-- What is left of the old dark-ground vocabulary. `fan`, `triad` and
-- `checker` have gone: their jobs -- nested arcs, an interpenetrating
-- triangle, a small grid -- are done better and far more cheaply by S.arch,
-- S.cone/S.diamond and S.grid, which are the same ideas as this painting
-- actually draws them. What remains is the concentric target and the
-- overlapping cluster, because concentric circles are the point.
--------------------------------------------------------------------

local N = {}

-- Small discs drifting off one flank of a parent -- the three teal discs of
-- decreasing size on the third register are exactly this.
local function satellites(els, ring, r, s, t, R, n, a, pal)
  local th = ring.thickAt(s)
  local d = R * r.range(1.15, 1.5)
  for i = 1, n do
    local rad = R * r.range(0.16, 0.34) * (1 - 0.1 * i)
    if rad < 0.02 then return end
    local c = r.pick(pal)
    local f, ct = addDisc(els, ring, s + th * d * math.cos(a), t + d * math.sin(a),
      rad, col(c, 1))
    if f > 0.07 and r.chance(0.28) then
      addDisc(els, ring, s + th * d * math.cos(a), ct, f * r.range(0.36, 0.5),
        col(lum(c) < 0.55 and PAPER or INK, 1))
    end
    d = d + R * r.range(0.45, 0.85)
    a = a + r.range(-0.25, 0.25)
  end
end

-- Graded ring colours. Bands step between two anchors from the scheme rather
-- than being picked at random, and the gradient RUNS THE OTHER WAY FROM THE
-- DARK VERSION. On slate the bands lightened outward, so a target dissolved
-- into its halo; on paper that is backwards, because the light end has
-- nowhere to go and the form loses its edge exactly where it needs one. Here
-- the deeper anchor sits at the rim.
--
-- The core is often the paper itself, which reads as a hole punched through
-- the form rather than as a pale disc, since it is ringed by colour on every
-- side. That is the one place a near-white is safe on a near-white ground.
local function ringColours(r, n, pal)
  local a = pal[r.int(1, math.min(3, #pal))]
  local b = pal[r.int(1, #pal)]
  if b == a then b = pal[(r.int(1, #pal) % #pal) + 1] end
  if r.chance(0.75) and lum(a) > lum(b) then a, b = b, a end
  local out = {}
  for i = 1, n do
    out[i] = mix(a, b, (n > 1) and (i - 1) / (n - 1) or 0)
  end
  if n >= 4 and r.chance(0.4) then out[r.int(2, n - 1)] = pal[#pal] end
  if r.chance(0.6) then out[n] = PAPER end
  return out
end

-- THE motif. A concentric target, slightly eccentric so it reads as painted
-- rather than machined.
--
-- SIZE, AND WHY NOTHING IS CROPPED ANY MORE. These used to run to 0.92 of a
-- band thickness in RADIUS -- nearly two thicknesses across -- and were
-- biased outboard, so the typical target was a huge disc with a third of it
-- sliced off by the panel edge. On the slate ground that read as a circle
-- passing behind the frame. On paper it is a flat lump wedged against the
-- edge, and a ring of them was the loudest thing wrong with this theme.
--
-- A minority of deliberate crops was kept at first, on the argument that his
-- circles run off his canvases. Rendered against the new vocabulary that
-- argument collapses: beside forty small signs written along rules, a cropped
-- disc does not read as a detail crop of something larger, it reads as
-- LEFTOVER -- a survival from the previous design that nobody removed. Gentle
-- Accent settles it anyway. Its circles are small, whole, and take their turn
-- among the other signs; not one of them touches an edge of the canvas. So
-- there is no crop branch here at all, and the outer edge is now used only
-- for the modest overhang `roomOut` allows.
function N.target(els, ring, r, s, scale, pal, tr)
  local th = ring.thickAt(s)
  local frac, t = fitPlace(r, ring, s, 0.13 + 0.21 * scale, 0, nil, true)
  if tr then t = clampT(tr, frac, ring, s) end
  if frac <= 0.04 then return end

  local n = math.max(2, math.min(5, math.floor(frac / 0.11) + 2))
  local cols = ringColours(r, n, pal)
  -- An ink hairline round the outside now and then. Not an outline in the
  -- On White II sense -- there is no heavy contour anywhere in Gentle
  -- Accent -- but several of its discs do carry a drawn edge.
  local key = r.chance(0.3)

  local w, acc = {}, 0
  for i = 1, n do w[i] = r.range(0.65, 1.45); acc = acc + w[i] end
  local edges, run = {}, 0
  for i = 1, n do run = run + w[i]; edges[i] = 1 - run / acc end

  local ex, ey = r.range(-0.14, 0.14), r.range(-0.14, 0.14)
  local prev = math.huge
  for i = 1, n do
    local rad = (i == 1) and frac or (frac * edges[i - 1])
    if rad > 0.012 and rad < prev then
      local k = (i - 1) / n
      addDisc(els, ring, s + th * ex * k * (frac - rad),
        t + ey * k * (frac - rad), rad, col(cols[i], 1),
        (i == 1 and key) and col(INK, 0.9) or nil,
        (i == 1 and key) and HAIR or nil)
      prev = rad
    end
  end

  if scale > 0.6 and r.chance(0.5) then
    satellites(els, ring, r, s, t, frac, r.int(1, 3), r.range(0, math.pi * 2), pal)
  end

  return t, frac
end

-- A chain of discs of graded size, overlapping so their colours mix.
--
-- Transparency is dialled right back for paper. At alpha 0.6 on slate the
-- overlaps deepened; at alpha 0.6 on paper every disc turns into a pastel of
-- itself and the cluster goes chalky in the bad sense. Kandinsky's overlaps
-- here are not tints -- where two shapes cross he paints a third, definite
-- colour -- so these are near-opaque and only the seam mixes.
function N.cluster(els, ring, r, s, scale, pal, tr)
  local th = ring.thickAt(s)
  local big, t = fitPlace(r, ring, s, 0.13 + 0.24 * scale, 0, nil, true)
  if tr then t = clampT(tr, big, ring, s) end
  if big <= 0.05 then return end

  local a = r.range(0, math.pi * 2)
  local ss, tt, rad = s, t, big
  for i = 1, r.int(2, 4) do
    local c = (i == 1) and pal[1] or pal[r.int(1, #pal)]
    local f, ct = addDisc(els, ring, ss, tt, rad, col(c, r.range(0.86, 0.96)))
    if i == 1 and f > 0.09 and r.chance(0.7) then
      addDisc(els, ring, ss, ct, f * r.range(0.34, 0.5),
        col(r.chance(0.6) and PAPER or pal[2], 1))
    end
    local step = rad * r.range(0.85, 1.3) -- overlap, not a row of beads
    ss = ss + th * step * math.cos(a)
    tt = tt + step * math.sin(a)
    rad = rad * r.range(0.55, 0.8)
    a = a + r.range(-0.45, 0.45)
    if rad < 0.03 then return t, big end
  end

  return t, big
end

--------------------------------------------------------------------
-- Composition
--------------------------------------------------------------------

-- REGISTERS. Where the events go, and the largest structural change here.
--
-- The old scheme placed three to six GROUPS of two to four touching discs.
-- The band is 95 to 105 band thicknesses round, and a group of touching discs
-- is about three thicknesses wide, so four fifths of the perimeter was bare
-- and the few events landed on one or two edges -- the frame read as a
-- handful of blobs with two sides doing nothing. Rendered, that is exactly
-- what it looked like.
--
-- Gentle Accent gives the fix. Its events are not clumps, they are LINES:
-- long thin rules with a run of small signs written along them. A rule five
-- band thicknesses long carrying five signs covers the same perimeter as
-- three of the old groups at a similar element cost, and it puts something on
-- every edge while still leaving one long silence, because the gap weights
-- stay lopsided and one gap is forced to zero so two registers stack.
--
-- Registers are laid out PER EDGE, not by walking round the perimeter, and
-- that is the second thing this section had to learn.
--
-- Walking round with lopsided gaps -- the obvious way, and the way the old
-- groups worked -- does place registers all the way round, but it has no idea
-- where the corners are. A single wide gap landing on one of the two SHORT
-- edges empties that edge completely, because a short edge is only about
-- seventeen band thicknesses long and a wide gap is fifteen. Rendered, the
-- result was one edge crowded and the one opposite it bare, which reads as an
-- accident rather than as a decision. Silence has to be chosen, not fallen
-- into.
--
-- So the four straight runs are enumerated from the ring, registers are
-- allotted to them in proportion to length with a floor of two each, and the
-- lopsided gaps are then distributed WITHIN each edge. Every edge is
-- guaranteed a couple of events; the long silences still happen, but they
-- happen inside an edge where they read as spacing.
--
-- It also means a register is built on a straight to begin with, so it never
-- turns a corner -- a rule that follows the frame round a corner is the one
-- thing this theme has already been told off for. trimStraight survives as a
-- safety net rather than as the mechanism.
local function registers(r, ring, th)
  local runs = {}
  local total = 0
  for _, p in ipairs(ring.pieces) do
    if p.kind == "line" then
      runs[#runs + 1] = { s0 = p.s0, len = p.len }
      total = total + p.len
    end
  end
  if #runs == 0 then return {} end

  local ng = math.floor(ring.total / (th * 10.0) + 0.5)
  if ng < 6 then ng = 6 end
  if ng > 11 then ng = 11 end

  local gs = {}
  for _, u in ipairs(runs) do
    local k = math.max(2, math.floor(ng * u.len / total + 0.5))
    -- Keep clear of both corners.
    local pad = th * 0.6
    local avail = math.max(th, u.len - pad * 2)

    -- Short enough that a run of four or five signs actually FILLS the rule.
    -- At eight band thicknesses the signs ran out two thirds of the way along
    -- and every register trailed off into a bare tail, which reads as an
    -- unfinished line rather than as silence.
    local lens, span = {}, 0
    for j = 1, k do lens[j] = th * r.range(3.0, 6.0); span = span + lens[j] end
    -- Never let the rules fill more than about two thirds of an edge.
    if span > avail * 0.66 then
      local sc = avail * 0.66 / span
      for j = 1, k do lens[j] = lens[j] * sc end
      span = span * sc
    end

    -- k+1 gaps across the edge, lopsided, and one of the interior ones pulled
    -- almost shut so a pair of registers stacks the way they do in the
    -- painting.
    local W, w, sum = { 0.5, 0.7, 1.0, 1.4 }, {}, 0
    for j = 1, k + 1 do w[j] = r.pick(W) end
    if k >= 2 then w[r.int(2, k)] = 0.1 end
    for j = 1, k + 1 do sum = sum + w[j] end
    if sum <= 0 then sum = 1 end

    local free = math.max(0, avail - span)
    local s = u.s0 + pad
    for j = 1, k do
      s = s + free * w[j] / sum
      gs[#gs + 1] = { s = s, len = lens[j] }
      s = s + lens[j]
    end
  end

  -- The gap AFTER each register, which is what the lone signs at the end of
  -- the composition look at when they hunt for the quietest stretches.
  table.sort(gs, function(a, b) return a.s < b.s end)
  for i = 1, #gs do
    local nxt = gs[i % #gs + 1]
    local d = nxt.s - (gs[i].s + gs[i].len)
    if d < 0 then d = d + ring.total end
    gs[i].gap = d
  end
  return gs
end

-- Pull a run back onto a single straight stretch of the band. Returns a
-- possibly shorter (s, len), or nil if there is no usable straight here.
local function trimStraight(ring, s0, len, th)
  -- Search a window half a register wider each way, so a run that happens to
  -- land on a corner SLIDES OFF IT rather than being dropped. Dropping was
  -- the first thing tried and it is much worse: four corners' worth of
  -- registers went missing and whole edges of the frame came out bare.
  local a0, len0 = s0 - len * 0.5, len * 2.0
  local step = th * 0.2
  local n = math.max(4, math.ceil(len0 / step))
  local best0, bestN, cur0, curN = nil, -1, nil, 0
  for i = 0, n do
    local s = a0 + len0 * i / n
    if ring.limitAt(s) >= STRAIGHT_LIMIT - 0.005 then
      if not cur0 then cur0, curN = i, 0 else curN = curN + 1 end
      if curN > bestN then best0, bestN = cur0, curN end
    else
      cur0, curN = nil, 0
    end
  end
  if not best0 then return nil end
  local a = a0 + len0 * best0 / n
  local b = math.min(a0 + len0 * (best0 + bestN) / n, a + len)
  if b - a < th * 1.6 then return nil end
  -- Centre the register in the straight it found, so it is not always flush
  -- against a corner.
  local slack = (b - a) - math.min(len, b - a)
  return a + slack * 0.5, math.min(len, b - a)
end

-- Hard caps. The element count drives redraw cost, and this frame is redrawn
-- on every screen, gap or theme change. MAX_SIGNS bounds the work before it
-- happens; BUDGET is the backstop that stops a composition mid-register if it
-- still overruns.
-- Hard caps. The element count drives redraw cost, and this frame is redrawn
-- on every screen, gap or theme change.
--
-- RBUDGET is a reservation, not a second backstop. The registers are drawn
-- first and will happily eat the whole allowance -- measured at a mean of 99
-- out of 99, which meant the drawn marks, the hero curve and the lone signs
-- in the silences never ran at all on most seeds. Stopping the register phase
-- early keeps about fifteen elements back for them.
local MAX_SIGNS = 40
local RBUDGET = 84
local BUDGET = 100

return function(ctx)
  local ring = buildRing(ctx.W, ctx.H, ctx.ix, ctx.iy, ctx.iw, ctx.ih, ctx.ox, ctx.oy)
  local r = newRng(ctx.seed or 3)
  local els = {}
  local P = ring.total
  local TH = ring.thickAt(0)

  local pal = SCHEMES[r.int(1, #SCHEMES)]

  local gs = registers(r, ring, TH)
  local ng = #gs

  -- GROUND. Two or three very faint tinted clouds, laid before anything else
  -- and deliberately NOT under the signs -- see `bloom`. The canvas of Gentle
  -- Accent breathes; a flat field would not. Everything else about the ground
  -- is left alone, which is most of the picture.
  local tints = { C.rose, C.salmon, C.sky, C.slate, C.mint }
  for _ = 1, r.int(2, 3) do
    local g = gs[r.int(1, ng)]
    bloom(els, ring, g.s + g.len + g.gap * r.range(0.15, 0.75),
      r.range(-0.3, 0.1), r.range(1.1, 2.0), r.pick(tints), r.range(0.07, 0.13))
  end

  -- One register leads the frame; another, roughly opposite, answers it.
  local dom = r.int(1, ng)
  local sec = ((dom - 1 + math.floor(ng / 2)) % ng) + 1

  -- Signs are rationed PER REGISTER, not first come first served. Drawing
  -- them in order of s and stopping at a global cap starved whichever edge
  -- happened to come last: seed 23 put three registers along the top and left
  -- the entire right-hand edge bare, not because the registers were not
  -- placed there but because the allowance had run out before the loop
  -- reached them.
  local quota = math.max(2, math.floor(MAX_SIGNS / ng))
  -- A RUNNING allowance, not a single global one. With one cap for the whole
  -- register phase the last two registers in s-order always came up empty --
  -- measured on seed 23, where registers 7 and 8 (a whole edge and a half)
  -- got a rule and nothing else. Spending no more than gi/ng of the
  -- allowance by the time register gi is finished spreads it evenly, with a
  -- few elements of slack so a register that wants a big sign can have one.
  local usedDots = false
  local anchors = {}

  for gi = 1, ng do
    local g = gs[gi]
    local rs, rlen = trimStraight(ring, g.s, g.len, TH)
    if rs and #els < RBUDGET then
      -- The rule. A hairline, in ink or in one of the warm darks the painting
      -- rules its registers with. It is the ONE long form in the theme, and
      -- it is allowed to be long precisely because it never turns a corner
      -- and never wanders: a straight ruled line reads as a stave, whereas
      -- the zigzag that used to ride the band read as window trim.
      -- The rule sits a little INBOARD of centre, because the signs mostly
      -- stand outward from it. Placed on centre they were sawn off by the
      -- panel edge -- and along the top edge by the menu bar -- so half the
      -- vocabulary arrived as stumps.
      local tr = r.range(0.0, 0.18)
      tr = math.min(tr, limSpan(ring, rs + rlen * 0.5, rlen * 0.5) - 0.20)
      local rc = r.chance(0.62) and INK or (r.chance(0.5) and C.umber or C.brick)
      local over = TH * r.range(0.2, 0.8)
      addPoly(els, ringRun(ring, rs - over, tr, rs + rlen + over, tr, HAIR * 0.5),
        nil, col(rc, 0.95), ring.minTh * HAIR * 1.15, false)

      -- Signs written along it. The pitch is derived from how many signs this
      -- register is allowed and how long it is, rather than accumulated from
      -- the width of each sign as it is drawn. Accumulating was the first
      -- attempt and it consistently front-loads: the run stops when the count
      -- runs out, wherever along the rule that happens to be, and every
      -- register ends in a bare tail that reads as an unfinished line. Fixing
      -- the pitch and jittering it hard keeps the clustering -- two or three
      -- almost touching, then a space -- while guaranteeing that the last
      -- sign lands near the end of the rule.
      local share = math.floor(RBUDGET * gi / ng) + 5
      local nmax = quota + r.int(-1, 2)
      local x = r.range(0.03, 0.10)
      local pitch = (0.96 - x) / nmax
      -- Sized so neighbours touch or overlap slightly rather than collide.
      local wmax = math.max(0.4, math.min(1.0, pitch * rlen / TH * 1.15))
      for _ = 1, nmax do
        if x > 0.97 or #els >= share then break end
        local w = r.range(wmax * 0.6, wmax)
        local kind = r.pick(SIGN_KINDS)
        if kind == "dots" then
          if usedDots then kind = "ticks" else usedDots = true; w = w * 1.4 end
        end
        local ss = rs + rlen * x
        S[kind](els, ring, r, ss, tr, ring.thickAt(ss), w, pal)
        x = x + pitch * r.range(0.55, 1.45)
      end

      -- The concentric circles. The leading register carries a larger one; a
      -- couple of others get a smaller one or an overlapping cluster. They
      -- sit ON the rule, like everything else.
      if #els < share + 5 then
        local scale = (gi == dom) and 1.0
          or (gi == sec and r.range(0.7, 0.85) or r.range(0.45, 0.7))
        if gi == dom or gi == sec or r.chance(0.5) then
          local fn = r.chance(0.72) and N.target or N.cluster
          local cs = rs + rlen * r.range(0.15, 0.85)
          local mt, mf = fn(els, ring, r, cs, scale, pal, tr)
          if mf and mf > 0.06 then
            anchors[#anchors + 1] = { s = cs, t = mt, R = mf, g = gi }
          end
        end
      end
    end
  end

  -- THE DRAWN MARKS. The calligraphic vocabulary of the ink drawings, kept
  -- from the previous version and still the right thing -- Gentle Accent has
  -- comb ticks and tallies all over it, and one or two free curves.
  --
  -- SIZE FLOOR, RAISED. It used to be half a band thickness, about 30pt on a
  -- 60pt band, and at that size a comb's teeth are two points apart: the mark
  -- degenerated into a speck and the whole reason for replacing the long
  -- lines was lost. Rendered, they did not register at all. These now start
  -- near a whole band thickness, and are drawn with a heavier pen.
  local perGroup = {}
  for _, a in ipairs(anchors) do
    if not perGroup[a.g] or a.R > perGroup[a.g].R then perGroup[a.g] = a end
  end
  for gi = 1, ng do
    local a = perGroup[gi]
    if a and #els < BUDGET and r.chance(0.7) then
      local ang = r.range(0, math.pi * 2)
      local size = math.max(0.8, math.min(1.5, a.R * r.range(1.8, 3.0)))
      local d = a.R + size * 0.5 * r.range(0.5, 0.8)
      local th = ring.thickAt(a.s)
      mark(els, ring, r, a.s + th * d * math.cos(ang), a.t + d * math.sin(ang),
        size, markColour(r, pal), nil)
    end
  end

  -- One accented "hero" curve per composition, larger than the rest and laid
  -- over the leading register. He gives each picture exactly one privileged
  -- free line -- Free Curve to the Point (1925) is the extreme case, where it
  -- is nearly the entire picture; in Gentle Accent it is the pale yellow
  -- crescent at the bottom.
  if #els < BUDGET then
    local a = perGroup[dom] or anchors[1]
    if a then
      local ang = r.range(0, math.pi * 2)
      local size = math.min(1.7, math.max(1.0, a.R * r.range(2.2, 3.2)))
      local th = ring.thickAt(a.s)
      mark(els, ring, r, a.s + th * a.R * 0.7 * math.cos(ang),
        a.t + a.R * 0.7 * math.sin(ang), size,
        markColour(r, pal), r.range(0.85, 0.95), r.pick(CURVES))
    end
  end

  -- Out in the silence: one or two lone signs, and a lone mark. A single form
  -- alone on bare ground is as much his signature as any cluster -- but the
  -- WIDEST gap of all stays completely empty, because that is what makes the
  -- rest of the frame read.
  local order = {}
  for i = 1, ng do order[i] = i end
  table.sort(order, function(a, b) return gs[a].gap > gs[b].gap end)

  for k = 2, math.min(4, ng) do
    if #els >= BUDGET then break end
    local g = gs[order[k]]
    local ss = g.s + g.len + g.gap * r.range(0.3, 0.7)
    if r.chance(0.8) then
      -- Placed at a register's t even though there is no register here: a
      -- lone sign still has to sit at the height the others sit at, or it
      -- reads as debris. Sizing it through fitPlace instead put several of
      -- them half off the panel edge.
      local t = math.min(r.range(0.0, 0.16),
        limSpan(ring, ss, ring.thickAt(ss)) - 0.24)
      local kind = r.pick(SIGN_KINDS)
      if kind == "dots" then kind = "rings" end
      S[kind](els, ring, r, ss, t, ring.thickAt(ss), r.range(0.5, 0.8), pal)
    end
  end

  for k = 2, math.min(3, ng) do
    if #els >= BUDGET then break end
    if r.chance(0.5) then
      local g = gs[order[k]]
      mark(els, ring, r, g.s + g.len + g.gap * r.range(0.25, 0.75), nil,
        r.range(0.9, 1.4), markColour(r, pal), nil)
    end
  end

  return els
end
