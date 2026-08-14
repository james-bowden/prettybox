--------------------------------------------------------------------
-- kandinsky-gentle-accent -- GENTLE ACCENT (1934), signs drifting along the staves.
--
-- The anchor is the Paris-period canvas, not the Bauhaus ones: a warm pale
-- cream ground, softly mottled, carrying a vocabulary of small biomorphic
-- SIGNS -- domes on stems, scallops and kidneys, bicolour lozenges, rows of
-- dots, combs, nested arches, little striped rectangles -- arranged along
-- fine horizontal RULES, like marks written on staves.
--
-- That last observation is the whole design. A frame band IS a register: a
-- long thin horizontal strip that things can sit on, hang from, and travel
-- along. Everything else here follows from taking that seriously.
--
--   * The rules are STATIC. They are the staves; the signs move on them.
--     They follow the ring exactly, bending around corners, because they are
--     built once and never transformed -- which is also why they are free
--     (see the cost model below: a static element costs no writes at all).
--   * Signs drift mostly along s, at a t held near their register by a weak
--     spring, so the frame reads as writing rather than as a lava lamp.
--   * The palette is CHALKY, not saturated. Dusty pink, peach, coral, salmon,
--     turquoise, teal, mint, lilac, pale yellow, muted brick, olive. There is
--     no cadmium/vermilion/cobalt punch in this painting; the strongest notes
--     are matte. Values were sampled from the canvas and lifted to sit on a
--     near-white ground.
--   * BLACK IS A HAIRLINE, NEVER A MASS. The rules, the outlines around the
--     lozenges and arches, the stems: all fine dark lines. Nothing is a black
--     disc.
--   * Concentric circles remain, softer and smaller than before, sitting
--     among the signs rather than dominating as glowing targets.
--
-- The "no long forms dragged around corners" rule still holds for anything
-- that MOVES -- a moving form is a rigid stamp and cannot bend. The static
-- rules are exempt precisely because they are sampled along the ring at build
-- time, vertex by vertex, exactly as ../kandinsky-minimal/ does it. They also
-- stay hairlines and never span more than a fraction of the perimeter, so the
-- frame never turns into a UI outline.
--
-- Placement is in ring coordinates (s, t):
--   s  distance along the band's centre line, wrapping at the perimeter
--   t  position across the band, -0.5 outer edge .. +0.5 inner edge
-- Local geometry is oriented so that +x runs along the band and +y points
-- INWARD, toward the window, on all four edges. So a sign "stands on" a rule
-- by bulging toward -y and hanging stems toward +y, and that reading survives
-- corners for free.
--
--------------------------------------------------------------------
-- THE COST MODEL -- READ THIS BEFORE ADDING ANYTHING AT ALL
--
-- Measured directly, with probe.lua, against a running Hammerspoon:
--
--        ms per frame  =  2.05  +  0.652 x TOTAL ELEMENTS ON THE CANVAS
--        CPU %         =  fps x ms-per-frame / 10
--
-- Read that carefully, because it is not what anyone expects:
--
--   * The cost is per REDRAW, and ANY mutation redraws the WHOLE canvas.
--     Writing one attribute costs the same as writing eighty-five (36.7ms vs
--     36.8ms, measured).
--   * Therefore a STATIC ELEMENT COSTS EXACTLY AS MUCH AS A MOVING ONE. There
--     is no free layer. This file used to be built around the opposite
--     belief and it was simply wrong.
--   * Canvas AREA is irrelevant. Full screen, half, quarter, a 1920x60 band
--     and a 400x200 box all cost the same to redraw -- 9.6 to 10.1 ms with
--     twelve elements, across a twenty-five-fold range of surface. Splitting
--     the frame into four edge canvases was measured directly and does not
--     help: it costs the 2.05ms fixed term once per canvas redrawn.
--   * wantsLayer(true) changes nothing (9.74 vs 10.09 ms).
--   * A HIDDEN canvas is free: 0.65 ms/frame with sixty elements. The cost is
--     genuinely the drawing, and only when the canvas is on screen.
--   * VERTICES cost too. Twenty 400-vertex polylines cost 35.9 ms against
--     14.8 ms for twenty circles. Long sampled runs are expensive, which is
--     why the rules here sit on STRAIGHT stretches of the band and need no
--     subdivision at all.
--   * Above about sixty elements the curve flattens out near 37 ms, which is
--     no comfort: it flattens because it is already ruinous.
--
-- The whole budget, for 5% of one core, is therefore:
--
--        N =  12 elements  ->  5.1 fps        N = 28  ->  2.5 fps
--        N =  20 elements  ->  3.3 fps        N = 45  ->  1.6 fps
--        N =  24 elements  ->  2.8 fps        N = 85  ->  0.9 fps
--
-- This composition targets 24 elements at 2fps: about 3.5% of a core.
--
-- THAT IS THE WHOLE DESIGN CONSTRAINT. It is why the frame is sparse and why
-- it breathes rather than animates. Every element you add costs 0.13% of a
-- core at 2fps, forever, whether or not it ever moves.
--
--------------------------------------------------------------------
-- WHAT DOES NOT HELP, SO THAT NOBODY TRIES IT AGAIN
--
--   * Writing fewer attributes. Measured: no effect.
--   * Staggering updates across frames. The canvas redraws in full whenever
--     anything at all changes, so updating a third of the signs costs exactly
--     what updating all of them costs -- and looks worse. `stagger` is kept
--     as a knob but defaults to 1.
--   * Splitting into per-edge canvases. Measured: no better, slightly worse.
--   * A smaller canvas, or a layer-backed one.
--
-- What helps, in order: fewer elements; fewer vertices; a lower frame rate.
-- Nothing else moved the number at all.
--
--------------------------------------------------------------------
-- HOW THE ANIMATION IS STILL AS CHEAP AS IT CAN BE
--
-- Every element is built ONCE, in its own local coordinates, centred on the
-- origin. The only thing ever written back is that element's `transformation`
-- matrix -- one attribute, one call. That no longer matters for CPU, but it
-- keeps the Lua side at 20us a frame and it is what makes rotation and scale
-- pulsing free.
--
--------------------------------------------------------------------
-- CONTAINMENT, EVERY FRAME
--
-- hs.canvas cannot clip to the OUTSIDE of a shape, so nothing trims
-- overspill: anything reaching into the window rect draws on top of the
-- user's windows. Overspill the other way, past the band's outer edge, is
-- harmless -- the panel edge crops it.
--
-- Because forms move, a clamp at spawn is worthless: the room available
-- changes under a form as it slides onto a corner. Two mechanisms:
--
--   MOVING forms  place() carries a BOUNDING RADIUS in points, computed at
--                 build time from the actual geometry. Each update the centre
--                 is pushed outward along t until that circle clears the
--                 window; if it still does not clear -- a big sign on a tight
--                 corner -- the form is SCALED DOWN until it does, which is
--                 continuous in position and reads as breathing.
--   STATIC parts  ringPt() clamps every vertex as it is created, and
--                 ringRun() samples long runs so they FOLLOW the ring round a
--                 corner. A two-point line whose ends straddle a corner draws
--                 a chord straight through the window -- measured at 34pt on
--                 a 60pt band in the sibling theme -- so every rule goes
--                 through ringRun().
--
-- The window is treated as a SQUARE rect. screenframe rounds the real window
-- corners and fills the wedge with ground, so the protected region is a
-- rounded rect strictly inside the square one; measuring against the square
-- is safe under any value of screenframe.cornerRadius and needs no fudge
-- factor. Worst intrusion over the simulation is exactly 0.
--
-- Returns f(ctx) -> { canvas elements }, and sets ctx.animate.
--------------------------------------------------------------------

--------------------------------------------------------------------
-- Pigments
--
-- Sampled from the canvas and lifted for a near-white ground: the
-- reproduction is a photograph of an aged surface whose own ground reads
-- about 0.84/0.80/0.70, so raw values transplanted onto paper white would all
-- arrive muddy. Each was scaled to keep roughly the contrast it has against
-- the painting's own ground.
--
-- Everything here is soft. There is no saturated primary in Gentle Accent --
-- the strongest notes, the red-orange block and the yellow block, are still
-- matte -- so the box deliberately does not contain one.
--
-- RETUNED FOR THE WARMER GROUND. The paper was 0.985/0.982/0.976, a neutral
-- near-white; it is now 0.988/0.975/0.932, a distinctly yellower cream shared
-- by all three Kandinsky themes. Measured as CIE dE76 against the paper, the
-- whole warm/yellow end of the box lost contrast when the sheet came to meet
-- it -- straw -4.9, paleYellow -4.9, amber -4.6, softOrange -3.7, olive -3.7,
-- peach -3.4, salmon -3.1, sage -2.6 -- while the cool end gained a little
-- (turquoise +1.7, lilac +1.7, blueGrey +1.2), which is the same fact seen
-- from the other side.
--
-- Most of that is slack: amber and paleYellow still stand 64 dE off the paper
-- and salmon 47. FOUR pigments were actually at risk and only those four were
-- touched, each deepened just far enough to sit where it sat before:
--
--     sage       17.5 -> 21.4    peach       30.4 -> 34.4
--     straw      30.4 -> 36.0    softOrange  42.4 -> 46.1
--
-- sage was the one that mattered: at 17.5 a flat chalky fill stops reading as
-- a pigment on paper and starts reading as a stain in it.
--------------------------------------------------------------------

