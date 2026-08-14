# kandinsky-gentle-accent — Gentle Accent, adrift

The animated Kandinsky theme, **now shipping still**. `../kandinsky/`
inventories his vocabulary; `../kandinsky-minimal/` composes the way he
composed; this one was built to **move**, and the machinery to move it is all
still here behind `mode` in `theme.lua`.

> **Motion is OFF.** 2fps for ~3.8% of a core bought drift you could barely
> perceive, and the user's verdict was that it was not worth it. With no timer
> the whole cost model below stops applying — it is a **per-frame** model, and
> there are no frames. The composition was rebuilt for that: **126–165
> elements** instead of 18, spread over all four edges. Set `mode` back to
> `"physics"` or `"drift"` and the 18-element budget comes back automatically;
> nothing else needs changing.

Same ring coordinates `(s, t)` as both — `s` along the band's centre line,
wrapping at the perimeter, `t` across it from `-0.5` outer to `+0.5` inner.
`s` wrapping is what makes drift pleasant: a sign travels the whole frame and
comes back, and corners are handled for free.

## The painting

**Gentle Accent (1934)**, Paris period — not the Bauhaus canvases. Warm pale
cream ground, softly mottled; small biomorphic signs — domes on stems,
scallops and kidneys, bicolour lozenges, rows of dots, combs, nested arches,
little striped rectangles — arranged along fine horizontal rules, like marks
written on staves.

**That last observation is the whole design.** A frame band *is* a register: a
long thin horizontal strip that things sit on, hang from, and travel along.
Everything here follows from taking it seriously, and it is the first reading
of this frame that has fitted the shape of the thing being decorated rather
than being bent to it.

- **The rules are static.** They are the staves; the signs move on them. They
  follow the ring vertex by vertex so they bend around corners — and because
  they are never transformed, they are free (see the cost model).
- **Signs drift mostly along `s`**, at a `t` held near their register by a
  weak spring, so the frame reads as writing rather than as a lava lamp.
- **The palette is chalky.** Dusty pink, peach, coral, salmon, turquoise,
  teal, mint, lilac, pale yellow, muted brick, olive. Values were sampled off
  the canvas with ImageMagick and lifted: the reproduction is a photograph of
  an aged surface whose own ground reads about `0.84/0.80/0.70`, so raw values
  transplanted onto paper white all arrive muddy. Each was scaled to keep
  roughly the contrast it has against the painting's own ground. There is no
  saturated primary in Gentle Accent and there is none in the box here.
- **Black is a hairline, never a mass.** The rules, the outlines round the
  lozenges and arches, the stems. Nothing is a black disc.
- **Concentric circles** remain — the favourite motif — but Paris-period soft:
  small, chalky, closed with a hairline rather than glowing.

### The ground is a shared constant

    fill = { red = 0.988, green = 0.975, blue = 0.932, alpha = 1 }

All three Kandinsky themes use this exact value, deliberately, so they read as
one family. It is a warm cream — a sheet, not a screen white. **Copy it; do
not re-choose it.** The mottling that the painting has comes from three very
low-alpha radial blooms in the static layer, not from the fill.

It used to be `0.985/0.982/0.976`, which is near-neutral, and the palette was
sampled and lifted against *that*. Moving to a distinctly yellower sheet costs
the warm end of the box some contrast and gives the cool end some, which is
one fact seen from two sides. Measured as CIE ΔE76 against the paper:

| lost most | ΔE | gained | ΔE |
| --- | --- | --- | --- |
| straw, paleYellow | −4.9 | turquoise, lilac | +1.7 |
| amber | −4.6 | blueGrey | +1.2 |
| softOrange, olive | −3.7 | mauve, rose, plum | ~0 |
| peach | −3.4 | | |

Most of it is slack — amber and paleYellow still stand 64 ΔE off the paper.
**Four pigments were actually at risk and only those four were changed**, each
deepened just far enough to sit where it sat before: `sage` 17.5 → 21.4,
`straw` 30.4 → 36.0, `peach` 30.4 → 34.4, `softOrange` 42.4 → 46.1. `sage` is
the one that mattered: below about 20 ΔE a flat chalky fill stops reading as a
pigment *on* the paper and starts reading as a stain *in* it.

