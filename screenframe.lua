--------------------------------------------------------------------
-- screenframe.lua
-- Draws a picture frame around each external screen, sized to match the
-- AeroSpace outer gaps so windows sit exactly inside the frame.
--
--   require("screenframe")
--
-- Themes live in ~/.hammerspoon/frame/<theme>/ and may contain images
-- plus an optional theme.lua. The active theme survives reloads.
--
-- Switch themes from the menu bar icon, or from a shell:
--   hs -c 'screenframe.setTheme("kandinsky")'
--   hs -c 'screenframe.listThemes()'
--------------------------------------------------------------------

local aerogaps = require("aerogaps")

local M = {}

--------------------------------------------------------------------
-- CONFIG
--------------------------------------------------------------------

M.dir = os.getenv("HOME") .. "/.hammerspoon/frame/"

-- Screens whose name matches are skipped. Default: the laptop's own display,
-- on the assumption the external monitor has room to spare and it doesn't.
--
-- A Lua pattern, or a table of them. Lua patterns are NOT regexes and have no
-- alternation -- "Built%-in|LG" matches nothing, so use a table for more than
-- one. `%-` escapes the hyphen.
--
--   M.skipPattern = "Built%-in"              -- external monitors only
--   M.skipPattern = { "Built%-in", "^LG" }   -- also skip any LG
--   M.skipPattern = {}                       -- every screen, laptop included
--
-- Note "" would skip everything, since ("x"):match("") is truthy. Use an empty
-- table to skip nothing.
M.skipPattern = "Built%-in"

-- macOS rounds window corners, which would leave a notch of desktop visible
-- at each inner corner of a square frame. The band's inner boundary is
-- rounded by this radius to fill them. Match it to the window radius: too
-- small leaves the notch, too large covers window content.
M.cornerRadius = 10

-- How far above the tiling area the canvas is allowed to reach, in points.
--
-- The canvas must poke slightly above the tiling area or a 1pt sliver of
-- desktop shows between the menu bar and the top edge. It must NOT span the
-- whole panel: a full-screen floating window sitting under the menu bar
-- interferes with the menu bar's own hit-testing and makes it beachball on
-- hover. A couple of points covers the sliver without meaningful overlap.
M.menuBarOverscan = 2

-- How far the band reaches INTO the window rect, in points.
--
-- macOS draws a soft shadow around each window, and apps round their own
-- corners on top of it. A band that stops exactly at the window edge leaves
-- that shadow visible as a thin dark line along the inner boundary, most
-- obvious at the bottom and in the corners. Two points of overlap swallows it.
--
-- The cost is that many points of the window's outermost pixels, which in
-- practice is the window's own border and shadow, not content. Set to 0 for
-- a band that stops exactly at the tiling rect.
M.windowEdgeOverlap = 2

-- Used when a theme supplies no image for an edge, and behind transparency.
M.defaultFill = { red = 0.06, green = 0.06, blue = 0.07, alpha = 1 }

-- Conventional file names looked up inside a theme folder.
local EDGE_FILES = {
  top = "top.png", bottom = "bottom.png",
  left = "left.png", right = "right.png",
}
local CORNER_FILES = {
  topLeft = "corner-tl.png", topRight = "corner-tr.png",
  bottomLeft = "corner-bl.png", bottomRight = "corner-br.png",
}

--------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------

local canvases = {}
local images = {}
local menu = nil
local SETTING = "screenframe.activeTheme"
local SETTING_ON = "screenframe.enabled"

--------------------------------------------------------------------
-- ON / OFF
-- The menu bar item stays alive even when the frame is off, so a bad
-- composition can always be switched off from the menu rather than by
-- killing Hammerspoon. The state persists across reloads and restarts.
--------------------------------------------------------------------

function M.isEnabled()
  local v = hs.settings.get(SETTING_ON)
  if v == nil then return true end
  return v and true or false
end

function M.setEnabled(on)
  hs.settings.set(SETTING_ON, on and true or false)
  M.rebuild()
  hs.alert.closeAll()
  hs.alert.show(on and "Frame on" or "Frame off", 1)
end

function M.toggle() M.setEnabled(not M.isEnabled()) end

--------------------------------------------------------------------
-- THEMES
--------------------------------------------------------------------