local C = {
  -- warm reds and oranges
  coral      = { 0.937, 0.494, 0.400 },
  brick      = { 0.796, 0.376, 0.251 },
  salmon     = { 0.898, 0.596, 0.427 },
  peach      = { 0.937, 0.714, 0.553 },  -- deepened for the warmer ground
  softOrange = { 0.882, 0.635, 0.408 },  -- deepened for the warmer ground
  -- pinks and mauves
  dustyPink  = { 0.937, 0.612, 0.655 },
  rose       = { 0.847, 0.573, 0.663 },
  plum       = { 0.616, 0.353, 0.459 },
  lilac      = { 0.714, 0.655, 0.749 },
  mauve      = { 0.749, 0.655, 0.678 },
  -- yellows
  amber      = { 0.898, 0.694, 0.220 },
  paleYellow = { 0.890, 0.843, 0.290 },
  straw      = { 0.902, 0.847, 0.549 },  -- deepened for the warmer ground
  -- greens and blues
  olive      = { 0.573, 0.694, 0.435 },
  sage       = { 0.722, 0.812, 0.706 },  -- deepened for the warmer ground
  mint       = { 0.435, 0.784, 0.741 },
  paleMint   = { 0.643, 0.831, 0.773 },
  teal       = { 0.114, 0.678, 0.596 },
  turquoise  = { 0.157, 0.643, 0.749 },
  deepTeal   = { 0.267, 0.565, 0.518 },
  blueGrey   = { 0.686, 0.729, 0.769 },
  -- neutrals and the line
  warmGrey   = { 0.678, 0.671, 0.616 },
  ink        = { 0.180, 0.157, 0.145 },  -- the hairline; never a mass
  redBrown   = { 0.451, 0.184, 0.129 },  -- the long accent rules
}

local INK = C.ink