## Motion — present, and switched off

All three modes are selectable in `theme.lua`, and everything below still
works; `"off"` is the shipping setting and creates no `hs.timer` at all.

- **`drift`** — each sign carries a velocity in `(s, t)`. `s` wraps freely,
  `t` reflects off the band edges.
- **`physics`** (default) — plus soft collisions between signs and a weak
  mid-range attraction, so they gather and let go.

Plus, everywhere: a scale pulse of a few percent over 11–28 seconds, and slow
rotation applied **only to forms that have no up** — circles, dots, kidneys. A
dome standing on stems or a comb hanging off a rule keeps the band's own
orientation, which already turns through 90° at each corner.

A sign takes 20–40 minutes to travel once around the frame.

### Contact rings

When two signs meet, a fine circle is born at the point of contact, expands
and fades. Not a spark — a *circle*, the theme's own motif, appearing for a
second because two things touched.

Getting the rate right took four attempts and the failures are instructive:

| trigger | result |
| --- | --- |
| any frame where the collision test fires | a ring every **1.2 s** — a strobe |
| not touching on the previous frame | a ring every **3–4 s** |
| latch set on approach (within 1.3× contact) | **silence** — the latch is always already set by the time they meet |
| **Schmitt trigger: latch at contact, release at 1.3× contact** | a ring every **~30 s** |

Two signs that have met and settled against each other generate an inward
relative velocity on most frames and chatter across the contact distance by a
fraction of a point, which is why the naive tests strobe. Each pair now rings
once per arrival and then goes quiet until it is properly clear again.

### Tuning that mattered

- **Attraction must perturb the cruise, not overwhelm it.** A steady force `F`
  against the cruise-relaxation time constant (7 s) settles at about `F·τ` of
  extra speed. At 15 pt/s² the entire population had gathered into one lump on
  the bottom edge after fifty seconds and stayed there. It is **1.2 pt/s²**.
- **Each sign relaxes toward its own cruise speed.** That, not damping, is
  what breaks clusters up: signs with different cruise speeds cannot stay
  together, and one travelling the other way drives straight through.
- **Restitution is 0.3, not 1.** Near-elastic collisions fling a small sign
  off a big one at several times its cruising speed, and anything that *snaps*
  in the corner of the eye catches it every time.
- **A register spring** returns a sign to its stave after a collision knocks
  it off. Without it the population gradually smears across the band and stops
  reading as writing.

## The composition, and the distribution problem

The band is a register; a register is a ruled line with small signs written
along it. That was true when the frame carried two of them and it is true now
that it carries eleven or twelve.

**Registers are allotted PER EDGE, and that is not a detail.** The first
attempt at a fuller frame simply raised the budget and let the existing
cluster-placer spend it: more clusters, closer together, chosen by walking
round the perimeter with lopsided gaps. Rendered, seed 9 came back with two
crowded verticals and a **completely bare top and bottom**. Walking round has
no idea where the corners are, so a single wide gap landing on one of the two
*short* edges empties that edge outright — a short edge is about seventeen
band thicknesses long and a wide gap is fifteen. The frame read as an accident
rather than as a decision, which is the whole problem: **silence has to be
chosen.**

`../kandinsky-minimal/` had already hit this and solved it, and the mechanism
was borrowed wholesale:

1. enumerate the four straight runs from the ring;
2. allot registers to them **in proportion to length, with a floor of two per
   edge** — on 16:9 that gives 4/4/2/2;
3. distribute the lopsided gaps **within** each edge, with one interior gap
   pulled almost shut so a pair of registers stacks;
4. ration the element budget **per register** (`gi/ng` of the allowance by the
   time register `gi` is done), not first-come-first-served, or whichever edge
   comes last in `s`-order starves.

Three further things were measured rather than guessed:

- **Signs per register comes from the rule's LENGTH, not from a flat quota.**
  A flat quota of six or seven crowded the short edges, whose registers are
  half as long: the pitch came out narrower than the signs and both vertical
  bands rendered as one continuous overlapping pile. It is now about one sign
  per 0.6–0.85 band thicknesses of rule, so neighbours touch here and there
  and never stack.