function M.listThemes()
  local found = {}
  for name in hs.fs.dir(M.dir) do
    if name ~= "." and name ~= ".." then
      local attrs = hs.fs.attributes(M.dir .. name)
      if attrs and attrs.mode == "directory" then found[#found + 1] = name end
    end
  end
  table.sort(found)
  return found
end

function M.currentTheme()
  local saved = hs.settings.get(SETTING)
  local available = M.listThemes()
  for _, name in ipairs(available) do
    if name == saved then return saved end
  end
  return available[1] -- fall back to the first theme on disk
end

-- Load a theme folder into a normalised spec.
--
-- `metaOnly` skips composition.lua. The menu only needs each theme's flags to
-- decide which band it belongs in, and loading every composition just to read
-- `deprecated` means parsing and executing well over 100KB of Lua on every
-- menu refresh.
--
-- Failures are reported rather than swallowed: a theme.lua with a syntax error
-- would otherwise degrade silently to a plain colour band, which looks exactly
-- like an image theme whose generator has not been run -- and sends the user
-- off fixing the wrong thing.
local function loadTheme(name, metaOnly)
  if not name then return { fill = M.defaultFill, edges = {}, corners = {} } end

  local dir = M.dir .. name .. "/"
  local spec = {}

  local chunk, err = loadfile(dir .. "theme.lua")
  if chunk then
    local ok, result = pcall(chunk)
    if ok and type(result) == "table" then
      spec = result
    elseif ok then
      print(("screenframe: %s/theme.lua returned %s, expected a table")
        :format(name, type(result)))
    else
      print(("screenframe: %s/theme.lua failed: %s"):format(name, tostring(result)))
    end
  elseif err and not err:match("No such file") then
    print(("screenframe: %s/theme.lua could not be loaded: %s"):format(name, err))
  end

  spec.dir = dir
  spec.fill = spec.fill or M.defaultFill
  spec.edges = spec.edges or {}
  spec.corners = spec.corners or {}

  -- A theme may draw itself procedurally instead of tiling images. Image
  -- tiling stays fully supported -- it is the right tool for photo or
  -- texture themes; procedural is the right tool for continuous, animatable
  -- compositions.
  if not metaOnly then
    local comp, cerr = loadfile(dir .. "composition.lua")
    if comp then
      local ok, fn = pcall(comp)
      if ok and type(fn) == "function" then
        spec.composition = fn
      else
        print(("screenframe: %s/composition.lua did not return a function: %s")
          :format(name, tostring(fn)))
      end
    elseif cerr and not cerr:match("No such file") then
      print(("screenframe: %s/composition.lua could not be loaded: %s"):format(name, cerr))
    end
  end

  -- Fill in any edge/corner the theme didn't declare, using conventional
  -- file names, so a theme can be just a folder of correctly named images.
  for key, file in pairs(EDGE_FILES) do
    if spec.edges[key] == nil then spec.edges[key] = { image = file, mode = "tile" } end
  end
  for key, file in pairs(CORNER_FILES) do
    if spec.corners[key] == nil then spec.corners[key] = file end
  end

  return spec
end

--------------------------------------------------------------------
-- DRAWING
--------------------------------------------------------------------

local function loadImage(spec, name)
  if not name then return nil end
  local key = spec.dir .. name
  if images[key] == nil then
    images[key] = hs.image.imageFromPath(key) or false
  end
  return images[key] or nil
end

-- Every image belonging to one edge, in a stable order. A theme may declare
-- `images = {...}` explicitly; otherwise we pick up <edge>.png plus any
-- numbered variants <edge>-1.png, <edge>-2.png, ... so adding variety to a
-- theme is just a matter of dropping more files in the folder.
local function collectEdgeImages(spec, key)
  local edge = spec.edges[key] or {}
  local names = {}

  if type(edge.images) == "table" then
    names = edge.images
  else
    local found = {}
    for file in hs.fs.dir(spec.dir) do
      if file:match("^" .. key .. "%-?%d*%.png$") then found[#found + 1] = file end
    end
    table.sort(found, function(a, b)
      local na = tonumber(a:match("(%d+)%.png$")) or 0
      local nb = tonumber(b:match("(%d+)%.png$")) or 0
      if na ~= nb then return na < nb end
      return a < b
    end)
    names = found
    if #names == 0 and edge.image then names = { edge.image } end
  end

  local out = {}
  for _, name in ipairs(names) do
    local img = loadImage(spec, name)
    if img then out[#out + 1] = img end
  end
  return out
end

local MASK32 = 0xFFFFFFFF

-- Deal tiles from reshuffled decks: every run of n images uses all n exactly
-- once, and no image ever lands next to itself. Deterministic, so the frame
-- is identical across redraws.
--
-- Two earlier approaches failed, both worth recording:
--
-- 1. Hashing each position with (i*A + b) % M is LINEAR in i, so after the
--    final % n it degenerates into an arithmetic progression. At n = 13 a
--    long edge cycled through only 6 images, repeating every 4 tiles; at
--    n = 10 only 5 of the 10 images ever appeared at all.
-- 2. Swapping in a proper avalanche hash killed the cycling but then
--    collided like any random sampling -- ~500 cases of the same image
--    drawn twice in a row across n = 6..39.
--
-- Dealing from a shuffled deck gets both properties at once.
local function tileSequence(count, seed, n)
  local seq = {}
  if n <= 0 then return seq end
  if n == 1 then
    for i = 1, count do seq[i] = 1 end
    return seq
  end

  -- xorshift32, seeded per edge so the four edges differ.
  local s = (seed * 0x9E3779B1) & MASK32
  if s == 0 then s = 0x9E3779B1 end
  local function rnd()
    s = (s ~ (s << 13)) & MASK32
    s = s ~ (s >> 17)
    s = (s ~ (s << 5)) & MASK32
    return s
  end

  local prev
  while #seq < count do
    local deck = {}
    for k = 1, n do deck[k] = k end
    for k = n, 2, -1 do -- Fisher-Yates
      local j = rnd() % k + 1
      deck[k], deck[j] = deck[j], deck[k]
    end
    -- Stop a repeat straddling the boundary between two decks.
    if deck[1] == prev then deck[1], deck[2] = deck[2], deck[1] end
    for k = 1, n do
      if #seq >= count then break end
      seq[#seq + 1] = deck[k]
      prev = deck[k]
    end
  end
  return seq
end

local function rect(x, y, w, h) return { x = x, y = y, w = w, h = h } end

-- Is this screen excluded? M.skipPattern may be a single Lua pattern or a
-- table of them; a table is the only way to express "or", since Lua patterns
-- have no alternation.
local function isSkipped(screen)
  local name = screen:name() or ""
  local pats = M.skipPattern
  if type(pats) == "string" then return name:match(pats) ~= nil end
  if type(pats) ~= "table" then return false end
  for _, p in ipairs(pats) do
    if name:match(p) then return true end
  end
  return false
end

local function addFill(els, spec, f)
  els[#els + 1] = { type = "rectangle", action = "fill", fillColor = spec.fill, frame = f }
end

local function addImage(els, img, f)
  els[#els + 1] = { type = "image", image = img, frame = f, imageScaling = "scaleToFit" }
end

-- Lay tiles along an edge, cycling through every image the edge has.
--
-- Tile length comes from the image's aspect ratio applied to the current gap
-- thickness, never from its raw pixel size -- hs.image reports @2x pixels as
-- points, and the gap width is whatever AeroSpace says today. The count is
-- then rounded and each tile nudged, so tiles fill the edge exactly with no
-- part-tile seam at the far end.
local function addTiles(els, imgs, f, horizontal, seed)
  if #imgs == 0 then return end
  local size = imgs[1]:size()
  if size.w <= 0 or size.h <= 0 then return end

  if horizontal then
    local unit = f.h * (size.w / size.h)
    local count = math.max(1, math.floor(f.w / unit + 0.5))
    local tw = f.w / count
    local seq = tileSequence(count, seed, #imgs)
    for i = 1, count do
      addImage(els, imgs[seq[i]], rect(f.x + (i - 1) * tw, f.y, tw, f.h))
    end
  else
    local unit = f.w * (size.h / size.w)
    local count = math.max(1, math.floor(f.h / unit + 0.5))
    local th = f.h / count
    local seq = tileSequence(count, seed, #imgs)
    for i = 1, count do
      addImage(els, imgs[seq[i]], rect(f.x, f.y + (i - 1) * th, f.w, th))
    end
  end
end

local EDGE_SEED = { top = 1, bottom = 2, left = 3, right = 4 }

local function addEdge(els, spec, key, f, horizontal)
  if f.w <= 0 or f.h <= 0 then return end
  addFill(els, spec, f)

  local imgs = collectEdgeImages(spec, key)
  if #imgs == 0 then return end

  local edge = spec.edges[key] or {}
  if edge.mode == "stretch" then
    addImage(els, imgs[1], f)
  else
    addTiles(els, imgs, f, horizontal, EDGE_SEED[key] or 0)
  end
end

-- Fill the wedge between a square inner corner and the rounded corner macOS
-- gives windows: the corner point, then the quarter arc back to it.
local function addNotch(els, spec, px, py, cx, cy, R, a1, a2)
  if R <= 0 then return end
  local pts = { { x = px, y = py } }
  for i = 0, 12 do
    local a = a1 + (a2 - a1) * (i / 12)
    pts[#pts + 1] = { x = cx + math.cos(a) * R, y = cy + math.sin(a) * R }
  end
  els[#els + 1] = {
    type = "segments", coordinates = pts, closed = true,
    action = "fill", fillColor = spec.fill,
  }
end

local function addNotches(els, spec, x, y, w, h, R)
  local PI = math.pi
  R = math.min(R, w * 0.5, h * 0.5)
  addNotch(els, spec, x, y, x + R, y + R, R, PI, 1.5 * PI)                 -- top left
  addNotch(els, spec, x + w, y, x + w - R, y + R, R, 1.5 * PI, 2 * PI)     -- top right
  addNotch(els, spec, x + w, y + h, x + w - R, y + h - R, R, 0, 0.5 * PI)  -- bottom right
  addNotch(els, spec, x, y + h, x + R, y + h - R, R, 0.5 * PI, PI)         -- bottom left
end

local function addCorner(els, spec, key, f)
  if f.w <= 0 or f.h <= 0 then return end
  addFill(els, spec, f)
  local img = loadImage(spec, spec.corners[key])
  if img then addImage(els, img, f) end
end

local function buildFor(screen, spec)
  local outer = screen:fullFrame()  -- canvas covers the whole panel
  local usable = screen:frame()     -- what AeroSpace actually tiles into
  local g = aerogaps.forScreen(screen) -- per-side widths, straight from AeroSpace

  -- Offset of the tiling area within the canvas: the menu bar, and the Dock
  -- if it reserves space.
  -- The canvas starts just above the tiling area rather than at the top of
  -- the panel, so it clears the menu bar. See M.menuBarOverscan.
  local topInset = usable.y - outer.y
  local canvasTop = math.max(0, topInset - M.menuBarOverscan)
  local canvas = {
    x = outer.x, y = outer.y + canvasTop,
    w = outer.w, h = outer.h - canvasTop,
  }

  -- Offset of the tiling area within the canvas.
  local ox, oy = usable.x - outer.x, topInset - canvasTop
  local W, H = usable.w, usable.h
  local iw, ih = W - g.left - g.right, H - g.top - g.bottom

  -- The window rect in canvas coordinates, pulled in by windowEdgeOverlap so
  -- the ground covers the window's own shadow rather than stopping short of
  -- it. Compositions still work to the un-overlapped band (see cctx below),
  -- so this only ever adds plain ground, never motifs, over the window edge.
  local ov = math.max(0, M.windowEdgeOverlap)
  local inx, iny = ox + g.left + ov, oy + g.top + ov
  local giw, gih = math.max(0, iw - 2 * ov), math.max(0, ih - 2 * ov)

  local els = {}

  -- Ground laid down as four strips around the window rect.
  --
  -- Drawing strips, rather than filling the canvas and cutting a hole, is
  -- deliberate. hs.canvas cannot express "clip to outside this shape":
  -- reversePath and even-odd composite paths were both measured clipping to
  -- the *interior* instead, which puts a full-canvas fill straight over every
  -- window. Strips cannot make that mistake -- the window area is never part
  -- of any rectangle drawn here.
  --
  -- The strips extend to the canvas edges, which also covers the 1pt sliver
  -- of desktop between the menu bar and the tiling area.
  addFill(els, spec, rect(0, 0, canvas.w, iny))
  addFill(els, spec, rect(0, iny + gih, canvas.w, canvas.h - (iny + gih)))
  addFill(els, spec, rect(0, iny, inx, gih))
  addFill(els, spec, rect(inx + giw, iny, canvas.w - (inx + giw), gih))

  -- Round off the inner boundary to match macOS window corners.
  addNotches(els, spec, inx, iny, giw, gih, M.cornerRadius)

  local cctx
  if spec.composition then
    cctx = {
      W = W, H = H,
      ix = g.left, iy = g.top, iw = iw, ih = ih,
      ox = ox, oy = oy,
      gaps = g, seed = spec.seed or 7, time = 0,
      motion = spec.motion,
    }
    local ok, out = pcall(spec.composition, cctx)
    if ok and type(out) == "table" then
      for _, e in ipairs(out) do els[#els + 1] = e end
    else
      print("screenframe: composition failed: " .. tostring(out))
    end
  else
    -- Image tiling. Strips are positioned inside the tiling area and sized
    -- to the gaps, so tile proportions are unaffected by the menu bar.
    addCorner(els, spec, "topLeft", rect(ox, oy, g.left, g.top))
    addCorner(els, spec, "topRight", rect(ox + W - g.right, oy, g.right, g.top))
    addCorner(els, spec, "bottomLeft", rect(ox, oy + H - g.bottom, g.left, g.bottom))
    addCorner(els, spec, "bottomRight",
      rect(ox + W - g.right, oy + H - g.bottom, g.right, g.bottom))

    addEdge(els, spec, "top", rect(ox + g.left, oy, iw, g.top), true)
    addEdge(els, spec, "bottom",
      rect(ox + g.left, oy + H - g.bottom, iw, g.bottom), true)
    addEdge(els, spec, "left", rect(ox, oy + g.top, g.left, ih), false)
    addEdge(els, spec, "right",
      rect(ox + W - g.right, oy + g.top, g.right, ih), false)
  end

  local c = hs.canvas.new(canvas)
  c:replaceElements(els)
  c:level(hs.canvas.windowLevels.floating) -- above windows, below the menu bar
  c:behaviorAsLabels({ "canJoinAllSpaces", "stationary" })
  c:clickActivating(false)
  -- Track no mouse events at all, so clicks fall through to whatever is under.
  c:canvasMouseEvents(false, false, false, false)
  c:show()

  -- Optional animation hook. A composition may set `animate` on the context
  -- table it was handed; if it does, it gets the finished canvas and may drive
  -- it on a timer of its own. A composition that sets nothing is unaffected,
  -- and pcall means a broken animator cannot stop the frame from drawing.
  --
  -- Animators are responsible for stopping themselves. M.rebuildCount is the
  -- generation counter they check: a theme switch, screen change, gap change
  -- or frame-off all bump it, and a tick that sees a stale value must not
  -- touch its canvas -- it has already been deleted.
  if cctx and type(cctx.animate) == "function" then
    pcall(cctx.animate, c)
  end

  return c
end

--------------------------------------------------------------------
-- PUBLIC
--------------------------------------------------------------------

-- Counts full rebuilds. A static frame should rebuild once and then sit
-- still; if this climbs while nothing is happening, a watcher is firing in a
-- loop rather than the compositor being busy.
M.rebuildCount = 0

function M.rebuild()
  M.rebuildCount = M.rebuildCount + 1
  for _, c in ipairs(canvases) do c:delete() end
  canvases = {}
  images = {}

  if not M.isEnabled() then
    if menu then M.refreshMenu() end
    return 0
  end

  local name = M.currentTheme()
  local spec = loadTheme(name)

  -- Plugging in a different panel can make the theme that is already on stop
  -- fitting. Say so and keep drawing it: switching someone's theme out from
  -- under them because they docked a laptop would be worse than a wrong-
  -- looking frame, and the menu shows the same reason next to it.
  local issues = M.themeIssues(name, spec)
  if #issues > 0 then
    print(("screenframe: %s no longer fits -- %s"):format(name, table.concat(issues, "; ")))
  end

  for _, screen in ipairs(hs.screen.allScreens()) do
    if not isSkipped(screen) then
      canvases[#canvases + 1] = buildFor(screen, spec)
    end
  end

  if menu then M.refreshMenu() end
  return #canvases
end

-- `force` skips the fitness check. Nothing in the UI passes it; it exists so
-- a theme can still be put on deliberately from the command line while its
-- requirements are being worked out.
function M.setTheme(name, force)
  local available = M.listThemes()
  for _, candidate in ipairs(available) do
    if candidate == name then
      local issues = (not force) and M.themeIssues(name) or {}
      if #issues > 0 then
        hs.alert.closeAll()
        hs.alert.show(name .. " does not fit:\n" .. table.concat(issues, "\n"), 3)
        print(("screenframe: %s not set -- %s"):format(name, table.concat(issues, "; ")))
        return false
      end
      hs.settings.set(SETTING, name)
      M.rebuild()
      hs.alert.closeAll()
      hs.alert.show("Frame theme: " .. name, 1)
      return true
    end
  end
  hs.alert.show("No such theme: " .. tostring(name), 2)
  return false
end

-- Cycles only through themes that fit the attached screens, so a hotkey
-- bound to this can never land on a greyed-out one.
function M.nextTheme()
  local facts = M.screenFacts()
  local available = {}
  for _, name in ipairs(M.listThemes()) do
    if #M.themeIssues(name, nil, facts) == 0 then available[#available + 1] = name end
  end
  if #available == 0 then
    hs.alert.show("No theme fits the attached screens", 2)
    return false
  end

  local current = M.currentTheme()
  for i, name in ipairs(available) do
    if name == current then
      return M.setTheme(available[(i % #available) + 1])
    end
  end
  return M.setTheme(available[1])
end

-- Render what the frame is actually drawing to a PNG. This reads back
-- Hammerspoon's own canvas rather than capturing the screen, so it needs no
-- Screen Recording permission and shows the band against transparency.
--   hs -c 'screenframe.snapshot("/tmp/frame.png")'
function M.snapshot(path, index)
  local c = canvases[index or 1]
  if not c then return "no canvas (frame off, or screen skipped)" end
  local img = c:imageFromCanvas()
  if not img then return "canvas render failed" end
  img:saveToFile(path)
  return path
end

-- Report what the frame thinks it should be, for debugging.
function M.status()
  local name = M.currentTheme()
  local spec = loadTheme(name)
  local lines = {
    "theme: " .. tostring(name) ..
      (spec.composition and " (procedural)" or " (image tiles)") ..
      (spec.deprecated and " [DEPRECATED]" or ""),
    "cornerRadius: " .. M.cornerRadius,
  }
  for _, issue in ipairs(M.themeIssues(name, spec)) do
    lines[#lines + 1] = "DOES NOT FIT: " .. issue
  end
  for _, screen in ipairs(hs.screen.allScreens()) do
    local skipped = isSkipped(screen) and " [skipped]" or ""
    local g = aerogaps.forScreen(screen)
    local o, u = screen:fullFrame(), screen:frame()
    lines[#lines + 1] = string.format(
      "%s%s  panel=%dx%d  tiling=(%d,%d %dx%d)  gaps t=%d b=%d l=%d r=%d  [%s]",
      screen:name(), skipped, o.w, o.h, u.x, u.y, u.w, u.h,
      g.top, g.bottom, g.left, g.right,
      g.source or ("FALLBACK " .. aerogaps.fallback .. "pt -- no gaps parsed"))
  end
  return table.concat(lines, "\n")
end

--------------------------------------------------------------------
-- FITNESS
-- There is one active theme and rebuild() paints it on every attached
-- screen, so a theme has to suit all of them at once. This decides which
-- themes the menu offers: a theme that cannot work on one attached panel
-- is greyed out rather than drawn wrong on that panel.
--
-- A theme says what it needs of a panel, in theme.lua:
--
--   requires = {
--     minGap = 40,                        -- pt of band its motifs need
--     aspect = { min = 1.2, max = 2.6 },  -- panel aspect it is verified for
--     tiles  = { h = 20, v = 8 },         -- per-edge tile counts its images
--                                         -- were generated for
--   }
--
-- Every field is optional, and a theme that declares nothing fits anything.
-- That default is the honest one: the engine sizes image tiles from their
-- aspect ratio and compositions draw along the ring, so both adapt to the
-- panel on their own. Measured on a 2560x1080 panel and a 2048x1152 one
-- side by side, all 38 themes here drew identically proportioned motifs and
-- put nothing whatsoever inside the window rect. Declare a requirement only
-- where there is a reason for it -- a swept aspect range, a generated tile
-- count -- never on suspicion.
--------------------------------------------------------------------

-- Screen facts the checks below need, gathered once. aerogaps re-reads and
-- re-parses aerospace.toml on every call, so asking per theme per screen
-- would read that file 76 times to draw one menu.
local function screenFacts()
  local facts = {}
  for _, screen in ipairs(hs.screen.allScreens()) do
    if not isSkipped(screen) then
      local u = screen:frame()
      local g = aerogaps.forScreen(screen)
      -- Tile counts by the same arithmetic addTiles() uses: a 2:1 tile at
      -- the band's thickness, rounded so tiles fill the edge exactly.
      local iw, ih = u.w - g.left - g.right, u.h - g.top - g.bottom
      facts[#facts + 1] = {
        name = screen:name() or "screen",
        aspect = (u.h > 0) and (u.w / u.h) or 0,
        gap = math.min(g.top, g.bottom, g.left, g.right),
        tilesH = (g.top > 0) and math.max(1, math.floor(iw / (2 * g.top) + 0.5)) or 0,
        tilesV = (g.left > 0) and math.max(1, math.floor(ih / (2 * g.left) + 0.5)) or 0,
      }
    end
  end
  return facts
end
M.screenFacts = screenFacts

-- An image theme whose generator has never been run draws as a plain colour
-- band -- which looks exactly like a theme that is *meant* to be a plain
-- colour band. Saying so is the difference between "this theme is dull" and
-- "you have one command left to run".
local function tilesMissing(dir)
  if hs.fs.attributes(dir .. "composition.lua") then return false end
  -- hs.fs.dir returns (iterator, directory-object), and the iterator needs
  -- that second value as its state -- `for x in pcall_result` alone drops it
  -- and the iterator raises "directory metatable expected".
  local ok, iter, dirObj = pcall(hs.fs.dir, dir)
  if not ok or not iter then return false end
  local hasGenerator, hasTiles = false, false
  for file in iter, dirObj do
    if file == "generate.py" or file == "build.py" then hasGenerator = true end
    if file:match("%.png$") then hasTiles = true end
  end
  return hasGenerator and not hasTiles
end

-- Why this theme cannot be drawn on the screens attached right now. Empty
-- means it can. `facts` is optional; pass one from screenFacts() when
-- checking many themes in a row.
function M.themeIssues(name, spec, facts)
  spec = spec or loadTheme(name, true)
  local issues = {}

  if tilesMissing(spec.dir) then
    issues[#issues + 1] = "tiles not generated"
  end

  local req = spec.requires
  if not req then return issues end

  for _, s in ipairs(facts or screenFacts()) do
    if req.minGap and s.gap < req.minGap then
      issues[#issues + 1] = string.format("%s: %dpt gap, needs %dpt",
        s.name, s.gap, req.minGap)
    end

    if req.aspect then
      local lo = req.aspect.min or 0
      local hi = req.aspect.max or math.huge
      -- A hair of tolerance: a panel sitting on a declared bound should
      -- pass, and these are floats.
      if s.aspect < lo - 0.01 or s.aspect > hi + 0.01 then
        issues[#issues + 1] = string.format("%s: %.2f:1, verified %.2f-%.2f:1",
          s.name, s.aspect, lo, hi)
      end
    end

    -- Only an edge laying MORE tiles than the theme was built for is a
    -- problem: the extra tiles are variants the generator never filled, so
    -- they come out bare. Fewer is fine -- it only means the last variant
    -- or two never gets drawn.
    if req.tiles then
      local h, v = req.tiles.h, req.tiles.v
      if (h and s.tilesH > h) or (v and s.tilesV > v) then
        issues[#issues + 1] = string.format("%s: lays %dx%d tiles, built for %dx%d",
          s.name, s.tilesH, s.tilesV, h or s.tilesH, v or s.tilesV)
      end
    end
  end

  return issues
end

function M.isThemeFit(name)
  return #M.themeIssues(name) == 0
end

--------------------------------------------------------------------
-- MENU BAR
--------------------------------------------------------------------

function M.refreshMenu()
  if not menu then return end
  local current = M.currentTheme()
  local on = M.isEnabled()

  menu:setTitle(on and "▣" or "▢")

  -- Gathered once for the whole menu, not per theme: see screenFacts().
  local facts = M.screenFacts()

  local items = {
    { title = on and "Turn frame OFF" or "Turn frame ON",
      fn = function() M.toggle() end },
  }

  -- A screen with no gap gets no frame, whatever theme is picked -- there is
  -- no margin to draw in. That is silent and looks identical to the frame
  -- being broken, and it is what a newly plugged-in monitor does by default,
  -- since AeroSpace gap values are matched per monitor name. Say which screen
  -- and what to edit.
  for _, s in ipairs(facts) do
    if s.gap <= 0 then
      items[#items + 1] = { title = ("! %s: no gap set, nothing to draw in"):format(s.name),
        disabled = true }
    end
  end

  items[#items + 1] = { title = "-" }
  -- Themes are banded into sections, separated in the menu. Only `deprecated`
  -- is tagged -- a theme being quiet, or being one of a large family, is not
  -- the same as it being retired.
  --
  --   1  main       the themes actually reached for
  --   2  textile    a large family, kept together so it cannot swamp the list
  --   3  secondary  fine but rarely wanted
  --   4  deprecated superseded, kept only for reference
  local BANDS = 4
  local band = {}
  for i = 1, BANDS do band[i] = {} end

  for _, name in ipairs(M.listThemes()) do
    local spec = loadTheme(name, true)
    -- A theme that cannot be drawn on every attached screen is shown, greyed,
    -- with the reason. Hiding it would leave the user wondering where it went
    -- and give them nothing to act on; the reason is usually actionable.
    local issues = M.themeIssues(name, spec, facts)
    local entry = {
      title = name .. (spec.deprecated and "  (old)" or "")
        .. (#issues > 0 and ("  -- " .. issues[1]) or ""),
      checked = (name == current),
      disabled = #issues > 0,
      fn = function() M.setTheme(name) end,
    }

    local i
    if spec.deprecated then
      i = 4
    elseif spec.group == "textile" or name:match("^textile") then
      i = 2
    elseif spec.secondary then
      i = 3
    else
      i = 1
    end
    table.insert(band[i], entry)
  end

  for i = 1, BANDS do
    if #band[i] > 0 then
      table.sort(band[i], function(a, b) return a.title < b.title end)
      -- Band 1 continues the list started above the themes; every later band
      -- opens with its own separator.
      if i > 1 then items[#items + 1] = { title = "-" } end
      for _, e in ipairs(band[i]) do items[#items + 1] = e end
    end
  end
  items[#items + 1] = { title = "-" }
  items[#items + 1] = { title = "Reload frame", fn = function() M.rebuild() end }
  menu:setMenu(items)
end

function M.enableMenu()
  if menu then return end
  menu = hs.menubar.new()
  if menu then
    menu:setTitle("▢")
    M.refreshMenu()
  end
end

--------------------------------------------------------------------
-- WATCHERS
--------------------------------------------------------------------

-- Coalesced redraw. Each watcher event REPLACES any pending rebuild rather
-- than queuing another one.
--
-- This matters more than it looks: an earlier version called
-- hs.timer.doAfter() directly in each callback, so writing a theme's images
-- (hundreds of files) queued hundreds of independent timers and ran hundreds
-- of full rebuilds, pushing Hammerspoon to >12% CPU for as long as the writes
-- continued. One pending timer, always cancelled and rescheduled, makes a
-- burst of writes cost exactly one rebuild.
local pendingRebuild = nil

local function scheduleRebuild(delay)
  if pendingRebuild then pendingRebuild:stop() end
  pendingRebuild = hs.timer.doAfter(delay or 1.5, function()
    pendingRebuild = nil
    M.rebuild()
  end)
end

-- Redraw when displays change (dock, undock, resolution, lid open/close).
M.screenWatcher = hs.screen.watcher.new(function() scheduleRebuild(0.5) end)
M.screenWatcher:start()

-- Redraw when the AeroSpace config changes, so gap edits apply live.
local aeroPath = aerogaps.configPath()
if aeroPath then
  M.configWatcher = hs.pathwatcher.new(aeroPath, function() scheduleRebuild(0.5) end)
  M.configWatcher:start()
end

-- Menu-only refresh, for when the set of themes changes but the drawn frame
-- cannot have. Same coalescing discipline as scheduleRebuild.
local pendingMenu = nil

local function scheduleMenuRefresh(delay)
  if pendingMenu then pendingMenu:stop() end
  pendingMenu = hs.timer.doAfter(delay or 2.0, function()
    pendingMenu = nil
    M.refreshMenu()
  end)
end

-- Redraw when the ACTIVE theme's files change.
--
-- Scoping this to the active theme matters a great deal. Watching all of
-- frame/ indiscriminately means any theme's files being written -- a
-- generator emitting a few hundred PNGs, say -- forces a full redraw of a
-- completely unrelated active theme. Measured at 7 rebuilds in 10 seconds and
-- ~42% CPU while two theme generators were running. A change under another
-- theme's folder can only affect the MENU, so that is all it refreshes.
M.themeWatcher = hs.pathwatcher.new(M.dir, function(files)
  local activeDir = M.dir .. tostring(M.currentTheme()) .. "/"
  for _, f in ipairs(files or {}) do
    if f:find(activeDir, 1, true) then
      scheduleRebuild(2.0)
      return
    end
  end
  scheduleMenuRefresh(3.0)
end)
M.themeWatcher:start()

M.enableMenu()
M.rebuild()

return M