-- The paper. IDENTICAL to `fill` in theme.lua and to the other two Kandinsky
-- themes -- a shared constant, not a choice made here. It appears as a colour
-- only where a form needs a hole punched through it (the arch's pale core),
-- because hs.canvas cannot punch one.
local PAPER = { 0.988, 0.975, 0.932 }

-- Ground blooms: the faint pink, peach and blue-grey clouds diffused into the
-- cream. Very low alpha -- they must read as the paper being uneven, not as
-- shapes.
local BLOOMS = {
  { 0.949, 0.816, 0.812 },
  { 0.965, 0.878, 0.812 },
  { 0.831, 0.855, 0.882 },
  { 0.933, 0.898, 0.804 },
}

-- One restrained scheme per composition, all drawn from the painting's own
-- range. Every scheme gets ink for free, because the line is structural
-- rather than a colour choice.
local SCHEMES = {
  { C.turquoise, C.coral, C.peach, C.mint, C.dustyPink, C.amber },
  { C.dustyPink, C.teal, C.softOrange, C.lilac, C.paleYellow },
  { C.coral, C.mint, C.plum, C.straw, C.blueGrey },
  { C.brick, C.turquoise, C.rose, C.olive, C.peach },
  { C.plum, C.paleMint, C.salmon, C.amber, C.lilac },
  { C.teal, C.dustyPink, C.softOrange, C.sage, C.mauve },
  { C.olive, C.coral, C.blueGrey, C.straw, C.rose },
}

--------------------------------------------------------------------
-- Motion settings
--------------------------------------------------------------------

local DEFAULTS = {
  mode    = "physics", -- "drift" | "physics" | "off"
  fps     = 2,         -- timer rate. See the cost model: this IS the budget.
  stagger = 1,         -- kept as a knob; it buys nothing, see above
  speed   = 1.0,
  attract = 0.6,
  rotate  = true,
  pulse   = true,
  density = 1.0,
  spark   = false,     -- contact rings need ~10fps to read; see below
}

local function settings(ctx)
  local src = ctx.motion or rawget(_G, "KANDINSKY_MOTION")
  local cfg = {}
  for k, v in pairs(DEFAULTS) do cfg[k] = v end
  if type(src) == "table" then
    for k, v in pairs(src) do if cfg[k] ~= nil then cfg[k] = v end end
  end
  if type(cfg.fps) ~= "number" or cfg.fps < 1 then cfg.fps = DEFAULTS.fps end
  if cfg.fps > 30 then cfg.fps = 30 end
  if type(cfg.stagger) ~= "number" or cfg.stagger < 1 then cfg.stagger = 1 end
  cfg.stagger = math.floor(cfg.stagger)
  return cfg
end

--------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------

local sin, cos, sqrt, abs, floor = math.sin, math.cos, math.sqrt, math.abs, math.floor
local min, max, pi = math.min, math.max, math.pi
local atan2 = math.atan2 or math.atan

local function col(c, a)
  return { red = c[1], green = c[2], blue = c[3], alpha = a or 1 }
end

local function newRng(seed)
  local s = floor(seed) % 2147483647
  if s <= 0 then s = s + 2147483646 end
  local r = {}
  function r.next()
    s = (s * 16807) % 2147483647
    return (s - 1) / 2147483646
  end
  function r.range(a, b) return a + r.next() * (b - a) end
  function r.int(a, b) return floor(r.range(a, b + 1 - 1e-9)) end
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
  -- Warm up: a Lehmer generator's first output is seed * 16807 / 2^31, which
  -- for the small seeds a theme.lua carries is very close to zero.
  for _ = 1, 12 do r.next() end
  return r
end

local IDENT = { m11 = 1, m12 = 0, m21 = 0, m22 = 1, tX = 0, tY = 0 }

local function xform(x, y, a, k)
  local c, s = cos(a) * k, sin(a) * k
  return { m11 = c, m12 = s, m21 = -s, m22 = c, tX = x, tY = y }
end

--------------------------------------------------------------------
-- Ring path
--------------------------------------------------------------------

local function buildRing(W, H, ix, iy, iw, ih, ox, oy)
  ox, oy = ox or 0, oy or 0
  local th = {
    top = iy, left = ix,
    right = W - (ix + iw), bottom = H - (iy + ih),
  }

  local cx0, cx1 = ix * 0.5, (ix + iw + W) * 0.5
  local cy0, cy1 = iy * 0.5, (iy + ih + H) * 0.5

  local rc = min(th.top, th.bottom, th.left, th.right) * 0.9
  rc = min(rc, (cx1 - cx0) * 0.5, (cy1 - cy0) * 0.5)

  local pieces, total = {}, 0

  local function line(x1, y1, x2, y2, nx, ny, thick)
    local len = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    if len <= 0 then return end
    pieces[#pieces + 1] = {
      kind = "line", x1 = x1, y1 = y1,
      dx = (x2 - x1) / len, dy = (y2 - y1) / len,
      nx = nx, ny = ny, len = len, th = thick, s0 = total,
      ang = atan2(y2 - y1, x2 - x1),
    }
    total = total + len
  end

  local function arc(cx, cy, a1, a2, thick)
    local len = abs(a2 - a1) * rc
    if len <= 0 then return end
    pieces[#pieces + 1] = {
      kind = "arc", cx = cx, cy = cy, r = rc, a1 = a1, a2 = a2,
      len = len, th = thick, s0 = total,
      turn = (a2 > a1) and (pi * 0.5) or (-pi * 0.5),
    }
    total = total + len
  end

  -- Clockwise from the left edge heading up. Each arc starts tangent to the
  -- line before it, so the tangent angle is continuous all the way round and
  -- a sign riding the band never lurches at a corner.
  line(cx0, cy1 - rc, cx0, cy0 + rc, 1, 0, th.left)
  arc(cx0 + rc, cy0 + rc, pi, 1.5 * pi, (th.left + th.top) * 0.5)
  line(cx0 + rc, cy0, cx1 - rc, cy0, 0, 1, th.top)
  arc(cx1 - rc, cy0 + rc, 1.5 * pi, 2 * pi, (th.top + th.right) * 0.5)
  line(cx1, cy0 + rc, cx1, cy1 - rc, -1, 0, th.right)
  arc(cx1 - rc, cy1 - rc, 0, 0.5 * pi, (th.right + th.bottom) * 0.5)
  line(cx1 - rc, cy1, cx0 + rc, cy1, 0, -1, th.bottom)
  arc(cx0 + rc, cy1 - rc, 0.5 * pi, pi, (th.bottom + th.left) * 0.5)

  local minTh = math.huge
  for _, p in ipairs(pieces) do
    if p.th < minTh then minTh = p.th end
  end

  local np = #pieces
  local ring = { pieces = pieces, total = total, th = th, minTh = minTh }

  function ring.at(s, t)
    t = t or 0
    s = s % total
    if s < 0 then s = s + total end
    for i = 1, np do
      local p = pieces[i]
      if s < p.s0 + p.len or i == np then
        local u = s - p.s0
        if p.kind == "line" then
          local o = t * p.th
          return p.x1 + p.dx * u + p.nx * o + ox,
                 p.y1 + p.dy * u + p.ny * o + oy,
                 p.th, p.ang
        else
          local a = p.a1 + (p.a2 - p.a1) * (u / p.len)
          local rr = p.r - t * p.th
          return p.cx + cos(a) * rr + ox, p.cy + sin(a) * rr + oy,
                 p.th, a + p.turn
        end
      end
    end
  end

  return ring
end

--------------------------------------------------------------------
-- The window, and containment primitives
--------------------------------------------------------------------

local function makeSD(x0, y0, w, h)
  local cx, cy = x0 + w * 0.5, y0 + h * 0.5
  local hx, hy = w * 0.5, h * 0.5
  return function(px, py)
    local qx = abs(px - cx) - hx
    local qy = abs(py - cy) - hy
    local mx = (qx > 0) and qx or 0
    local my = (qy > 0) and qy or 0
    local inner = max(qx, qy)
    if inner > 0 then inner = 0 end
    return inner + sqrt(mx * mx + my * my)
  end
end

local MARGIN = 1.0

-- Push a point outward along t until a circle of radius R around it clears
-- the window. Shared by the moving forms and by every static vertex.
local function pushOut(ring, sd, s, t, R, tOut)
  local x, y, th, ang = ring.at(s, t)
  local d = sd(x, y)
  local need = R + MARGIN
  local hit = false
  local iter = 0
  while d < need and t > tOut and iter < 10 do
    hit = true
    t = t - (need - d) / th * 1.05
    if t < tOut then t = tOut end
    x, y, th, ang = ring.at(s, t)
    d = sd(x, y)
    iter = iter + 1
  end

  -- Guaranteed fallback. The Newton step above assumes that moving outward by
  -- dt gains dt*thickness of clearance, which is exact on a straight run but
  -- an over-estimate on a corner, where the inward normal meets the window
  -- obliquely -- so it can still be short after ten passes. place() has the
  -- shrink-to-fit backstop, but ringPt() has nothing, and the sweep caught a
  -- static vertex sitting 0.39pt clear where the margin is 1.0pt.
  --
  -- Distance to the window increases monotonically as t decreases, so
  -- stepping outward in fixed decrements always terminates, in at most ~80
  -- steps from the inner edge. In practice it runs about never.
  while d < need and t > tOut do
    hit = true
    t = t - 0.02
    if t < tOut then t = tOut end
    x, y, th, ang = ring.at(s, t)
    d = sd(x, y)
  end

  return x, y, ang, t, d, hit
end

local function place(ring, sd, s, t, R, tOut)
  local x, y, ang, tt, d, hit = pushOut(ring, sd, s, t, R, tOut)
  -- Still too big for the room here: shrink. Continuous in position, so it
  -- reads as the form breathing as it rounds a corner.
  local k = 1
  if d < R + MARGIN and R > 0 then
    k = (d - MARGIN) / R
    if k < 0 then k = 0 end
    hit = true
  end
  return x, y, ang, tt, k, hit
end

-- The only way a STATIC vertex is ever made. `margin` reserves half the
-- stroke width, so a stroked path cannot bleed past the window either.
local function ringPt(ring, sd, s, t, margin)
  local x, y = pushOut(ring, sd, s, t, margin or 0, -1.1)
  return { x = x, y = y }
end

-- A straight run in ring space, sampled so it FOLLOWS the ring. This is not
-- tidiness: a two-point polyline whose ends straddle a corner draws a chord
-- ACROSS that corner, and the chord cuts diagonally through the window even
-- though both endpoints sit safely inside the band.
-- Sampling step. Three points rather than five because of the CORNER CUSP:
-- the window is measured as a square rect, whose distance function has a
-- corner point, and a chord between two vertices that both sit at the limit
-- passes nearer that point than either endpoint does. The loss is roughly
-- limit * (1 - cos(step / 2*limit)), so it falls with the step. At 5pt it was
-- 0.44pt of the 1.0pt margin; at 3pt it is about 0.15pt.
--
-- It cannot be driven to zero at any sane vertex count, and it does not need
-- to be: the region it eats into is the corner wedge between the square rect
-- and the ROUNDED window, and screenframe fills that wedge with ground before
-- the composition draws. Measured against the real window shape the clearance
-- is the full 1.0pt. See NOTES.md.
local function ringRun(ring, sd, s1, t1, s2, t2, margin, step)
  local n = max(2, min(400, math.ceil(abs(s2 - s1) / (step or 3))))
  local pts = {}
  for i = 0, n do
    local u = i / n
    pts[#pts + 1] = ringPt(ring, sd, s1 + (s2 - s1) * u, t1 + (t2 - t1) * u, margin)
  end
  return pts
end

-- A whole static polyline from a list of (s, t) waypoints, with EVERY segment
-- between consecutive waypoints sampled along the ring.
--
-- This exists because of a measured failure. The ornament -- crosshatch, tick
-- combs, stacked rules -- is drawn as one self-retracing polyline to keep it
-- to a single element, and that means it contains long CONNECTOR segments:
-- the jump from the end of the last vertical back to the start of the first
-- horizontal, for instance. Those connectors were being emitted as plain
-- two-point hops between already-safe vertices, which is precisely the chord
-- that ringRun exists to prevent. The sweep measured 95pt of window on a 90pt
-- band. Every segment of every static path now goes through the ring.
local function ringPath(ring, sd, way, margin)
  local pts = {}
  for i = 1, #way - 1 do
    local a, b = way[i], way[i + 1]
    local seg = ringRun(ring, sd, a[1], a[2], b[1], b[2], margin, 8)
    for j = ((i == 1) and 1 or 2), #seg do pts[#pts + 1] = seg[j] end
  end
  return pts
end

--------------------------------------------------------------------
-- The sign vocabulary
--
-- Each generator returns a polyline in LOCAL coordinates (points), with +x
-- along the band and +y pointing inward. Signs stand on a rule by bulging
-- toward -y and hanging stems toward +y.
--------------------------------------------------------------------

local S = {}

-- A dome / mushroom cap: the half-disc that sits on stems all over the lower
-- right of the painting.
function S.dome(w, h)
  local pts = {}
  local n = 16
  for i = 0, n do
    local a = pi - pi * (i / n)
    pts[#pts + 1] = { x = cos(a) * w, y = -sin(a) * h }
  end
  return pts
end

-- Two or three short verticals hanging below a baseline, drawn as one
-- self-retracing polyline so the whole cluster costs a single element.
function S.stems(w, n, len)
  local pts = {}
  for i = 1, n do
    local u = (n > 1) and ((i - 1) / (n - 1)) or 0.5
    local x = -w * 0.6 + 1.2 * w * u
    pts[#pts + 1] = { x = x, y = 0 }
    pts[#pts + 1] = { x = x, y = len }
    pts[#pts + 1] = { x = x, y = 0 }
  end
  return pts
end

-- A crescent: outer arc of radius R, inner arc offset by `bite`. At bite ~0.4
-- it is the fat kidney/bean; at ~0.9 a thin scallop.
function S.crescent(R, bite, flip)
  local pts = {}
  local n = 18
  local f = flip and -1 or 1
  for i = 0, n do
    local a = pi - pi * (i / n)
    pts[#pts + 1] = { x = cos(a) * R, y = -sin(a) * R * f }
  end
  local ir = R * (1 - bite * 0.5)
  local off = R * bite * 0.42
  for i = 0, n do
    local a = -pi + pi * (i / n)
    pts[#pts + 1] = { x = cos(a) * ir, y = (sin(a) * ir - off) * f }
  end
  return pts
end

-- Nested arches sharing a baseline: the turquoise arcade.
function S.arcade(w, h, n)
  local pts = { { x = -w, y = 0 } }
  local aw = w / n
  for k = 0, n - 1 do
    local cx = -w + aw * (2 * k + 1)
    for i = 0, 10 do
      local a = pi - pi * (i / 10)
      pts[#pts + 1] = { x = cx + cos(a) * aw, y = -sin(a) * h }
    end
  end
  pts[#pts + 1] = { x = w, y = 0 }
  return pts
end

-- A comb / rake: ticks standing on or hanging from a rule. One retraced
-- polyline.
function S.comb(w, n, len)
  local pts = {}
  for i = 0, n - 1 do
    local u = (n > 1) and (i / (n - 1)) or 0.5
    local x = -w + 2 * w * u
    pts[#pts + 1] = { x = x, y = 0 }
    pts[#pts + 1] = { x = x, y = len }
    pts[#pts + 1] = { x = x, y = 0 }
  end
  return pts
end

-- A stack of short horizontal rules -- the little staves scattered through
-- the painting.
function S.stave(w, n, gap)
  local pts = {}
  for i = 0, n - 1 do
    local y = (i - (n - 1) * 0.5) * gap
    if i % 2 == 0 then
      pts[#pts + 1] = { x = -w, y = y }; pts[#pts + 1] = { x = w, y = y }
    else
      pts[#pts + 1] = { x = w, y = y }; pts[#pts + 1] = { x = -w, y = y }
    end
  end
  return pts
end

-- Half a lozenge. The bicolour diamonds are two of these.
function S.halfLozenge(w, h, side)
  return { { x = 0, y = -h }, { x = side * w, y = 0 }, { x = 0, y = h } }
end

local function rectPts(w, h)
  return { { x = -w, y = -h }, { x = w, y = -h }, { x = w, y = h }, { x = -w, y = h } }
end

-- Vertical stripes inside a rectangle, as one retraced polyline.
local function stripePts(w, h, n)
  local pts = {}
  for i = 0, n - 1 do
    local x = -w + 2 * w * ((i + 0.5) / n)
    if i % 2 == 0 then
      pts[#pts + 1] = { x = x, y = -h }; pts[#pts + 1] = { x = x, y = h }
    else
      pts[#pts + 1] = { x = x, y = h }; pts[#pts + 1] = { x = x, y = -h }
    end
  end
  return pts
end

local function boundOf(pts, sw)
  local R = 0
  for _, p in ipairs(pts) do
    local d = sqrt(p.x * p.x + p.y * p.y)
    if d > R then R = d end
  end
  return R + (sw or 0) * 0.5
end

--------------------------------------------------------------------
-- Moving signs
--
-- Each is a form: one to three elements sharing a single transformation.
-- `tHome` is the register it belongs to; a weak spring keeps it there, so the
-- population reads as writing on staves rather than as a swarm.
--------------------------------------------------------------------

local function newForm(kind, s, t)
  return { kind = kind, s = s, t = t, body = {}, R = 0, rot = 0, vrot = 0,
           pp = 0, pw = 0, pa = 0, tOut = -0.42, spark = INK, phase = 0,
           tHome = t, upright = true }
end

local function addPoly(f, pts, fill, stroke, sw, closed)
  f.body[#f.body + 1] = {
    type = "segments", coordinates = pts, closed = closed ~= false,
    action = (fill and stroke) and "strokeAndFill" or (fill and "fill" or "stroke"),
    fillColor = fill, strokeColor = stroke, strokeWidth = sw,
    strokeCapStyle = "round", strokeJoinStyle = "round",
    transformation = IDENT,
  }
  f.R = max(f.R, boundOf(pts, stroke and sw or 0))
end

-- A circle in the form's local frame. The bounding radius has to account for
-- the ECCENTRIC offset as well as the radius and half the stroke, or the
-- containment arithmetic clears a smaller shape than the one actually drawn.
local function addCircle(f, cx, cy, rad, fill, stroke, sw)
  f.body[#f.body + 1] = {
    type = "circle", center = { x = cx, y = cy }, radius = rad,
    action = (fill and stroke) and "strokeAndFill" or (fill and "fill" or "stroke"),
    fillColor = fill, strokeColor = stroke, strokeWidth = stroke and sw or nil,
    transformation = IDENT,
  }
  f.R = max(f.R, sqrt(cx * cx + cy * cy) + rad + (stroke and (sw or 0) * 0.5 or 0))
end

local M = {}

-- A dome on stems. Two elements, and one of the painting's signatures.
function M.dome(r, pal, s, t, TH)
  local f = newForm("dome", s, t)
  local w = TH * r.range(0.15, 0.26)
  local h = w * r.range(0.7, 1.05)
  local hair = TH * 0.014
  addPoly(f, S.dome(w, h), col(r.pick(pal), 0.92), col(INK, 0.8), hair)
  addPoly(f, S.stems(w, r.int(2, 3), h * r.range(0.8, 1.5)),
          nil, col(INK, 0.75), hair, false)
  return f
end

-- A kidney or scallop. One element.
function M.crescent(r, pal, s, t, TH)
  local f = newForm("crescent", s, t)
  local R = TH * r.range(0.17, 0.30)
  local c = r.pick(pal)
  addPoly(f, S.crescent(R, r.range(0.35, 0.85), r.chance(0.5)), col(c, 0.9),
          r.chance(0.45) and col(INK, 0.7) or nil, TH * 0.012)
  f.spark = c
  f.upright = false
  return f
end

-- The arcade of nested arches.
function M.arcade(r, pal, s, t, TH)
  local f = newForm("arcade", s, t)
  local w = TH * r.range(0.24, 0.38)
  local h = w * r.range(0.45, 0.7)
  local c = r.pick(pal)
  addPoly(f, S.arcade(w, h, r.int(2, 3)), col(c, 0.85), col(INK, 0.7), TH * 0.013)
  f.spark = c
  return f
end

-- A bicolour lozenge: two triangles, each half a different colour, closed by
-- a hairline. Two elements.
function M.lozenge(r, pal, s, t, TH)
  local f = newForm("lozenge", s, t)
  local w = TH * r.range(0.10, 0.17)
  local h = w * r.range(1.3, 2.0)
  local hair = TH * 0.012
  local c1, c2 = r.pick(pal), r.pick(pal)
  addPoly(f, S.halfLozenge(w, h, -1), col(c1, 0.9), col(INK, 0.65), hair)
  addPoly(f, S.halfLozenge(w, h, 1), col(c2, 0.9), col(INK, 0.65), hair)
  f.spark = c1
  return f
end

-- A small flat rectangle, sometimes striped. One or two elements.
function M.block(r, pal, s, t, TH)
  local f = newForm("block", s, t)
  local w = TH * r.range(0.13, 0.26)
  local h = TH * r.range(0.10, 0.20)
  local c = r.pick(pal)
  addPoly(f, rectPts(w, h), col(c, 0.85),
          r.chance(0.4) and col(INK, 0.6) or nil, TH * 0.011)
  if r.chance(0.45) then
    addPoly(f, stripePts(w * 0.82, h * 0.86, r.int(3, 5)), nil, col(INK, 0.55),
            TH * 0.011, false)
  end
  f.spark = c
  return f
end

-- A comb standing on its own. One element.
function M.comb(r, pal, s, t, TH)
  local f = newForm("comb", s, t)
  local w = TH * r.range(0.13, 0.24)
  local c = r.chance(0.55) and INK or r.pick(pal)
  addPoly(f, S.comb(w, r.int(3, 6), TH * r.range(0.10, 0.20) * (r.chance(0.5) and -1 or 1)),
          nil, col(c, 0.8), TH * 0.014, false)
  f.spark = c
  return f
end

-- A little stack of rules.
function M.stave(r, pal, s, t, TH)
  local f = newForm("stave", s, t)
  local w = TH * r.range(0.15, 0.28)
  addPoly(f, S.stave(w, r.int(3, 5), TH * r.range(0.030, 0.05)),
          nil, col(r.chance(0.6) and INK or r.pick(pal), 0.7), TH * 0.011, false)
  return f
end

-- Concentric circles: still the favourite motif, but Paris-period soft --
-- small, chalky, closed with a hairline rather than glowing. Two or three
-- elements.
function M.target(r, pal, s, t, TH, big)
  local f = newForm("target", s, t)
  local R = TH * (big and r.range(0.20, 0.32) or r.range(0.10, 0.18))
  local hair = TH * 0.013
  local n = big and r.int(2, 3) or 2
  local prev = math.huge
  for i = 1, n do
    local rad = R * (1 - (i - 1) * r.range(0.34, 0.46))
    if rad > TH * 0.02 and rad < prev then
      local ex, ey = R * r.range(-0.06, 0.06), R * r.range(-0.06, 0.06)
      f.body[#f.body + 1] = {
        type = "circle", center = { x = ex, y = ey }, radius = rad,
        action = (i == 1) and "strokeAndFill" or "fill",
        fillColor = col(r.pick(pal), 0.88),
        strokeColor = (i == 1) and col(INK, 0.7) or nil,
        strokeWidth = (i == 1) and hair or nil,
        transformation = IDENT,
      }
      f.R = max(f.R, sqrt(ex * ex + ey * ey) + rad + ((i == 1) and hair * 0.5 or 0))
      prev = rad
    end
  end
  f.upright = false
  return f
end

-- A single dot. One element, and the cheapest thing on the frame.
function M.dot(r, pal, s, t, TH)
  local f = newForm("dot", s, t)
  local R = TH * r.range(0.045, 0.09)
  local c = r.pick(pal)
  f.body[1] = {
    type = "circle", center = { x = 0, y = 0 }, radius = R, action = "fill",
    fillColor = col(c, 0.9), transformation = IDENT,
  }
  f.R = R
  f.spark = c
  f.upright = false
  return f
end

-- The same half-disc turned over: a bowl hanging UNDER the rule with two or
-- three ticks standing over it. The pink, magenta and mauve half-moons along
-- the painting's top registers are all this way up, and having only the dome
-- made every register read as the same row of mushrooms.
function M.bowl(r, pal, s, t, TH)
  local f = newForm("bowl", s, t)
  local w = TH * r.range(0.14, 0.24)
  local h = w * r.range(0.6, 0.95)
  local hair = TH * 0.013
  local pts = S.dome(w, h)
  for _, p in ipairs(pts) do p.y = -p.y end
  addPoly(f, pts, col(r.pick(pal), 0.92), col(INK, 0.75), hair)
  addPoly(f, S.stems(w * 0.55, r.int(2, 3), -h * r.range(0.7, 1.2)),
          nil, col(INK, 0.7), hair, false)
  return f
end

-- A narrow cone standing on the rule, point outward or inward. Teal, blue,
-- orange and yellow ones stud the top two registers of the painting.
function M.cone(r, pal, s, t, TH)
  local f = newForm("cone", s, t)
  local w = TH * r.range(0.06, 0.12)
  local h = TH * r.range(0.15, 0.32)
  local d = r.chance(0.62) and -1 or 1
  local nar = r.range(0.15, 0.5)
  addPoly(f, { { x = -w, y = 0 }, { x = w, y = 0 }, { x = w * nar * d, y = d * h } },
          col(r.pick(pal), 0.9), r.chance(0.3) and col(INK, 0.6) or nil, TH * 0.011)
  return f
end

-- A pointed oval standing across the band -- the teal and blue leaves beside
-- the arcade.
function M.lens(r, pal, s, t, TH)
  local f = newForm("lens", s, t)
  local w = TH * r.range(0.05, 0.09)
  local h = TH * r.range(0.14, 0.26)
  local n, pts = 10, {}
  for i = 0, n do
    local u = i / n
    pts[#pts + 1] = { x = w * sin(pi * u) ^ 0.75, y = -h + 2 * h * u }
  end
  for i = n, 0, -1 do
    local u = i / n
    pts[#pts + 1] = { x = -w * sin(pi * u) ^ 0.75, y = -h + 2 * h * u }
  end
  addPoly(f, pts, col(r.pick(pal), 0.9))
  return f
end

-- A horseshoe: a filled half-disc with a smaller one in PAPER inside it. Two
-- elements, and the inner one is the ground colour rather than a hole,
-- because hs.canvas cannot punch one.
function M.arch(r, pal, s, t, TH)
  local f = newForm("arch", s, t)
  local w = TH * r.range(0.13, 0.22)
  local h = w * r.range(0.75, 1.05)
  addPoly(f, S.dome(w, h), col(r.pick(pal), 0.92), col(INK, 0.6), TH * 0.011)
  local k = r.range(0.40, 0.58)
  addPoly(f, S.dome(w * k, h * k), col(r.chance(0.6) and PAPER or C.rose, 1))
  return f
end

-- A disc raised over the rule on a hairline stalk. Two elements.
function M.stemdisc(r, pal, s, t, TH)
  local f = newForm("stemdisc", s, t)
  local rad = TH * r.range(0.05, 0.09)
  local lift = -(rad + TH * r.range(0.05, 0.14))
  local hair = TH * 0.012
  addPoly(f, { { x = 0, y = 0 }, { x = 0, y = lift } }, nil, col(INK, 0.75),
          hair, false)
  addCircle(f, 0, lift, rad, col(r.pick(pal), 0.9),
            r.chance(0.3) and col(INK, 0.6) or nil, hair)
  return f
end

-- The battlement: the rule itself steps up and down. Drawn in umber in the
-- painting, with tick clusters standing on the upper treads.
function M.crenel(r, pal, s, t, TH)
  local f = newForm("crenel", s, t)
  local n = r.int(3, 5)
  local w = TH * r.range(0.18, 0.32)
  local h = TH * r.range(0.06, 0.13)
  local step = 2 * w / n
  local pts, x = { { x = -w, y = 0 } }, -w
  for i = 1, n do
    local y = (i % 2 == 0) and 0 or -h
    pts[#pts + 1] = { x = x, y = y }
    x = x + step
    pts[#pts + 1] = { x = x, y = y }
  end
  pts[#pts + 1] = { x = x, y = 0 }
  addPoly(f, pts, nil, col(r.chance(0.5) and C.redBrown or INK, 0.8),
          TH * 0.012, false)
  return f
end

-- Fine crosshatch. Two elements: the verticals retraced along a rail, then
-- the horizontals. Both are LOCAL polylines on a rigid stamp, so the ringPath
-- rule does not apply -- a stamped straight segment stays straight.
function M.grid(r, pal, s, t, TH)
  local f = newForm("grid", s, t)
  local w = TH * r.range(0.14, 0.26)
  local h = TH * r.range(0.10, 0.18)
  local nv, nh = r.int(3, 5), r.int(3, 4)
  local c = col(r.chance(0.5) and INK or r.pick(pal), 0.6)
  local sw = TH * 0.009
  local v = {}
  for i = 0, nv do
    local x = -w + 2 * w * i / nv
    v[#v + 1] = { x = x, y = -h }; v[#v + 1] = { x = x, y = h }
    v[#v + 1] = { x = x, y = -h }
  end
  addPoly(f, v, nil, c, sw, false)
  local hz = {}
  for i = 0, nh do
    local y = -h + 2 * h * i / nh
    hz[#hz + 1] = { x = -w, y = y }; hz[#hz + 1] = { x = w, y = y }
    hz[#hz + 1] = { x = -w, y = y }
  end
  addPoly(f, hz, nil, c, sw, false)
  return f
end

-- Long fine lines dropping from the rule. In the painting these fall from the
-- striped rectangle and from the dot row, and they are what makes a register
-- read as a line something is suspended from rather than as a border.
function M.fringe(r, pal, s, t, TH)
  local f = newForm("fringe", s, t)
  local w = TH * r.range(0.09, 0.20)
  local n = r.int(3, 5)
  local len = TH * r.range(0.16, 0.32) * (r.chance(0.75) and 1 or -1)
  local pts = {}
  for i = 1, n do
    local u = (n > 1) and ((i - 1) / (n - 1)) or 0.5
    local x = -w + 2 * w * u
    pts[#pts + 1] = { x = x, y = 0 }
    pts[#pts + 1] = { x = x, y = len * r.range(0.7, 1.0) }
    pts[#pts + 1] = { x = x, y = 0 }
  end
  addPoly(f, pts, nil, col(r.chance(0.7) and INK or C.blueGrey, 0.7),
          TH * 0.009, false)
  return f
end

-- A bead chain: small discs graded in size, strung along the rule. One element
-- per bead, so it is the expensive sign and it is weighted accordingly.
function M.beads(r, pal, s, t, TH)
  local f = newForm("beads", s, t)
  local n = r.int(3, 5)
  local rad = TH * r.range(0.032, 0.052)
  local gap = rad * r.range(2.4, 3.4)
  local c = r.pick(pal)
  for i = 1, n do
    addCircle(f, (i - (n + 1) * 0.5) * gap, 0, rad * (1 - 0.12 * (i - 1)),
              col(c, 0.9))
  end
  f.spark = c
  f.upright = false
  return f
end

-- Weighted the way the signs actually occur across the registers of Gentle
-- Accent: cones, bowls, domes and combs everywhere; dot rows, crosshatch and
-- crenellations two or three times in the whole canvas.
local SIGNS = { M.dome, M.dome, M.bowl, M.bowl,
                M.cone, M.cone, M.cone,
                M.crescent, M.crescent,
                M.comb, M.comb, M.comb,
                M.lozenge, M.lozenge, M.block, M.block,
                M.stave, M.stave, M.lens, M.lens,
                M.stemdisc, M.stemdisc, M.dot, M.dot,
                M.arcade, M.arch, M.fringe,
                M.crenel, M.grid, M.beads }

--------------------------------------------------------------------
-- Per-frame update
--------------------------------------------------------------------

-- Elastic, but with a low coefficient of restitution. A frame in the corner
-- of the eye must not have anything in it that SNAPS: at restitution near 1 a
-- collision between a big sign and a small one flings the small one off at
-- several times its cruising speed, which catches the eye every time.
local RESTITUTION = 0.3
local VMAX_S = 14
local VMAX_T = 0.04

--------------------------------------------------------------------
-- Contact rings
--
-- When two signs meet, a fine circle is born at the point of contact,
-- expands, and fades. A hairline, like everything else structural here.
--
-- The element list can never change length after the canvas is built, so a
-- small POOL of ring elements is allocated up front and parked at a scale of
-- nearly zero. A parked ring is never written; a live one is two writes, and
-- there is one live about 4% of the time.
--------------------------------------------------------------------

-- OFF BY DEFAULT NOW. A ring that expands and fades over 1.2 seconds needs
-- something like ten frames to read as a gesture; at 2fps it gets two, and
-- reads as a glitch. It also costs three elements, an eighth of the entire
-- budget, permanently -- for something visible about 4% of the time. Turn
-- `spark` on in theme.lua only if you also raise `fps`, and pay for it.
local SPARK_POOL = 3
local SPARK_LIFE = 1.2
local SPARK_MIN_V = 1.2
local SPARK_COOL = 3.0
local PARKED = { m11 = 1e-4, m12 = 0, m21 = 0, m22 = 1e-4, tX = -1e4, tY = -1e4 }

local function fireSpark(w, s, t, radius, tint)
  local sp = w.sparks[w.sparkNext]
  w.sparkNext = w.sparkNext % #w.sparks + 1
  sp.s, sp.t = s, t
  sp.life = SPARK_LIFE
  sp.grow = radius
  sp.tint = tint
  w.sparkCool = SPARK_COOL
end

local function stepSparks(w, dt, ring, sd)
  local xf, writes, dirty = w.xf, w.sparkWrites, w.dirty
  for i = 1, #writes do writes[i] = nil end
  w.sparkCool = w.sparkCool - dt
  for i = 1, #w.sparks do
    local sp = w.sparks[i]
    if sp.life > 0 then
      sp.life = sp.life - dt
      if sp.life <= 0 then
        xf[sp.ei] = PARKED
        dirty[#dirty + 1] = sp.ei
      else
        local u = 1 - sp.life / SPARK_LIFE
        local rad = sp.grow * (0.25 + 1.25 * sqrt(u))
        local x, y, ang, tt, k = place(ring, sd, sp.s, sp.t, rad, -0.5)
        sp.t = tt
        xf[sp.ei] = xform(x, y, ang, rad * k / sp.unit)
        dirty[#dirty + 1] = sp.ei
        writes[#writes + 1] = sp.ei
        writes[#writes + 1] = col(sp.tint, (1 - u) ^ 1.7 * 0.7)
      end
    end
  end
end

local function stepWorld(w, dt)
  local ring, sd, forms = w.ring, w.sd, w.forms
  local P, TH = ring.total, w.TH
  local n = #forms
  w.tick = w.tick + 1

  for i = 1, n do
    local f = forms[i]
    f.s = f.s + f.vs * dt
    if f.s >= P then f.s = f.s - P elseif f.s < 0 then f.s = f.s + P end
    f.t = f.t + f.vt * dt
    f.rot = f.rot + f.vrot * dt
    f.pp = f.pp + f.pw * dt
  end

  if w.physics then
    -- Attraction has to PERTURB the cruise, not overwhelm it. A steady force
    -- F against the 7s cruise-relaxation constant settles at about F*tau of
    -- extra speed, so anything much above 1 pt/s^2 drags the whole population
    -- into one permanent clump within a minute. Measured: at 15 pt/s^2 every
    -- form had gathered into a single lump after fifty seconds and stayed.
    local G_ATT = 1.2 * w.attract
    for i = 1, n - 1 do
      local a = forms[i]
      for j = i + 1, n do
        local b = forms[j]
        local ds = b.s - a.s
        if ds > P * 0.5 then ds = ds - P elseif ds < -P * 0.5 then ds = ds + P end
        local dv = (b.t - a.t) * TH
        local d = sqrt(ds * ds + dv * dv)
        if d > 1e-4 then
          local nx, ny = ds / d, dv / d
          local touch = (a.R + b.R) * 0.86

          -- Only an ARRIVAL makes a contact ring, and each pair rings once
          -- per arrival. A Schmitt trigger: latched TOGETHER at contact,
          -- released only once the pair is a clear 30% past it. Firing on the
          -- collision test alone gave a ring every 1.2 seconds -- a strobe --
          -- and firing on "not touching last frame" still gave one every 3 to
          -- 4. Latching on the approach instead silences it entirely, because
          -- the latch is always already set by the time they meet.
          local key = i * 32 + j
          local apart = (w.touch[key] == nil)
          if d > touch * 1.30 then w.touch[key] = nil end

          if d < touch then
            w.touch[key] = true
            local push = (touch - d) * 0.5 * 0.25
            a.s = a.s - nx * push; a.t = a.t - ny * push / TH
            b.s = b.s + nx * push; b.t = b.t + ny * push / TH
            local rvn = (b.vs - a.vs) * nx + (b.vt - a.vt) * TH * ny
            if rvn < 0 then
              local imp = -(1 + RESTITUTION) * rvn / (1 / a.m + 1 / b.m)
              a.vs = a.vs - imp * nx / a.m; a.vt = a.vt - imp * ny / (TH * a.m)
              b.vs = b.vs + imp * nx / b.m; b.vt = b.vt + imp * ny / (TH * b.m)
              if w.sparks and apart and -rvn > SPARK_MIN_V and w.sparkCool <= 0 then
                local u = a.R / (a.R + b.R)
                fireSpark(w, a.s + ds * u, a.t + (b.t - a.t) * u,
                          (a.R + b.R) * 0.45, a.spark)
              end
            end
          elseif G_ATT > 0 and d < w.range then
            local g = G_ATT * (1 - d / w.range) * dt
            a.vs = a.vs + nx * g; a.vt = a.vt + ny * g / TH
            b.vs = b.vs - nx * g; b.vt = b.vt - ny * g / TH
          end
        end
      end
    end
    local relax = 1 - math.exp(-dt / 7)
    for i = 1, n do
      local f = forms[i]
      f.vs = f.vs + (f.cruise - f.vs) * relax
      -- The register spring. Signs belong to a stave and come back to it
      -- after a collision knocks them off; without it the population
      -- gradually smears across the band and stops reading as writing.
      f.vt = f.vt + (f.tHome - f.t) * w.spring * dt
      f.vt = f.vt * (1 - 0.9 * dt)
      if f.vs > VMAX_S then f.vs = VMAX_S elseif f.vs < -VMAX_S then f.vs = -VMAX_S end
      if f.vt > VMAX_T then f.vt = VMAX_T elseif f.vt < -VMAX_T then f.vt = -VMAX_T end
    end
  end

  -- Containment and transforms, for the forms due this update.
  local xf, dirty, K = w.xf, w.dirty, w.stagger
  for i = 1, #dirty do dirty[i] = nil end
  local slot = w.tick % K

  for i = 1, n do
    local f = forms[i]
    if K == 1 or f.phase == slot then
      local pulse = 1
      if f.pa > 0 then pulse = 1 + f.pa * sin(f.pp) end
      local x, y, ang, t, k, hit = place(ring, sd, f.s, f.t, f.R * pulse, f.tOut)
      f.t = t
      if hit and f.vt > 0 then f.vt = -f.vt * 0.5 end
      if t <= f.tOut and f.vt < 0 then f.vt = -f.vt * 0.5 end

      local m = xform(x, y, ang + f.rot, pulse * k)
      local eis = f.eis
      for e = 1, #eis do
        local ei = eis[e]
        xf[ei] = m
        dirty[#dirty + 1] = ei
      end
    end
  end

  if w.sparks then stepSparks(w, dt, ring, sd) end
end

--------------------------------------------------------------------
-- Timer registry
--
-- Kept on a namespaced global rather than in a file local, because
-- screenframe re-runs loadfile() on every composition.lua on every rebuild
-- AND on every menu refresh -- so file locals are wiped constantly and could
-- never be used to find a timer left over from the previous build.
--------------------------------------------------------------------

local REG_KEY = "__kandinskyMotionRegistry"

local function registry()
  local R = rawget(_G, REG_KEY)
  if not R then
    R = { worlds = {}, timer = nil, gen = nil, stamp = 0 }
    rawset(_G, REG_KEY, R)
  end
  return R
end

local function currentGen()
  local sf = rawget(_G, "screenframe")
  if sf and type(sf.rebuildCount) == "number" then return sf.rebuildCount end
  return nil
end

local function stopAll(R)
  if R.timer then
    pcall(function() R.timer:stop() end)
    R.timer = nil
  end
  R.worlds = {}
end

local function updateOne(e, dt)
  local w = e.w
  stepWorld(w, dt)
  local xf, canvas, base = w.xf, e.canvas, e.base
  local setA = canvas.elementAttribute
  -- Only the elements this update actually moved. This is the entire CPU cost
  -- of the theme: about 374us per call, so the length of this list times the
  -- frame rate IS the percentage of a core. See the cost model at the top.
  local dirty = w.dirty
  for i = 1, #dirty do
    setA(canvas, base + dirty[i], "transformation", xf[dirty[i]])
  end
  local wr = w.sparkWrites
  for i = 1, #wr, 2 do
    setA(canvas, base + wr[i], "strokeColor", wr[i + 1])
  end
end

-- How often the canvas is asked whether it still exists. Every tick would be
-- another bridge call per frame, which at 374us is not free; once a second is
-- ample, since this is only the backstop for the case where screenframe's
-- rebuild counter is unavailable.
local LIVE_CHECK = 10

local function tick(R, dt)
  -- Generation check FIRST, before any canvas is touched.
  --
  -- This is the check that failed in the field, and the reason is worth
  -- keeping: screenframe calls M.rebuild() at the BOTTOM OF ITS OWN FILE, so
  -- the first build of the frame happens inside require("screenframe") --
  -- before init.lua has assigned the `screenframe` global. currentGen() was
  -- therefore nil when animate ran, R.gen was nil, and the old guard
  -- (`g ~= nil and R.gen ~= nil and g ~= R.gen`) could never fire again. The
  -- animator survived a theme switch and went on driving a deleted canvas at
  -- 39% of a core. It latches on the first value it can actually see now.
  local g = currentGen()
  if g ~= nil then
    if R.gen == nil then
      R.gen = g
    elseif g ~= R.gen then
      stopAll(R)
      return
    end
  end

  R.beat = (R.beat or 0) + 1
  local check = (R.beat % LIVE_CHECK) == 0

  local live, nl = {}, 0
  for i = 1, #R.worlds do
    local e = R.worlds[i]
    local dead = false
    -- Second, independent stop, which does not depend on screenframe at all.
    -- hs.canvas:delete() closes the window but leaves the Lua object usable,
    -- so writes to a deleted canvas keep succeeding -- and keep costing --
    -- which is exactly what was observed. isShowing() is the reliable tell;
    -- it reports hidden-vs-shown, not occluded, so a canvas behind windows or
    -- on another Space still reads true.
    if check then
      local okS, showing = pcall(e.canvas.isShowing, e.canvas)
      if not okS or showing == false then dead = true end
    end
    if not dead and pcall(updateOne, e, dt) then
      nl = nl + 1; live[nl] = e
    end
  end
  R.worlds = live
  if nl == 0 then stopAll(R) end
end

--------------------------------------------------------------------
-- Composition entry point
--------------------------------------------------------------------

-- ONE budget, because static and moving elements cost exactly the same --
-- PER FRAME. The cost model above therefore only bites WHILE A TIMER RUNS.
-- With `mode = "off"` no timer is ever created, the canvas is drawn once, and
-- the budget is nearly free: the sibling `kandinsky` theme draws ~350 elements
-- for 0.3% of a core.
--
-- So there are two budgets, chosen per composition from cfg.mode rather than
-- read off the global at load time -- sweep.py loads this file before it sets
-- KANDINSKY_MOTION, and a budget latched at load time silently swept the wrong
-- composition.
--
--   STILL     ~140 elements. Sized to Gentle Accent's own density: something
--             on every edge, several registers per edge, and still more bare
--             paper than mark. It is NOT wall-to-wall, and it must not become
--             so -- the empty stretches are structural.
--   ANIMATED  18 elements, 12 forms. Every element costs ~0.19% of a core at
--             2fps whether it moves or not; 22 elements measured 4.6%.
local STILL_BUDGET,   STILL_FORMS   = 165, 86
local MOVING_BUDGET,  MOVING_FORMS  = 18, 12

return function(ctx)
  local cfg = settings(ctx)
  local STILL = (cfg.mode == "off")
  local TOTAL_BUDGET = STILL and STILL_BUDGET or MOVING_BUDGET
  local MAX_FORMS = STILL and STILL_FORMS or MOVING_FORMS
  local ring = buildRing(ctx.W, ctx.H, ctx.ix, ctx.iy, ctx.iw, ctx.ih, ctx.ox, ctx.oy)
  local r = newRng(ctx.seed or 5)
  local sd = makeSD(ctx.ox + ctx.ix, ctx.oy + ctx.iy, ctx.iw, ctx.ih)
  local TH = ring.minTh
  local P = ring.total
  local pal = SCHEMES[r.int(1, #SCHEMES)]

  local static, forms = {}, {}

  ----------------------------------------------------------------
  -- 1. GROUND. Nothing. The painting's ground is mottled with faint blooms of
  -- pink and peach, and three low-alpha radial gradients reproduced it well --
  -- but they were three elements and gradients are the most expensive thing
  -- the canvas draws, which at this budget is a fifth of the frame spent on
  -- something almost invisible. The paper is plain. See the cost model.
  ----------------------------------------------------------------

  ----------------------------------------------------------------
  -- 2. THE REGISTERS -- allotted PER EDGE, not walked round the perimeter.
  --
  -- Each rule sits inside ONE STRAIGHT STRETCH of the band and never crosses a
  -- corner. That is both compositional -- in the painting the rules terminate
  -- rather than turn -- and structural: a run that follows the ring round a
  -- corner needs sampling every three points, which is several hundred
  -- vertices, while a rule on a straight is exact with a handful.
  --
  -- WHY PER EDGE, AND NOT ROUND THE PERIMETER. Walking round dropping lopsided
  -- gaps is the obvious way, and it was what this file did. It has no idea
  -- where the corners are, so a single wide gap landing on one of the two
  -- SHORT edges empties that edge completely -- a short edge is only about
  -- seventeen band thicknesses long and a wide gap is fifteen. Rendered at
  -- seed 9 the result was two crowded verticals with the whole top and bottom
  -- bare, which reads as an accident rather than as a decision. Silence has to
  -- be CHOSEN.
  --
  -- So the four straights are enumerated from the ring, registers are allotted
  -- to them IN PROPORTION TO LENGTH WITH A FLOOR PER EDGE, and the lopsided
  -- gaps are then distributed WITHIN each edge. Every edge is guaranteed a
  -- couple of events; the long silences still happen, but they happen inside
  -- an edge, where they read as spacing.
  --
  -- Borrowed wholesale from ../kandinsky-minimal/, which hit this same wall
  -- and solved it; see its NOTES.md.
  ----------------------------------------------------------------
  local function edgeRegisters(ngTarget, floorPerEdge, capTotal)
    local runs, totalLen = {}, 0
    for _, pc in ipairs(ring.pieces) do
      if pc.kind == "line" and pc.len > TH * 3 then
        runs[#runs + 1] = pc
        totalLen = totalLen + pc.len
      end
    end
    local gs = {}
    if #runs == 0 or totalLen <= 0 then return gs end

    for _, u in ipairs(runs) do
      local k = max(floorPerEdge, floor(ngTarget * u.len / totalLen + 0.5))
      -- Clear of both corners, so the rule and everything written on it stays
      -- on the straight.
      local pad = TH * 0.8
      local avail = max(TH, u.len - pad * 2)

      -- Short rules, so a run of four or five signs actually FILLS one. At
      -- eight band thicknesses the signs run out two thirds of the way along
      -- and the register trails off into a bare tail, which reads as an
      -- unfinished line rather than as silence.
      local lens, span = {}, 0
      for j = 1, k do lens[j] = TH * r.range(2.6, 6.0); span = span + lens[j] end
      -- Never let the rules fill more than about two thirds of an edge.
      if span > avail * 0.64 then
        local sc = avail * 0.64 / span
        for j = 1, k do lens[j] = lens[j] * sc end
        span = span * sc
      end

      -- k+1 gaps across the edge, lopsided, with one interior gap pulled
      -- almost shut so a PAIR of registers stacks, the way they do in the
      -- painting.
      local WT, w, sum = { 0.35, 0.7, 1.0, 1.6 }, {}, 0
      for j = 1, k + 1 do w[j] = r.pick(WT) end
      if k >= 2 then w[r.int(2, k)] = 0.08 end
      for j = 1, k + 1 do sum = sum + w[j] end
      if sum <= 0 then sum = 1 end

      local free = max(0, avail - span)
      local ss = u.s0 + pad
      for j = 1, k do
        ss = ss + free * w[j] / sum
        gs[#gs + 1] = { s0 = ss, len = lens[j] }
        ss = ss + lens[j]
      end
    end

    if capTotal and #gs > capTotal then
      r.shuffle(gs)
      for i = #gs, capTotal + 1, -1 do gs[i] = nil end
    end
    table.sort(gs, function(a, b) return a.s0 < b.s0 end)

    -- The gap AFTER each register: what the lone signs consult when they hunt
    -- for the quietest stretches.
    for i = 1, #gs do
      local nxt = gs[i % #gs + 1]
      local d = nxt.s0 - (gs[i].s0 + gs[i].len)
      if d < 0 then d = d + P end
      gs[i].gap = d
    end
    return gs
  end

  -- About one register per ten band thicknesses of perimeter, floor two per
  -- edge -- which on a 16:9 screen gives three along each long edge and two
  -- along each short one. The ANIMATED branch keeps the two staves that an
  -- 18-element budget can afford: a floor of two per edge would spend eight
  -- elements on rules before a single sign was drawn.
  local ngTarget = STILL
    and max(6, min(16, floor(P / (TH * 8.5) * cfg.density + 0.5)))
    or 2
  local registers = edgeRegisters(ngTarget, STILL and 2 or 0,
                                  (not STILL) and 2 or nil)
  local ng = #registers
  if ng == 0 then
    registers = { { s0 = 0, len = min(P * 0.1, TH * 5), gap = P } }
    ng = 1
  end

  -- Where each register sits ACROSS the band. Walked in s-order and never
  -- repeating the previous offset, so the pair the gap machinery pushed
  -- together stacks visibly instead of overprinting.
  --
  -- The RANGE is narrower than it looks like it should be, and that is the
  -- `roomOut` lesson from ../kandinsky-minimal/. A sign here is a stamp
  -- CENTRED on its rule, with a bounding radius up to about a third of a band
  -- thickness, so a register at t = -0.26 hangs its whole population over the
  -- outer edge and the first rendering came back as a row of stumps sawn off
  -- along the panel -- and, along the top, behind the menu bar. Nothing is at
  -- risk out there, but nothing is legible either.
  local T_REG = { -0.17, -0.06, 0.05, 0.16 }
  local prevT = r.int(1, #T_REG)
  for _, reg in ipairs(registers) do
    local pick = prevT
    while pick == prevT do pick = r.int(1, #T_REG) end
    prevT = pick
    reg.t = T_REG[pick]
  end

  -- The rules themselves.
  for _, reg in ipairs(registers) do
    -- Not exactly parallel to the edge: a constant t IS what a border looks
    -- like, and a hairline running a stretch of the band at constant offset
    -- reads as UI chrome rather than as a drawn line.
    local t2 = reg.t + r.range(-0.05, 0.05)
    local hair = TH * r.range(0.010, 0.017)
    local c = r.chance(0.68) and INK or C.redBrown
    static[#static + 1] = {
      type = "segments",
      coordinates = ringRun(ring, sd, reg.s0, reg.t, reg.s0 + reg.len, t2,
                            hair * 0.5, 40),
      closed = false, action = "stroke",
      strokeColor = col(c, r.range(0.5, 0.78)), strokeWidth = hair,
    }
    reg.t = (reg.t + t2) * 0.5
  end
  local ruleCost = #static

  ----------------------------------------------------------------
  -- 3. STATIC ORNAMENT: what makes a register read as a register rather than
  -- as a line. Ticks standing on the rule, a short stack of staves, a row of
  -- dots, a patch of crosshatch, a fringe of drop lines. In the painting every
  -- rule carries at least one of these and most carry two.
  --
  -- Every one is built from (s, t) WAYPOINTS through ringPath(), which routes
  -- EVERY segment along the ring -- including the retrace connectors, which is
  -- the whole point. Emitted as plain two-point hops between individually safe
  -- vertices, one connector once cut 95pt across a corner and straight through
  -- the window. See NOTES.md.
  --
  -- A row of dots is one element PER DOT, so it stays rationed even now: three
  -- rows per composition, which is what Gentle Accent has.
  ----------------------------------------------------------------
  local function addStaticPoly(pts, stroke, sw)
    if #static >= TOTAL_BUDGET then return end
    static[#static + 1] = {
      type = "segments", coordinates = pts, closed = false, action = "stroke",
      strokeColor = stroke, strokeWidth = sw,
      strokeCapStyle = "round", strokeJoinStyle = "round",
    }
  end

  local dotRows = 0

  local function ornament(reg, kind, at)
    if kind == "dots" then
      dotRows = dotRows + 1
      local n = r.int(4, 6)
      local gap = TH * r.range(0.20, 0.32)
      local c = r.pick(pal)
      local rad = TH * r.range(0.032, 0.052)
      for i = 0, n - 1 do
        if #static >= TOTAL_BUDGET then break end
        local x, y, _, _, d = pushOut(ring, sd, at + i * gap, reg.t, rad, -1.0)
        if d > rad + MARGIN then
          static[#static + 1] = {
            type = "circle", center = { x = x, y = y }, radius = rad,
            action = "fill", fillColor = col(c, 0.85),
          }
        end
      end

    elseif kind == "ticks" then
      local n = r.int(3, 7)
      local gap = TH * r.range(0.09, 0.17)
      local len = r.range(0.10, 0.22) * (r.chance(0.5) and -1 or 1)
      local sw = TH * 0.012
      local way = {}
      for i = 0, n - 1 do
        local ss = at + i * gap
        way[#way + 1] = { ss, reg.t }
        way[#way + 1] = { ss, reg.t + len }
        way[#way + 1] = { ss, reg.t }
      end
      addStaticPoly(ringPath(ring, sd, way, sw * 0.5),
                    col(r.chance(0.6) and INK or r.pick(pal), 0.65), sw)

    elseif kind == "fringe" then
      -- Long fine lines dropping INWARD off the rule -- what makes a register
      -- read as a line something is suspended from rather than as a border.
      local n = r.int(3, 6)
      local gap = TH * r.range(0.09, 0.19)
      local len = min(r.range(0.18, 0.34), 0.40 - reg.t)
      local sw = TH * 0.008
      local way = {}
      for i = 0, n - 1 do
        local ss = at + i * gap
        way[#way + 1] = { ss, reg.t }
        way[#way + 1] = { ss, reg.t + len * r.range(0.7, 1.0) }
        way[#way + 1] = { ss, reg.t }
      end
      addStaticPoly(ringPath(ring, sd, way, sw * 0.5),
                    col(r.chance(0.6) and INK or C.blueGrey, 0.55), sw)

    elseif kind == "grid" then
      -- Fine crosshatch, two elements: the verticals retraced along the rule,
      -- the horizontals boustrophedon over them.
      local nv, nh = r.int(3, 5), r.int(3, 4)
      local w = TH * r.range(0.45, 0.85)
      local dt = min(r.range(0.07, 0.14), 0.36 - reg.t) * (r.chance(0.55) and 1 or -1)
      local sw = TH * 0.008
      local c = col(r.chance(0.5) and INK or r.pick(pal), 0.55)
      local way = {}
      for i = 0, nv do
        local ss = at + w * i / nv
        way[#way + 1] = { ss, reg.t }
        way[#way + 1] = { ss, reg.t + dt }
        way[#way + 1] = { ss, reg.t }
      end
      addStaticPoly(ringPath(ring, sd, way, sw * 0.5), c, sw)
      local way2 = {}
      for i = 0, nh do
        local tt = reg.t + dt * i / nh
        if i % 2 == 0 then
          way2[#way2 + 1] = { at, tt }; way2[#way2 + 1] = { at + w, tt }
        else
          way2[#way2 + 1] = { at + w, tt }; way2[#way2 + 1] = { at, tt }
        end
      end
      addStaticPoly(ringPath(ring, sd, way2, sw * 0.5), c, sw)

    else -- "stave"
      local n = r.int(3, 5)
      local w = TH * r.range(0.4, 0.8)
      local gap = 0.042
      local sw = TH * 0.009
      local way = {}
      for i = 0, n - 1 do
        local tt = reg.t + (i - (n - 1) * 0.5) * gap
        if i % 2 == 0 then
          way[#way + 1] = { at, tt }; way[#way + 1] = { at + w, tt }
        else
          way[#way + 1] = { at + w, tt }; way[#way + 1] = { at, tt }
        end
      end
      addStaticPoly(ringPath(ring, sd, way, sw * 0.5),
                    col(r.chance(0.75) and INK or r.pick(pal), 0.45), sw)
    end
  end

  ----------------------------------------------------------------
  -- 4. THE SIGNS, written along the registers.
  --
  -- The pitch is derived from how many signs a register is ALLOWED and how
  -- long it is, then jittered hard -- it is not accumulated from the width of
  -- each sign as it is drawn. Accumulating front-loads: the run stops when the
  -- count runs out, wherever along the rule that happens to be, and every
  -- register ends in a bare tail. A fixed pitch guarantees the last sign lands
  -- near the end of the rule; the jitter keeps the clustering -- two or three
  -- almost touching, then a space.
  --
  -- Rationed PER REGISTER, not first come first served. One global cap starves
  -- whichever edge happens to come last in s-order, which is exactly the fault
  -- that made this frame lumpy: spending no more than gi/ng of the allowance
  -- by the time register gi is finished spreads it round the whole frame.
  ----------------------------------------------------------------
  local ORNAMENTS = STILL
    and { "ticks", "ticks", "ticks", "stave", "stave", "dots", "grid", "fringe" }
    or { "ticks", "ticks", "stave", "dots" }

  local nf, moving = 0, 0
  local function used() return #static + moving end

  local function addForm(f, tHome)
    if nf >= MAX_FORMS or used() + #f.body > TOTAL_BUDGET then return false end
    nf = nf + 1
    forms[nf] = f
    moving = moving + #f.body
    f.tHome = tHome or f.t
    return true
  end

  -- One register leads the frame; another, roughly opposite, answers it. Those
  -- two carry the concentric circles, which is how the painting works: one
  -- privileged event, one reply, everything else subordinate.
  local dom = r.int(1, ng)
  local sec = ((dom - 1 + floor(ng / 2)) % ng) + 1
  local quota = max(2, floor(MAX_FORMS / ng))

  for gi = 1, ng do
    local reg = registers[gi]
    -- The rules were all drawn up front, so they come off the top before the
    -- rest is divided; the slack lets a register that wants a big sign have
    -- one without stealing from the next.
    local share = ruleCost + floor((TOTAL_BUDGET - ruleCost) * gi / ng) + 4

    for _ = 1, (STILL and r.int(1, 2) or 1) do
      if used() >= share then break end
      local kind = r.pick(ORNAMENTS)
      if kind == "dots" and dotRows >= (STILL and 3 or 1) then kind = "ticks" end
      ornament(reg, kind, reg.s0 + reg.len * r.range(0.02, 0.62))
    end

    -- How many signs this rule can actually HOLD, not just how many it is
    -- allowed. A flat quota crowded the short edges: their registers are half
    -- the length of a long edge's, so the same six or seven signs arrived at a
    -- pitch narrower than the signs themselves and the vertical bands rendered
    -- as one continuous overlapping pile. Roughly one sign per band thickness
    -- of rule is what makes a run read as writing -- neighbours touching here
    -- and there, never stacked.
    local nmax = max(2, min(quota + r.int(-1, 2),
                            floor(reg.len / (TH * r.range(0.58, 0.85)))))
    local x = r.range(0.02, 0.10)
    local pitch = (0.97 - x) / max(1, nmax)
    for j = 1, nmax do
      if x > 0.98 or used() >= share then break end
      local ss = reg.s0 + reg.len * x
      local tt = reg.t + r.range(-0.035, 0.035)
      local f
      if j == 1 and (gi == dom or gi == sec or r.chance(0.2)) then
        f = M.target(r, pal, ss, tt, TH, gi == dom)
      else
        f = r.pick(SIGNS)(r, pal, ss, tt, TH)
      end
      if not addForm(f, reg.t) then break end
      x = x + pitch * r.range(0.55, 1.5)
    end
  end

  -- Out in the silence: a few lone signs on bare ground, off any stave. A
  -- single form alone is as much his signature as any cluster -- but the
  -- WIDEST gap of all stays completely empty, because that is what makes the
  -- rest of the frame read.
  local order = {}
  for i = 1, ng do order[i] = i end
  table.sort(order, function(a, b) return registers[a].gap > registers[b].gap end)

  for k = 2, min(STILL and 5 or 2, ng) do
    local g = registers[order[k]]
    local ss = g.s0 + g.len + g.gap * r.range(0.3, 0.7)
    -- Same narrow band as the registers, for the same reason: a lone sign has
    -- to sit at the height the others sit at or it reads as debris, and out at
    -- t = -0.24 the panel edge saws it in half.
    local tt = r.range(-0.16, 0.14)
    local f = r.chance(0.4) and M.target(r, pal, ss, tt, TH, false)
                            or r.pick(SIGNS)(r, pal, ss, tt, TH)
    if not addForm(f, tt) then break end
  end

  ----------------------------------------------------------------
  -- Emit: the static layer first, then the moving signs over it, largest
  -- first so a big sign sits behind the small ones in front of it.
  ----------------------------------------------------------------
  local els = {}
  for _, e in ipairs(static) do els[#els + 1] = e end
  local nStatic = #els

  table.sort(forms, function(a, b) return a.R > b.R end)
  for _, f in ipairs(forms) do
    f.eis = {}
    for _, e in ipairs(f.body) do
      els[#els + 1] = e
      f.eis[#f.eis + 1] = #els
    end
  end

  -- Contact rings, pre-allocated and parked. Emitted last so a ring draws
  -- over the signs that made it.
  --
  -- The element's local radius is set so that its OUTER extent, stroke
  -- included, is exactly `unit`. Containment then works out to a plain
  -- scale = radius/unit, with no correction term. Getting this wrong is not
  -- cosmetic: with the stroke outside `unit` the ring drew up to 6.25pt into
  -- the window on a 90pt band, and the sweep caught it.
  local sparks = nil
  if cfg.spark and cfg.mode == "physics" then
    sparks = {}
    local unit = TH * 0.4
    local sw = TH * 0.016
    for i = 1, SPARK_POOL do
      els[#els + 1] = {
        type = "circle", center = { x = 0, y = 0 }, radius = unit - sw * 0.5,
        action = "stroke", strokeColor = col(INK, 0), strokeWidth = sw,
        transformation = PARKED,
      }
      sparks[i] = { ei = #els, unit = unit, life = 0, s = 0, t = 0,
                    grow = unit, tint = INK }
    end
  end

  if els[1] then els[1].id = "kandinsky-gentle-accent" end

  ----------------------------------------------------------------
  -- Motion state. Signs travel mostly ALONG the band -- they are writing on a
  -- stave, not floating -- so the lateral velocities are small and a spring
  -- returns them to their register after a collision.
  ----------------------------------------------------------------
  local sp = cfg.speed
  for i, f in ipairs(forms) do
    f.m = max(0.05, (f.R / TH) ^ 2)
    f.cruise = r.sign() * r.range(2.5, 7) * sp / (0.7 + 0.3 * f.m)
    f.vs = f.cruise
    f.vt = r.sign() * r.range(0.002, 0.008) * sp
    f.tOut = -(0.16 + 0.40 * min(1, f.R / TH))
    f.phase = (i - 1) % cfg.stagger
    -- Rotation suits a blob or a circle; it does not suit a dome standing on
    -- stems or a comb hanging off a rule, which have an up. Those keep the
    -- band's own orientation, which already turns with the corners.
    if cfg.rotate and not f.upright then
      f.vrot = r.sign() * r.range(0.01, 0.06) * sp
    end
    if cfg.pulse then
      f.pa = r.range(0.015, 0.05)
      f.pw = 2 * pi / r.range(11, 28) * sp
      f.pp = r.range(0, 2 * pi)
    end
  end

  local world = {
    ring = ring, sd = sd, TH = TH, forms = forms, xf = {}, dirty = {},
    stagger = cfg.stagger,
    physics = (cfg.mode == "physics"),
    attract = cfg.attract or 0,
    range = TH * 5,
    spring = 0.5,
    sparks = sparks, sparkNext = 1, sparkCool = 0, sparkWrites = {},
    touch = {}, tick = 0,
  }
  for i = 1, #els do world.xf[i] = false end
  for _, f in ipairs(forms) do
    for _, ei in ipairs(f.eis) do world.xf[ei] = IDENT end
  end
  if sparks then for _, spk in ipairs(sparks) do world.xf[spk.ei] = PARKED end end

  -- Solve frame zero for EVERY form, so the static frame is already correct
  -- and already contained even if nothing ever calls animate.
  local realStagger = world.stagger
  world.stagger = 1
  stepWorld(world, 0)
  world.stagger = realStagger
  world.tick = 0
  for i = 1, #els do
    local m = world.xf[i]
    if m then els[i].transformation = m end
  end

  ctx.world = world
  ctx.step = stepWorld
  ctx.staticCount = nStatic

  ----------------------------------------------------------------
  -- The engine hook.
  ----------------------------------------------------------------
  if cfg.mode ~= "off" then
    ctx.animate = function(canvas, base)
      if type(canvas) ~= "userdata" and type(canvas) ~= "table" then return end
      local ok, hstimer = pcall(function() return hs.timer end)
      if not ok or not hstimer then return end
      local okm, setter = pcall(function() return canvas.elementAttribute end)
      if not okm or type(setter) ~= "function" then return end

      -- Find where our elements start. The engine lays down ground strips and
      -- corner notches first; rather than hard-coding that count, scan for the
      -- id stamped on our first element.
      if not base then
        local okc, count = pcall(function() return canvas:elementCount() end)
        if okc and count then
          for i = 1, count do
            local id = canvas:elementAttribute(i, "id")
            if id == "kandinsky-gentle-accent" then base = i - 1; break end
          end
        end
        if not base then base = 8 end
      end

      local R = registry()
      local gen = currentGen()
      local now = hstimer.secondsSinceEpoch()
      -- Is this a NEW build of the frame, which should supersede whatever is
      -- running, or the second screen of the build already in progress?
      --   * nothing running at all -> new, unconditionally. This is also the
      --     first build after a reload, where the generation is unknowable;
      --     taking it from the timer rather than from the clock is what makes
      --     that case correct instead of accidentally correct.
      --   * both generations known -> compare them.
      --   * otherwise fall back to the clock: all the canvases of one build
      --     are created within milliseconds of each other.
      local fresh
      if R.timer == nil then fresh = true
      elseif gen ~= nil and R.gen ~= nil then fresh = (gen ~= R.gen)
      else fresh = (now - R.stamp > 1.0) end
      if fresh then stopAll(R); R.gen = gen end
      -- Adopt the generation whenever it is visible, not only when fresh.
      if gen ~= nil then R.gen = gen end
      R.stamp = now

      R.worlds[#R.worlds + 1] = { w = world, canvas = canvas, base = base }

      if not R.timer then
        local dt = 1 / cfg.fps
        R.timer = hstimer.doEvery(dt, function() tick(R, dt) end)
      end

      -- A panic button that needs neither a file edit nor a rebuild:
      --   hs -c 'kandinskyMotionStop()'
      rawset(_G, "kandinskyMotionStop", function()
        stopAll(registry())
        return "kandinsky-gentle-accent: stopped"
      end)

      return function() stopAll(R) end
    end
  end

  return els
end