- **The pitch is fixed and then jittered, never accumulated.** Accumulating
  from each sign's width front-loads: the run stops when the count runs out,
  wherever that happens to be, and every register ends in a bare tail that
  reads as an unfinished line.
- **`T_REG` is narrower than it looks like it should be.** A sign here is a
  stamp *centred* on its rule with a bounding radius up to a third of a band
  thickness, so registers at `t = −0.26` hung their whole population over the
  outer edge; the first rendering came back as rows of stumps sawn off along
  the panel, and along the top, behind the menu bar. Nothing is at *risk* out
  there — but nothing is legible either. `-0.17 … 0.16`.

**Variety, not repetition.** The budget bought about twenty distinct signs
rather than more of the same three: bowls (the dome turned over), cones,
lenses, horseshoe arches with a paper core, discs on stalks, crenellations,
bead chains, crosshatch and fringes joined the domes, crescents, arcades,
lozenges, blocks, combs, staves, targets and dots. Static ornament grew the
same way — crosshatch and drop-line fringes alongside the ticks, staves and
dot rows, and dot rows are now rationed to three per composition rather than
one, which is what the painting has.

## CPU — what it actually costs

**Everything in this section is a PER-FRAME model. It applies only while a
timer is running — that is, only when `mode` is `"drift"` or `"physics"`.**
With `mode = "off"` no `hs.timer` is created at all, the canvas is drawn once
when the frame is built, and the element count stops being a budget: the
sibling `kandinsky` theme draws ~350 elements for 0.3% of a core. That is why
the shipping still composition carries 126-165 elements and the animated one
carries 18. Both numbers live in `composition.lua` and are chosen from
`cfg.mode` per composition, so nothing has to be edited by hand to switch.

This took three rounds and two wrong models. Both wrong models are recorded,
because each was falsified by a measurement that looked like it agreed with it.

### Round 1: the offline benchmark (wrong)

`bench.m` drew the element list repeatedly into a `CGBitmapContext` at retina
backing size: **1.70 ms/frame**, predicting 2.7% at 15fps. Live cost was
**41.1%**. The benchmark never touched a window, and that turned out to be
everything.

### Round 2: "it's the writes" (also wrong)

The frame cost 39.3% while driving a canvas whose window had been deleted, and
`39.3% ÷ 1050 writes/s` gives a tidy 374 µs per `elementAttribute` write. It
fitted every number available at the time. So the theme was rebuilt around
minimising writes — a static layer, per-form staggering, fewer moving parts —
which cut writes/s **fifteenfold**.

CPU went from 41.1% to 35.4%.

### Round 3: measure it properly

`probe.lua` (in this folder), run against a live Hammerspoon on its own canvas:

| phase | ms/frame |
| --- | --- |
| full screen 1920×1040, 12 elements | 10.09 |
| half 1920×520 | 9.60 |
| quarter 960×520 | 10.03 |
| band 1920×60 | 9.76 |
| tiny 400×200 | 9.82 |
| **four edge canvases, one dirtied** | **10.77** |
| full screen, `wantsLayer(true)` | 9.74 |
| full screen, 85 elements, **1 write** | 36.65 |
| full screen, 85 elements, **85 writes** | 36.84 |
| full screen, 60 elements, **canvas hidden** | **0.65** |
| 20 × 400-vertex polylines | 35.89 |

    ms per frame  =  2.05  +  0.652 x TOTAL ELEMENTS ON THE CANVAS
    CPU %         =  fps x ms-per-frame / 10

**Any mutation redraws the whole canvas.** So:

- **A static element costs exactly as much as a moving one.** There is no free
  layer. The round-2 architecture was built on the opposite belief.
- **Writes are irrelevant.** One write costs what eighty-five cost.
- **Area is irrelevant.** A 25× range of surface, flat to within 5%.
- **Splitting into four edge canvases does not help** — measured directly, not
  inferred. It is slightly *worse*, because the 2.05 ms fixed term is paid
  once per canvas redrawn. For the same per-edge update rate, `k` canvases
  cost `f(2.05k + 0.652N)` against `f(2.05 + 0.652N)`.
