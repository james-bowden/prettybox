--------------------------------------------------------------------
-- probe.lua -- what does animating an hs.canvas actually cost?
--
--   hs -c 'dofile(os.getenv("HOME") .. "/.hammerspoon/frame/kandinsky-gentle-accent/probe.lua")'
--
-- Returns immediately, takes about 50 seconds, writes the table to
-- /tmp/km-probe.txt and to the Hammerspoon console.
--
--------------------------------------------------------------------
-- WHY IT EXISTS
--
-- Two live measurements of the real frame:
--
--     15fps, 1050 writes/s  ->  41.1%   =  27.4 ms of CPU per frame
--     10fps,   70 writes/s  ->  35.4%   =  35.4 ms of CPU per frame
--
-- Cutting writes 15x did essentially nothing. So the cost is PER FRAME and
-- near-independent of how much changed: any mutation dirties the whole canvas
-- and the whole thing is re-rendered and re-composited.
--
-- 27.4 ms across a 1920x1040 window at 2x backing is 3.43 ns per pixel, which
-- is the right order for clearing and compositing a full-screen non-opaque
-- surface -- and an offline CGBitmapContext benchmark of the same scene took
-- 1.70 ms, sixteen times less, because it never touched a window.
--
-- If that reading is right, the lever is CANVAS AREA, and splitting the frame
-- into four edge canvases would cut the composited area to about a sixth.
-- That needs an engine change, so it needs a number first, not a hypothesis.
--
--------------------------------------------------------------------
-- THE DESIGN
--
-- The area phases draw IDENTICAL CONTENT -- the same handful of elements,
-- confined to the same 900x50 strip at the canvas origin -- and vary only the
-- size of the canvas around it. So any difference between them is the cost of
-- the surface, not the cost of the drawing. That is the whole experiment.
--
-- Every phase writes exactly ONE attribute per frame unless stated, since we
-- already know writes are not the driver; one write is enough to dirty the
-- canvas, which is what provokes the per-frame cost.
--
-- METHOD. os.clock() is CPU time consumed by the Hammerspoon process, so
-- (delta os.clock) / (delta wall) is the fraction of one core that
-- `ps -o pcpu=` reports, with no external sampler. The idle phase runs first
-- and is subtracted.
--
--------------------------------------------------------------------
-- SAFETY, AND WHAT YOU WILL SEE
--
-- It never touches screenframe and never looks at its canvases; it builds its
-- own and deletes them at the end of every phase. Each phase lasts three
-- seconds. Canvases are shown at alpha 0.04 -- a barely perceptible haze in
-- the top-left region, since that is where the drawn strip is. Clicks fall
-- through. `kandinskyProbeStop()` kills everything at any point.
--
-- Run it with the frame off or on a static theme, so the frame's own timer is
-- not in the measurement.
--------------------------------------------------------------------

local SECONDS = 3.0
local STRIP_W, STRIP_H = 900, 50   -- the drawn content, identical everywhere

local canvases, timer, out = {}, nil, {}

-- EVERY timer has to be retained. hs.timer.doAfter returns an object that can
-- be garbage-collected before it fires if nothing holds it, which breaks the
-- phase chain and -- much worse -- strands the phase that is already running,
-- with its doEvery timer and its full-screen canvas, at 35% of a core
-- indefinitely. That happened on the first run of this probe.
local pending, watchdog = {}, nil

