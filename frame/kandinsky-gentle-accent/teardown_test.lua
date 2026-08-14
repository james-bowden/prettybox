--------------------------------------------------------------------
-- teardown_test.lua -- regression test for the animator's stop conditions.
--
-- These escaped once and cost 39% of a core: the animator survived a theme
-- switch and went on driving a deleted canvas. So they are tested offline
-- now, against fakes, with no Hammerspoon involved:
--
--     /tmp/luaenv/bin/python -c "import lupa; lupa.LuaRuntime().eval('loadfile')(
--         'teardown_test.lua')()"
--
-- or simply:  lua teardown_test.lua
--
-- The scenario that broke is TEST 1. screenframe.lua calls M.rebuild() at the
-- bottom of its own file, so the first build of the frame happens INSIDE
-- require("screenframe") -- before init.lua has run `screenframe = ...`. The
-- global is therefore absent when animate() is called, and any generation
-- captured at that moment is nil. The animator has to notice the real
-- generation later, on its own.
--------------------------------------------------------------------

local COMP = (...) or "composition.lua"

--------------------------------------------------------------------
-- Fakes
--------------------------------------------------------------------

local clock = 0
local fakeTimer = {}

local function newFakeTimer(interval, fn)
  local t = { interval = interval, fn = fn, running = true }
  function t:stop() self.running = false; fakeTimer.stopped = fakeTimer.stopped + 1 end
  fakeTimer.created = fakeTimer.created + 1
  fakeTimer.last = t
  return t
end

hs = {
  timer = {
    doEvery = newFakeTimer,
    secondsSinceEpoch = function() return clock end,
  },
}

local function newFakeCanvas(nGround, nEls)
  local c = { writes = 0, showing = true, deleted = false }
  function c:elementCount() return nGround + nEls end
  function c:elementAttribute(i, key, value)
    if value == nil then
      -- Only the first composition element carries the id.
      if key == "id" and i == nGround + 1 then return "kandinsky-gentle-accent" end
      return nil
    end
    assert(not self.deleted or true) -- a deleted canvas still accepts writes
    self.writes = self.writes + 1
    return self
  end
  function c:isShowing() return self.showing end
  function c:delete() self.deleted = true; self.showing = false end
  return c
end

local function reset()
  fakeTimer.created, fakeTimer.stopped, fakeTimer.last = 0, 0, nil
  rawset(_G, "__kandinskyMotionRegistry", nil)
  rawset(_G, "screenframe", nil)
end

local function reg() return rawget(_G, "__kandinskyMotionRegistry") end

local function tickN(n)
  for _ = 1, n do
    local t = fakeTimer.last
    if t and t.running then t.fn() end
  end
end

local function build(fn, seed)
  local ctx = {
    W = 1920, H = 1055, ix = 60, iy = 60, iw = 1800, ih = 935,
    ox = 0, oy = 2, seed = seed or 5, time = 0,
    motion = { mode = "physics", fps = 10, stagger = 3 },
  }
  local els = fn(ctx)
  return ctx, els
end

local pass, fail = 0, 0
local function check(name, ok, detail)
  if ok then
    pass = pass + 1
    print(("  ok   %s"):format(name))
  else
    fail = fail + 1
    print(("  FAIL %s   %s"):format(name, detail or ""))
  end
end

--------------------------------------------------------------------

local fn = assert(loadfile(COMP))()
print("teardown_test: " .. COMP)