- **`wantsLayer(true)` does nothing.**
- **A hidden canvas is free.** The cost is genuinely the drawing, and only
  while the canvas is on screen. (This also explains the round-2 red herring:
  a `delete()`d canvas whose Lua object is still referenced keeps its window
  on screen and keeps being redrawn.)
- **Vertices cost too.** Twenty 400-vertex polylines cost as much as sixty
  circles, which is why the rules now sit on straight stretches of the band
  and need no subdivision.

Above about 60 elements the curve flattens near 37 ms — no comfort, since it
flattens only because it is already ruinous.

### The budget, and what it would cost *if the timer were running*

**None of the following applies to the shipping frame, which is still.** It is
what the numbers become the moment `mode` is not `"off"`, and it is why the
composition switches budgets rather than carrying one.

    N =  12 elements  ->  5.1 fps        N = 28  ->  2.5 fps
    N =  18 elements  ->  3.7 fps        N = 45  ->  1.6 fps
    N =  24 elements  ->  2.8 fps        N = 85  ->  0.9 fps

Measured on **the shipped composition**, on its own canvas, driving the real
`stepWorld`, at 18 elements:

| frame rate | CPU |
| --- | --- |
| **2 fps (shipped)** | **3.8%** |
| 3 fps | 5.1% |
| 5 fps | 8.0% |
| 10 fps | 17.1% |

At 22 elements the same measurement gave 4.6% at 2fps, which is why the budget
is 18: it buys the margin back.

So *animated*, the theme ran at **2 fps with a hard budget of 18 elements**,
about 3.8% of one core. Every element cost ~0.19% at 2fps whether it ever
moved or not, and that single fact shaped the whole composition: two staves
rather than eleven, one dot row rather than three, no ground blooms, no
contact rings.

**And that was the argument for turning it off.** It was never an animation,
it was a frame that breathed — signs drifting a few points a second and
rearranging themselves over twenty minutes, deliberately below the threshold
where peripheral vision notices stepping. Which is to say: 3.8% of a core for
something you are not supposed to be able to see. The user's verdict was "the
motion isn't really worth it", and the arithmetic agrees. Still, the same
frame costs one draw — call it 0.4% amortised over a session — and the
elements that were being rationed at 0.19% each are now free.

What the still budget buys, item for item: eleven or twelve registers instead
of two, spread over all four edges; one to two pieces of ornament per register
instead of one per composition; three dot rows instead of one; and about
twenty distinct signs in circulation instead of eight. `groupPitch` and
`groupCap` are gone entirely — clusters-on-a-perimeter was the wrong shape for
the budget as well as for the picture.

### Things that do not help, so nobody tries them again

Fewer writes. Staggering (`stagger` is kept as a knob and defaults to 1 — it
buys nothing and costs smoothness). Per-edge canvases. Smaller canvases.
Layer backing. In order, what *does* help: **fewer elements, fewer vertices,
lower frame rate.** Nothing else moved the number at all.

## Containment, every update

The rule from `../kandinsky/NOTES.md` applies unchanged: `hs.canvas` cannot
clip to the outside of a shape, so **nothing crossing into the window rect is
trimmed** — it draws on top of the user's windows. Overspill past the *outer*
edge is harmless; the panel edge crops it.

Because signs move, a clamp at spawn is worthless — the room available changes
under a sign as it slides onto a corner. Two mechanisms:

**Moving signs.** Every sign carries a **bounding radius in points**, computed
at build time from its actual geometry (polyline extent, circle radii and
eccentric offsets, plus half of any outline stroke). Each update the centre is
pushed **outward** along `t` until that bounding circle clears the window; if
it still does not clear — a big sign on a tight corner — the sign is **scaled
down** until it does. That is continuous in position, so it reads as the sign
breathing as it rounds the corner, not as a jump.

**Static parts.** `ringPt()` clamps every vertex as it is created and
`ringRun()` samples long runs so they **follow the ring** round a corner. This
is not tidiness: a two-point polyline whose ends straddle a corner draws a
chord *across* that corner, and the chord cuts diagonally through the window
even though both endpoints sit safely inside the band — measured at 34pt on a
60pt band in the sibling theme. Every rule goes through `ringRun()`.