local function log(s)
  out[#out + 1] = s
  print(s)
end

-- Results are flushed after every phase, not at the end, so a stall still
-- leaves usable data behind.
local function flush()
  local f = io.open("/tmp/km-probe.txt", "w")
  if f then f:write(table.concat(out, "\n") .. "\n"); f:close() end
end

local function killAll()
  if timer then pcall(function() timer:stop() end); timer = nil end
  for i = 1, #canvases do pcall(function() canvases[i]:delete() end) end
  canvases = {}
end

local function stopEverything()
  killAll()
  for i = 1, #pending do pcall(function() pending[i]:stop() end) end
  pending = {}
  if watchdog then pcall(function() watchdog:stop() end); watchdog = nil end
end

local function later(sec, fn)
  pending[#pending + 1] = hs.timer.doAfter(sec, fn)
end

rawset(_G, "kandinskyProbeStop", function()
  stopEverything()
  return "probe stopped"
end)

-- N elements packed into the fixed strip. `verts` > 0 makes each one a
-- polyline of that many points instead of a circle, which is how the
-- complexity question gets asked: the real theme has rules carrying up to 400
-- vertices apiece, and it matters a great deal whether the canvas charges per
-- ELEMENT or per VERTEX.
local function buildElements(n, verts)
  local els = {}
  for i = 1, n do
    local x0 = 20 + ((i - 1) * 43) % (STRIP_W - 40)
    if verts and verts > 1 then
      local co = {}
      for k = 1, verts do
        co[k] = { x = x0 + (k % 7) * 3, y = 5 + (k % 11) * 3 }
      end
      els[i] = {
        type = "segments", coordinates = co, closed = false, action = "stroke",
        strokeColor = { red = 0.2, green = 0.4, blue = 0.8, alpha = 0.9 },
        strokeWidth = 1.2,
        transformation = { m11 = 1, m12 = 0, m21 = 0, m22 = 1, tX = 0, tY = 0 },
      }
    else
      els[i] = {
        type = "circle",
        center = { x = x0, y = 25 },
        radius = 10,
        action = "fill",
        fillColor = { red = 0.2, green = 0.4, blue = 0.8, alpha = 0.9 },
        transformation = { m11 = 1, m12 = 0, m21 = 0, m22 = 1, tX = 0, tY = 0 },
      }
    end
  end
  return els
end

-- w/h nil means "full screen". `n` canvases of that size are created; each
-- frame writes to ONE of them, round robin, which is what the four-edge
-- architecture would actually do.
-- Two sets. `hs -c 'KM_PROBE="elements"; dofile("...probe.lua")'` runs the
-- second; the default runs the first.
--
-- SET 1 asked whether area was the driver. It is not -- see NOTES.md. Kept so
-- the result can be reproduced rather than taken on trust.
local SETS = {}

SETS.area = {
  { name = "idle (baseline)",                fps = 0 },

  -- Area sweep. Same drawing in all five; only the surface changes.
  { name = "AREA full 1920x1040",            fps = 10, w = 1920, h = 1040 },
  { name = "AREA half 1920x520",             fps = 10, w = 1920, h = 520 },
  { name = "AREA quarter 960x520",           fps = 10, w = 960,  h = 520 },
  { name = "AREA band 1920x60",              fps = 10, w = 1920, h = 60 },
  { name = "AREA tiny 400x200",              fps = 10, w = 400,  h = 200 },

  -- The proposed four-edge architecture, measured directly: four edge-shaped
  -- canvases, only one dirtied per frame.
  { name = "FOUR edge canvases, 1 dirty",    fps = 10, edges = true },

  -- Is Core Animation backing cheaper than view drawing? A one-line fix if so.
  { name = "LAYER full, wantsLayer(true)",   fps = 10, w = 1920, h = 1040, layer = true },
  { name = "LAYER band, wantsLayer(true)",   fps = 10, w = 1920, h = 60,   layer = true },

  -- Frame rate should be exactly linear if the cost is per frame.
  { name = "FPS  full at 5fps",              fps = 5,  w = 1920, h = 1040 },
  { name = "FPS  full at 20fps",             fps = 20, w = 1920, h = 1040 },

  -- Element count at fixed area: how much of a frame is the drawing?
  { name = "ELEM full, 4 elements",          fps = 10, w = 1920, h = 1040, els = 4 },
  { name = "ELEM full, 85 elements",         fps = 10, w = 1920, h = 1040, els = 85 },
  { name = "ELEM full, 85 els, 85 writes",   fps = 10, w = 1920, h = 1040, els = 85, writes = 85 },
}

-- SET 2 nails the coefficient that set 1 turned up, because the whole design
-- now hangs off it: cost per frame against TOTAL element count, and whether
-- the canvas charges per element or per vertex.
SETS.elements = {
  { name = "idle (baseline)",                fps = 0 },
  { name = "N =  10 circles",                fps = 10, w = 1920, h = 1040, els = 10 },
  { name = "N =  20 circles",                fps = 10, w = 1920, h = 1040, els = 20 },
  { name = "N =  30 circles",                fps = 10, w = 1920, h = 1040, els = 30 },
  { name = "N =  45 circles",                fps = 10, w = 1920, h = 1040, els = 45 },
  { name = "N =  60 circles",                fps = 10, w = 1920, h = 1040, els = 60 },
  { name = "N =  85 circles",                fps = 10, w = 1920, h = 1040, els = 85 },
  { name = "N = 120 circles",                fps = 10, w = 1920, h = 1040, els = 120 },
  -- Complexity: same element count, wildly different vertex count.
  { name = "N =  20 x  20-vertex polyline",  fps = 10, w = 1920, h = 1040, els = 20, verts = 20 },
  { name = "N =  20 x 400-vertex polyline",  fps = 10, w = 1920, h = 1040, els = 20, verts = 400 },
  -- Is the cost the drawing, or the mutation path? A hidden canvas is not
  -- drawn and not composited.
  { name = "N =  60, canvas HIDDEN",         fps = 10, w = 1920, h = 1040, els = 60, hide = true },
}

-- SET 3 measures THE ACTUAL SHIPPED COMPOSITION, on its own canvas, driving
-- the real per-frame update. It never touches screenframe or its canvases, so
-- it can be run while the frame is showing some other theme.
SETS.theme = {
  { name = "idle (baseline)",        fps = 0 },
  { name = "THEME at 2fps (shipped)",fps = 2,  theme = true },
  { name = "THEME at 3fps",          fps = 3,  theme = true },
  { name = "THEME at 5fps",          fps = 5,  theme = true },
  { name = "THEME at 10fps",         fps = 10, theme = true },
}

local PHASES = SETS[rawget(_G, "KM_PROBE") or "area"] or SETS.area

local baseline = 0

local function newCanvas(rect, els, layer, hide)
  local c = hs.canvas.new(rect)
  c:replaceElements(els)
  c:level(hs.canvas.windowLevels.floating)
  c:behaviorAsLabels({ "canJoinAllSpaces", "stationary" })
  c:clickActivating(false)
  c:canvasMouseEvents(false, false, false, false)
  if layer then c:wantsLayer(true) end
  -- Barely visible, but genuinely composited: alpha 0 can be short-circuited
  -- by the window server, which would measure the wrong thing entirely.
  c:alpha(0.04)
  if not hide then c:show() end
  return c
end

local function runPhase(i, done)
  local p = PHASES[i]
  if not p then return done() end

  killAll()

  local scr = hs.screen.primaryScreen():fullFrame()
  local nEls = p.els or 12
  local els = buildElements(nEls, p.verts)
  local area = 0

  -- The real thing: build the shipped composition and drive its real update.
  local world, stepFn, base = nil, nil, 0
  if p.theme then
    local build = dofile(os.getenv("HOME") .. "/.hammerspoon/frame/kandinsky-gentle-accent/composition.lua")
    local ctx = {
      W = scr.w, H = scr.h - 40, ix = 60, iy = 60,
      iw = scr.w - 120, ih = scr.h - 40 - 120, ox = 0, oy = 0, seed = 9,
      motion = { mode = "physics", fps = p.fps, stagger = 1 },
    }
    els = build(ctx)
    world, stepFn = ctx.world, ctx.step
    nEls = #els
  end

  if p.edges then
    local specs = {
      { x = scr.x,        y = scr.y + 40,  w = 1920, h = 60 },
      { x = scr.x,        y = scr.y + 1020, w = 1920, h = 60 },
      { x = scr.x,        y = scr.y + 100, w = 60,   h = 920 },
      { x = scr.x + 1860, y = scr.y + 100, w = 60,   h = 920 },
    }
    for k = 1, #specs do
      canvases[k] = newCanvas(specs[k], els, p.layer, p.hide)
      area = area + specs[k].w * specs[k].h
    end
  elseif p.fps > 0 then
    local rect = { x = scr.x, y = scr.y + 40,
                   w = p.w or scr.w, h = p.h or (scr.h - 40) }
    canvases[1] = newCanvas(rect, els, p.layer, p.hide)
    area = rect.w * rect.h
  end

  local nWrites = p.writes or 1
  local step = 0

  if p.fps > 0 then
    local dt = 1 / p.fps
    timer = hs.timer.doEvery(dt, function()
      step = step + 1
      local c = canvases[(step % #canvases) + 1]
      local setA = c.elementAttribute
      if world then
        -- Exactly what the theme does each tick.
        stepFn(world, dt)
        local xf, dirty = world.xf, world.dirty
        for k = 1, #dirty do
          setA(c, base + dirty[k], "transformation", xf[dirty[k]])
        end
      else
        local d = (step % 20) - 10
        for k = 1, math.min(nWrites, nEls) do
          setA(c, k, "transformation",
               { m11 = 1, m12 = 0, m21 = 0, m22 = 1, tX = d, tY = 0 })
        end
      end
    end)
  end

  local c0, w0 = os.clock(), hs.timer.secondsSinceEpoch()
  later(SECONDS, function()
    local dc, dw = os.clock() - c0, hs.timer.secondsSinceEpoch() - w0
    killAll()
    local pct = dc / dw * 100
    if i == 1 then baseline = pct end
    local net = pct - ((i == 1) and 0 or baseline)
    local perFrame = (p.fps > 0) and (net / 100 / p.fps * 1000) or 0
    local nsPx = (area > 0 and perFrame > 0)
      and (perFrame / 1000 / (area * 4) * 1e9) or 0
    log(string.format("  %-30s %6.2f%%   %6.2f ms/frame   %3d elements  %s",
      p.name, net, perFrame, nEls,
      nsPx > 0 and string.format("%5.2f Mpx@2x", area * 4 / 1e6) or ""))
    flush()
    later(0.5, function() runPhase(i + 1, done) end)
  end)
end

log("kandinsky-gentle-accent probe -- net % of ONE core, same units as ps -o pcpu=")
log(string.format("  %.0fs per phase; AREA phases draw IDENTICAL content in a %dx%d strip",
                  SECONDS, STRIP_W, STRIP_H))
log("")

-- Unconditional backstop: whatever happens to the chain, everything is torn
-- down after two minutes.
watchdog = hs.timer.doAfter(120, function()
  killAll()
  log("")
  log("WATCHDOG fired -- probe torn down; results above may be partial")
  flush()
end)

runPhase(1, function()
  log("")
  log("READING IT")
  log("  AREA phases: if ms/frame falls roughly in proportion to Mpx, the cost")
  log("  is the SURFACE and splitting the frame into four edge canvases wins.")
  log("  If they are all about the same, area is not the driver and a")
  log("  full-screen animated canvas is simply not viable here.")
  log("  FOUR edge canvases is the proposed architecture measured directly.")
  log("  LAYER phases: if much cheaper, wantsLayer(true) is a one-line fix.")
  log("  FPS phases should be linear in fps if the cost is per frame.")
  log("  ELEM phases: how much of a frame is drawing rather than surface.")
  stopEverything()
  flush()
  print("probe: written to /tmp/km-probe.txt")
end)

return "probe running, ~50s, results to /tmp/km-probe.txt"