----------------------------------------------------------------
print("\nTEST 1  the reload case: screenframe global absent at animate time")
----------------------------------------------------------------
reset()
local ctx, els = build(fn)
local canvas = newFakeCanvas(8, #els)
ctx.animate(canvas)
check("timer created", fakeTimer.created == 1)
check("generation not captured yet", reg().gen == nil)

-- init.lua finishes the require and assigns the global.
rawset(_G, "screenframe", { rebuildCount = 1 })
tickN(1)
check("generation latched on the first tick that can see it", reg().gen == 1,
      "gen = " .. tostring(reg().gen))

local before = canvas.writes
tickN(5)
check("still animating while the generation is unchanged", canvas.writes > before)

-- setTheme("kandinsky") -> a full rebuild -> rebuildCount increments, and the
-- new theme has no animate, so nothing re-registers.
_G.screenframe.rebuildCount = 2
canvas:delete()
local atSwitch = canvas.writes
tickN(10)
check("timer stopped on the theme switch", fakeTimer.stopped == 1)
check("no further writes to the deleted canvas", canvas.writes == atSwitch,
      ("%d extra writes"):format(canvas.writes - atSwitch))
check("worlds released", #reg().worlds == 0)

----------------------------------------------------------------
print("\nTEST 2  the runtime case: global present when animate is called")
----------------------------------------------------------------
reset()
rawset(_G, "screenframe", { rebuildCount = 7 })
ctx, els = build(fn)
canvas = newFakeCanvas(8, #els)
ctx.animate(canvas)
check("generation captured immediately", reg().gen == 7)
tickN(3)
_G.screenframe.rebuildCount = 8
tickN(2)
check("timer stopped on rebuild", fakeTimer.stopped == 1)

----------------------------------------------------------------
print("\nTEST 3  canvas liveness, with no screenframe global at all")
----------------------------------------------------------------
reset()
ctx, els = build(fn)
canvas = newFakeCanvas(8, #els)
ctx.animate(canvas)
tickN(3)
check("running", fakeTimer.stopped == 0)
canvas:delete()   -- isShowing() now false; writes would still succeed
local atDelete = canvas.writes
tickN(40)         -- liveness is checked once a second
check("stopped by the liveness check alone", fakeTimer.stopped == 1)
check("stopped within about a second of writing to a dead canvas",
      canvas.writes - atDelete <= 12 * 30,
      ("%d extra writes"):format(canvas.writes - atDelete))
local settled = canvas.writes
tickN(20)
check("and then writes nothing at all", canvas.writes == settled,
      ("%d more"):format(canvas.writes - settled))

----------------------------------------------------------------
print("\nTEST 4  a second build supersedes the first")
----------------------------------------------------------------
reset()
rawset(_G, "screenframe", { rebuildCount = 3 })
ctx, els = build(fn)
local c1 = newFakeCanvas(8, #els)
ctx.animate(c1)
local firstTimer = fakeTimer.last
_G.screenframe.rebuildCount = 4
clock = clock + 5
local ctx2, els2 = build(fn)
local c2 = newFakeCanvas(8, #els2)
ctx2.animate(c2)
check("old timer stopped by the new build", firstTimer.running == false)
check("exactly one world registered", #reg().worlds == 1)
check("registry tracks the new generation", reg().gen == 4)

----------------------------------------------------------------
print("\nTEST 5  two screens in one build share one timer")
----------------------------------------------------------------
reset()
rawset(_G, "screenframe", { rebuildCount = 11 })
ctx, els = build(fn)
local ca = newFakeCanvas(8, #els)
ctx.animate(ca)
local created1 = fakeTimer.created
ctx2, els2 = build(fn, 9)
local cb = newFakeCanvas(8, #els2)
ctx2.animate(cb)
check("no second timer", fakeTimer.created == created1)
check("both canvases registered", #reg().worlds == 2)
tickN(2)
check("both are being written", ca.writes > 0 and cb.writes > 0)

----------------------------------------------------------------
print("\nTEST 6  the panic button")
----------------------------------------------------------------
reset()
rawset(_G, "screenframe", { rebuildCount = 1 })
ctx, els = build(fn)
canvas = newFakeCanvas(8, #els)
ctx.animate(canvas)
check("global installed", type(rawget(_G, "kandinskyMotionStop")) == "function")
rawget(_G, "kandinskyMotionStop")()
check("timer stopped", fakeTimer.last.running == false)
local afterStop = canvas.writes
tickN(5)
check("no writes after the stop", canvas.writes == afterStop)

----------------------------------------------------------------
print("\nTEST 7  mode = off creates nothing")
----------------------------------------------------------------
reset()
local ctxOff = {
  W = 1920, H = 1055, ix = 60, iy = 60, iw = 1800, ih = 935,
  ox = 0, oy = 2, seed = 5, time = 0, motion = { mode = "off" },
}
local elsOff = fn(ctxOff)
check("still frame produced", #elsOff > 0)
check("no animate offered", ctxOff.animate == nil)
check("no timer created", fakeTimer.created == 0)

----------------------------------------------------------------
print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
return true