### Two differences from the static themes

**The window is treated as a SQUARE rect**, and there are no
`STRAIGHT_LIMIT`/`ARC_LIMIT` constants at all. screenframe rounds the real
window corners and fills the wedge with ground, so the protected region is a
rounded rect strictly *inside* the square one: measuring against the square is
safe under any value of `screenframe.cornerRadius` and needs no fudge factor.
The whole `limitAt` tapering apparatus becomes unnecessary — the signed
distance to the window is the exact answer everywhere, corners included.

**Nothing that moves bends around a corner.** That is what lets a rigid
stamped transform be used, and it is affordable only because the vocabulary is
short signs. Signs do *rotate* to follow the band tangent, which is continuous
all the way round, so a sign riding the band never lurches at a corner. The
static rules are exempt because they are sampled along the ring at build time.

### Verifying

`sweep.py` drives the real `stepWorld` — the same function the frame runs —
for five simulated minutes per run, across twelve seeds, five screen
geometries and **all three modes**, and checks containment on **every frame**.

    python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
    /tmp/luaenv/bin/python sweep.py            # ~90s, 180 runs
    KM_SEEDS=3 KM_MINUTES=1 ... python sweep.py # quick pass

**`"off"` must be in that mode list, and it was not.** `composition.lua`
chooses its budget from `cfg.mode`, so `"off"` is the only setting that builds
the shipping composition — 126-165 elements against the animated 18. Sweeping
only `physics` and `drift` verified a frame nobody draws. `"off"` is also the
*strongest* of the three runs, not the weakest: `stepWorld` still integrates
the drift velocities with the physics disabled, so the whole still population
is dragged round the ring, corners included, and containment is checked at
every position it passes through.

(The budget used to be latched at *file load* time from the
`KANDINSKY_MOTION` global, which `sweep.py` sets *after* `loadfile`. That
happened to build the still composition and drive it with physics, which is a
fine test — arrived at by accident, and one edit away from silently becoming
no test at all. It is read per composition now.)

It runs offline, in a standalone Lua interpreter: no Hammerspoon and no
`hs -c`. `composition.lua` touches no `hs.*` API at load time, at composition
time, or inside `stepWorld` — only inside `ctx.animate`, which the sweep never
calls. Keep it that way.

The per-frame check is a **bounding** measure: each element's farthest local
point times the scale in its matrix, against the signed distance from the
element's transformed origin. That bound is conservative, so a pass is a
proof, and it costs one distance evaluation per element instead of twenty.
Every 25th frame the exact per-vertex geometry is measured too.

The static layer is measured **exactly, once**, before the simulation starts,
and skipped every frame after that — it cannot move, and a rule sampled along
the ring carries several hundred vertices, so checking it per frame made the
sweep about twenty times slower for no extra assurance.

Current result — **180 runs, 1,080,000 frames** (12 seeds × 5 geometries × 3
modes, 5 simulated minutes each at 20fps):

    worst intrusion, square window (bounding)  : 0.000pt   [clearance 1.00pt]
    worst intrusion, rounded window (bounding) : 0.000pt   [clearance 1.00pt]
    worst intrusion, exact geometry, sampled   : 0.000pt   [clearance 1.00pt]
    elements per composition                   : 16-165 (mean 63)

    off      126-165 elements     physics / drift    16-18 elements

Every one of the fifteen mode × geometry rows reports the full 1.00pt
clearance on all three measures, the still rows included. The eightfold rise
in element count did not cost a single point of margin, which is what one
would expect if the containment is a property of `place()` and `ringPath()`
rather than of how many things go through them — but it is worth having
measured, since the new vocabulary added seven sign generators and four
ornament kinds, every one of them a fresh chance to reintroduce the chord bug.

The clearance is exactly `MARGIN`, 1.0pt: the signs that are size-limited sit
precisely at the limit, by construction. Anything above zero means
something has escaped; `sweep.py` exits non-zero if it does.

**The sweep earned its keep three times, and the third was serious.**

**95pt of window.** The static ornament — crosshatch, tick combs, stacked
rules — is drawn as one self-retracing polyline each, to keep it to a single
element. That means each one contains long *connector* segments: the jump from
the end of the last vertical back to the start of the first horizontal, for
instance. Those connectors were emitted as plain two-point hops between
vertices that were each individually safe — which is exactly the chord that
`ringRun()` exists to prevent, reintroduced by the back door. On a 90pt band
one of them cut 95pt across a corner and straight through the window. Static
paths are now built from `(s, t)` waypoints by `ringPath()`, which routes
**every** segment through the ring. If you add another ornament, use it.

The lesson generalises: *`ringRun` is not a property of a line, it is a
property of every segment of every path.*

**Two smaller ones.** The static ornament was reserving no room for its own
stroke: `ringPt()` was called with a margin of zero and the polyline then
stroked, so the ink of each hairline crossed the margin and the clearance fell
from 1.00pt to **0.61pt**. Still contained, but eating two fifths of the
safety margin for no reason. Every static vertex now reserves half its stroke
width, exactly as the rules always did.

Earlier still, a run reported up to **6.25pt of
intrusion, in physics mode only** — the one mode that has contact rings. The
ring element's stroke sat *outside* its nominal radius, so the drawn extent
was 5% larger than what `place()` had cleared, which on a 90pt band is 5.6pt
of window. The element's local radius is now `unit - strokeWidth/2` so its
outer extent is exactly `unit` and the scale needs no correction term. Drift
mode was clean throughout, which is what pointed at the rings.

Those two are the same bug in different clothes: **a stroke is drawn centred
on its path, so half of it lives outside whatever you thought the shape was.**

### The corner cusp, and why `square` and `rounded` differ

Both measures now report the full 1.0pt margin, but they did not always, and
the reason is worth knowing before anyone changes the sampling step.

The window is measured as a square rect, whose distance function has a corner
*point*. Where a rule runs round a corner, consecutive sampled vertices all
sit at the limit — effectively on a small circle around that corner point —
and the straight chord between two of them passes nearer the point than either
endpoint does. The loss is about `limit · (1 − cos(step / 2·limit))`, so it
falls with the sampling step. At a 5pt step the sweep measured the clearance
dropping to **0.39pt** of the 1.0pt margin at a corner; at 3pt it disappears
into the noise and both measures report the full 1.0pt.

`ringRun` therefore samples at 3pt, not 5, and the cap is 400 vertices rather
than 200. That is a build-time cost on static geometry only — no moving form
uses `ringRun` — so it is free per frame and costs a little rasterisation.

Worth knowing if it ever reappears: it would not actually have mattered. The
region the cusp eats into is the wedge between the square rect and the
*rounded* window, and `screenframe` fills that wedge with ground
(`addNotches`) before the composition draws anything. The `rounded` column was
already at the full 1.0pt throughout. That is why the sweep reports both.

## Stopping cleanly

**This failed once in the field and the failure is the reason for the
regression test.** The animator survived a theme switch and went on driving a
deleted canvas at 39% of a core.

**Root cause.** `screenframe.lua` calls `M.rebuild()` at the *bottom of its own
file*, so the first build of the frame happens inside `require("screenframe")`
— before `init.lua` has run `screenframe = require(...)`. The global therefore
does not exist when `animate()` is called, `currentGen()` returned `nil`,
`R.gen` was set to `nil`, and the guard read
`if g ~= nil and R.gen ~= nil and g ~= R.gen` — which with `R.gen == nil` can
never fire again. It would have worked if the theme had been switched *to* at
runtime, and never works after a reload, which is exactly the observed
behaviour.

**Fix.** The generation is now **latched on the first tick that can see one**,
rather than captured once at `animate()` time. A second, independent stop was
added that does not depend on screenframe at all: `hs.canvas:delete()` closes
the window but leaves the Lua object usable, so writes to a deleted canvas
keep succeeding — and keep costing — which is why a `pcall` was not enough.
`isShowing()` is the reliable tell, and it reports hidden-vs-shown rather than
occluded, so a canvas behind windows or on another Space still reads true.

Four independent stops, in order of preference:

1. **`kandinskyMotionStop()`** — a global installed when animation starts, so
   `hs -c 'kandinskyMotionStop()'` freezes the frame with no rebuild and no
   file edit. The panic button; verified working in the field.
2. **Generation checking** against `screenframe.rebuildCount`, tested at the
   top of every tick *before any canvas is touched*. Covers frame off, theme
   switch, screen change, AeroSpace gap change and manual reload.
3. **A liveness check** on each canvas once a second, independent of
   screenframe entirely.
4. **A `pcall` per canvas update**, so an erroring canvas drops itself; when
   the world list empties the timer stops itself.

`mode = "off"` in `theme.lua` — **the shipping setting** — creates no timer at
all. `ctx.animate` is never even assigned, so the engine's
`pcall(cctx.animate, c)` finds nothing to call and the registry above is never
touched. Verified by construction (`if cfg.mode ~= "off" then ctx.animate =`),
and by building all twelve seeds offline and asserting `ctx.animate == nil`.
None of the four stops below can therefore fire, because there is nothing
running to stop. They matter again the moment the mode is changed back.

The timer lives on a namespaced global (`__kandinskyMotionRegistry`), not in a
file local — screenframe re-runs `loadfile()` on every `composition.lua` on
every rebuild *and on every menu refresh*, so file locals are wiped constantly
and could never be used to find a timer left over from a previous build. All
canvases of one build register into the same generation and share one timer.
A config reload tears down the whole Lua state, taking the timer and the
registry with it.

### The regression test

`teardown_test.lua` runs offline against fakes — a fake `hs.timer`, a fake
canvas that keeps accepting writes after `delete()` exactly as the real one
does — and covers all seven scenarios, including the reload case that broke:

    /tmp/luaenv/bin/python -c "import lupa; lupa.LuaRuntime().eval('loadfile')('teardown_test.lua')('composition.lua')"

    25 passed, 0 failed

It found two further bugs beyond the reported one: a fresh registry never
adopted the generation at all when the clock fallback happened to be within
one second of zero, and the liveness check needed to prove that writes *stop*
rather than merely that the timer stopped.

## Looking at it

`render.py` renders what `hs.canvas` would draw — ground strips, corner
notches, every element through its own matrix — and steps the real Lua update
loop between frames.

    render.py still out.png [seed]
    render.py sheet out.png [seed] [seconds-between-frames] [rows] [cols]
    render.py gif   out.gif [seed] [seconds-of-motion] [speedup]

`still` renders **whatever `theme.lua` says**, which is the whole point of it
now. `sheet` and `gif` exist only to watch motion and therefore force
`physics` on regardless of the theme.

**`render.py` loads `theme.lua` BEFORE `composition.lua`, and that ordering is
load-bearing.** It used to load it afterwards, only to get the ground colour.
Now that the composition reads `mode` to choose its budget, building first
meant `still` silently rendered the *animated* 18-element composition — the
first sign of which was `render.py still` reporting "18 elements" for a theme
that should carry 140.

There is a generic renderer in the scratchpad that **cannot draw this theme**:
it does not apply each element's own `transformation`, and every moving sign
here is a stamp built at the origin. Use this one.

`bench.m` / `bench_dump.py` measure rasterisation offline in CoreGraphics.
Keep them, but keep them in proportion: they measure the smaller half of the
cost, which is the lesson recorded above.

## The engine hook

**In place.** `buildFor` names its context table `cctx`, carries
`motion = spec.motion`, and after `c:show()`:

```lua
  if cctx and type(cctx.animate) == "function" then pcall(cctx.animate, c) end
```

Nothing else is required. Specifically not needed:

- an element offset — `animate` finds where the composition's elements start
  by scanning for an `id` stamped on the first one;
- a teardown callback — `animate` returns a stop function if `buildFor` ever
  wants it, but the generation check and the liveness check make it optional;
- a per-frame update callback — the composition owns its own timer, which
  keeps the frame rate a property of the theme rather than of the engine.

`theme.lua` still publishes the motion table on a namespaced global as well,
because the offline tools (`sweep.py`, `render.py`, `probe.lua`) have no
engine to hand them `ctx.motion`. `composition.lua` prefers `ctx.motion`.
