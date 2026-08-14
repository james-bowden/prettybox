# kandinsky-minimal — procedural

A second reading of the same source material as `../kandinsky/`. That theme
inventories his vocabulary; this one tries to compose the way he composed.

Same machinery underneath — one continuous composition in ring coordinates
`(s, t)`, `s` running along the band and wrapping at the perimeter, `t` across
it from `-0.5` outer to `+0.5` inner, the centre line a rounded rectangle so
long forms bend around corners instead of breaking at them. Sizes are
fractions of the local band thickness, so everything rescales with the
AeroSpace gap. `seed` in `theme.lua` selects the composition.

**The anchor painting is now Gentle Accent (*Accent gracieux*, 1934)**, and the
ground is paper. It used to be Several Circles (1926) on slate blue-black. The
history of that change, and why almost nothing survived it, is the first
section below.

---

## The white ground, and everything it broke

The dark ground was replaced with a white one, with the palette drawn from
colours Kandinsky actually uses.

The ground colour is a **shared constant, not a derivation**. `../kandinsky/`,
`../kandinsky-gentle-accent/` and this theme all use one exact value — see any
of their `theme.lua`. Do not
re-derive it, tune it, or round it — the point is that the three Kandinsky
themes sit on ONE ground rather than three slightly different whites. It is
warm rather than screen white, which is what the sheets of the works on paper
and the lightest passages of Gentle Accent actually are.

That is one line in `theme.lua`. The rest was not a fill swap. Four devices
invert, and each one had to be replaced rather than transplanted:

**Glow stops working.** A halo is *light leaking into dark*: it needs somewhere
darker than itself to leak into. Every group used to sit in a soft radial wash,
and broad washes drifted along the field. Put the same gradient on paper and
the only thing it can do is grey the sheet down — every form comes out
thumbprinted and the frame looks foxed. See "What replaced the glow" below.

**Pale colours disappear.** Ivory, cream, light grey and pale yellow were the
entire luminous end of the old palette, chosen precisely because they glowed
out of the black. On paper they are invisible. They are gone. `PAPER` survives
in exactly one role: as the *core* of a concentric form, where it is ringed by
saturated colour on every side and reads as a hole punched through the form
rather than as a pale disc.

**Transparency stops mixing and starts bleaching.** Discs at alpha 0.6 on slate
deepened where they overlapped. On paper the same alpha turns every disc into a
pastel of itself and the cluster goes chalky in the bad sense. Kandinsky's
overlaps on a pale ground are not tints — where two shapes cross he paints a
third, definite colour. Fills here are now near-opaque.

**The line changes sides.** Marks were ivory because black sank into the
ground. Now the drawn line is dark, and it is the drawing.

### Why the anchor changed, and why not On White II

The obvious white-ground move is **On White II (1923)**, and it was researched
first: opaque plates of colour on bare paper, heavy black contour and black
bars doing the structural work, the black line load-bearing. That reading was
built and rendered, and it is *correct about Kandinsky* and *wrong for a window
frame* — a band of black-keylined plates round a screen is heavy, and it is a
long way from what the user actually likes.

The user then supplied **Gentle Accent (1934)** as the reference. It solves the
problem far better, for one structural reason:

> **A frame band is a register, and Gentle Accent is built out of registers.**

The painting is a warm cream field, most of it bare, with small chalky signs
written along long thin ruled lines — standing on them, straddling them,
hanging from them, like marks on staves. A window frame *is* a long thin strip.
Nothing else tried here maps onto the shape of the problem so directly.

Two other things it settles:

- **Colour is chalky, never punchy.** Dusty pink, peach, coral, salmon,
  turquoise, teal, mint, lilac, muted brick, olive, ochre. Even the hottest
  note in the picture — the orange-red rectangle — is well short of vermilion.
  There is no cadmium/cobalt fanfare anywhere in it.
- **Black appears only as HAIRLINE.** The rules, the ticks, the stems. There is
  no black *mass* in the picture at all. The On White II reading had reached
  for black discs, black checker cells and black keylines everywhere; on this
  ground each one is a hole punched in the paper. `INK` is a warm charcoal
  (`#362F2D`), never pure black, and never a fill of any size.

The findings from the On White II research were not wasted — the warm
near-black rather than `#000`, the discipline of leaving most of the ground
untouched, and the fact that white is a positive quantity ("a silence which is
not dead… pregnant with possibilities") all come from it and all still hold.

### The palette is measured, not remembered

Every value in `C` was sampled from a photograph of Gentle Accent: k-means over
the non-ground pixels, then a **partial (55%) von Kries adaptation** to carry
the colours from the canvas's warm cream field onto our near-white one.

A *full* adaptation was tried first and is wrong. It drives the teals to
electric cyan, because it removes the reproduction's yellowing from the
*pigment* as well as from the *ground*. At 55% the relationships hold.

Seven schemes, five or six pigments each. Each is a *neighbourhood* of the
painting rather than a spread across it — the picture is large and its
registers are locally quite restrained, so its own neighbourhoods make better
schemes than an even selection would.

### What replaced the glow

Two things, and neither is a halo.

**Flat colour with a hard edge.** Every fill is opaque or nearly so, and it is
the boundary, not a gradient, that holds a form off the ground. That is how
Gentle Accent is painted: thin, matte, definite.

**`bloom`, which is ground mottling and not a halo.** Note carefully what it is
not: it is not attached to a form, does not sit under one, and is not there to
make anything glow. The canvas of Gentle Accent is not a flat cream but a
breathing one, with faint clouds of pink, peach and blue-grey diffused into it
quite independently of where the signs are. Two or three per composition, alpha
about 0.10, placed out in the empty runs. **Always tinted, never grey** — at a
tenth strength a warm tint reads as a change of light on the paper, and only a
neutral grey reads as dirt. The distinction matters, because a halo round a
form and a bloom on bare ground are the same gradient and read as opposites.

A third device, **gradation that darkens outward**, survives inside the
concentric forms: `ringColours` now puts the deeper anchor at the RIM. On slate
the bands lightened outward so a target dissolved into its halo; on paper that
is backwards, because the light end has nowhere to go and the form loses its
edge exactly where it needs one.

---

## Composition: registers

This is the largest structural change, and it fixed the complaint that killed
the previous version.

The old scheme placed three to six **groups** of two to four touching discs.
The band is 95–105 band thicknesses round and a group of touching discs is
about three thicknesses wide, so four fifths of the perimeter was bare and the
few events landed on one or two edges. Rendered, the frame read as *a handful
of cropped blobs with two sides doing nothing*.

Now each event is a **register**: a straight hairline rule three to six band
thicknesses long, carrying four or five small signs. Same element cost, three
times the coverage, and something on every edge.

Three findings, all of which cost a rendering to discover:

**Registers are allotted PER EDGE, not by walking round the perimeter.**
Walking round with lopsided gaps — the obvious way, and the way the old groups
worked — has no idea where the corners are. A single wide gap landing on one of
the two *short* edges empties that edge completely, because a short edge is
only about seventeen band thicknesses and a wide gap is fifteen. The result was
one edge crowded and the one opposite it bare, which reads as an accident
rather than as a decision. **Silence has to be chosen, not fallen into.** So
the four straight runs are enumerated from `ring.pieces`, registers are
allotted in proportion to length with a floor of two each, and the lopsided
gaps are distributed *within* each edge.

This also means a register is built on a straight to begin with and **never
turns a corner**. A rule that follows the frame round a corner is the one thing
this theme has already been told off for. `trimStraight` survives as a safety
net rather than as the mechanism, and the corners become the silences.

**Sign pitch is derived, not accumulated.** Stepping `x` forward by the width
of each sign as it is drawn front-loads every register: the run stops when the
sign count runs out, wherever along the rule that happens to be, and each rule
ends in a bare tail that reads as an unfinished line. Fixing the pitch to
`(0.96 - x0) / nmax` and jittering it hard (0.55–1.45×) keeps the clustering —
two or three signs almost touching, then a space — while guaranteeing the last
sign lands near the end of the rule.

**The element allowance must be a RUNNING one.** Registers are drawn in order
of `s`. With a single global cap for the register phase, the last registers
always came up empty — measured on seed 23, where two registers (a whole edge
and a half) got a rule and nothing else, purely because the allowance had run
out before the loop reached them. Spending no more than `gi/ng` of `RBUDGET` by
the time register `gi` is finished spreads it evenly.

### The signs

`S.*` in `composition.lua`. Sixteen of them, taken straight off the painting:
`ticks`, `fringe`, `bowl`, `dome`, `scallop` (the kidney/bean), `arch` (the
horseshoe with a pale core), `cone`, `lens`, `dots`, `diamond`, `rect`,
`stave`, `crenel`, `grid`, `stemdisc`, `rings`.

Most cost one canvas element; none costs more than about five. `dots` is the
only expensive one (an element per dot) and is limited to once per composition.

All of them live in a local frame whose x runs **along** the band and whose y
runs **across** it, `y = 0` on the rule, negative outward, positive inward, and
**with no rotation**. The alignment is the point: it is what makes a run of them
read as writing rather than as scatter, and it is the most distinctive thing
about the painting.

Containment comes free — every point goes through `markPath` (which subdivides,
so no local straight edge can cut a chord across a corner) or through
`addDisc`. No sign needs containment arithmetic of its own.

**`roomOut` is not optional.** Signs need capping against the *outer* edge as
well as the inner one. Untamed, a cone is 1.7 band thicknesses tall against
about 0.6 of room, and the first rendering of these registers came out as a row
of stumps sawn off along the panel edge. A *little* overhang is wanted; a lot is
a mistake.

### What was removed

`N.fan`, `N.triad` and `N.checker`. Their jobs — nested arcs, an
interpenetrating triangle, a small grid — are done better and far more cheaply
by `S.arch`, `S.cone`/`S.diamond` and `S.grid`, which are the same ideas as
this painting actually draws them.

---

## Scale, and the end of cropping

Two numbers were wrong, and both were only visible in a rendering.

**Targets were enormous.** `N.target` ran to 0.92 of a band thickness in
*radius* — nearly two thicknesses across — biased outboard, so the typical
target was a huge disc with a third of it sliced off by the panel edge.

A minority of deliberate crops was kept at first, on the argument that his
circles run off his canvases. Rendered against the new vocabulary that argument
collapses: **beside forty small signs written along rules, a cropped disc does
not read as a detail crop of something larger, it reads as leftover** — a
survival from the previous design that nobody removed. Gentle Accent settles it
anyway; its circles are small, whole, and take their turn among the other
signs, and not one of them touches an edge of the canvas.

So there is **no crop branch at all** now. `fitPlace(..., inside)` places a form
clear of *both* edges, `S.rings` is capped at 0.40 of a band thickness in radius
so a ring sign can never be wider than its band, and the outer edge is used only
for the modest overhang `roomOut` allows. The concentric circles are still the
dominant motif — they are the user's stated favourite, and they are in this
painting too — they are simply the right size for the company they keep.

**Marks were far too small to read.** The size floor was half a band thickness
— about 30pt on a 60pt band — and at that size a comb's teeth are two points
apart. The mark degenerated into a speck, which defeats the entire reason for
replacing the long lines. They now start near a whole band thickness and run to
1.7, and every stroke weight in `mark()` was raised by roughly 1.7×.

---

## The line work: from rails to marks

The drawn line was **removed** and replaced with short calligraphic marks, and
that change predates the white ground. The reasoning is worth keeping.

Originally each group carried a stroke cut through it, plus one free zigzag
over the top, all riding the ring and bending round corners. The user's verdict:

> having the really long lines that protrude along corners makes it feel more
> cluttered without adding much visual complexity / appeal. maybe you can have
> the lines be shorter with more complex shapes, more like kandinsky's
> squiggles and stuff

The bending-round-corners behaviour was built to *demonstrate* that the ring
parameterisation could flow across a corner. It optimised for continuity, which
is a property of the machinery, not a virtue of the picture. A long line dragged
around a corner reads as window furniture, because tracking the window's outline
is exactly what window furniture does.

**Three findings, in increasing order of generality.**

**A long line in a thin band is a border, not a line.** The governing number is
`pitch` — how far along the band a line travels between reversals. At a pitch of
five band thicknesses a line has a slope of about 1:5 and hugs the edge for
hundreds of points: the frame looks like UI chrome.

**Strict alternation at constant amplitude is a chevron.** Fixing the pitch
produces a decorative sawtooth instead. `makeLine` varies amplitude widely and
only reverses about four times in five.

**The offence is distance travelled, not slope.** Even at a good pitch and
amplitude, a stroke covering a large fraction of an edge still reads as chrome.
Complexity has to come from what happens *within* a mark. Every mark is well
under two band thicknesses end to end — shorter than a corner arc (`≈1.41 ×
TH`) — so the question of negotiating a corner does not arise.

**The register rule is the one exception, and it is a real one.** It is long,
and it is allowed to be, because it is *straight*, *hairline*, *never turns a
corner*, and *carries signs*. A ruled line with things written on it reads as a
stave. The zigzag that used to ride the band read as trim. The difference is
not length.

`makeLine` is now unused — the armature it provided has been superseded by the
register — but the pitch and amplitude findings above still govern any future
attempt to draw a travelling line here.

### The marks

Researched from the **works on paper**. The single most useful source was the
three "alphabet" pictures — **Thirty** (*Trente*, 1937, Centre Pompidou),
**Bagatelles douces** (1937) and **Fifteen** (1938) — grids of isolated signs,
one per cell. Pompidou's notice on *Trente* says Kandinsky "dresse le
répertoire" of his signs there. Also **Kleine Welten** (1922), **Delicate
Tension No. 85** (1923), **Free Curve to the Point** (1925), and the late Paris
gouaches.

Two findings cut against instinct:

- **The spiral is rare.** It is the mark everyone pictures and the one this file
  reached for first. Two plates of twelve in *Kleine Welten*, once clearly in
  *Thirty*. About one draw in fifty.
- **Half his short marks are built, not swept** — rakes, ladders, tallies,
  ticked bands, bead chains, hatch bundles. Combs and nested-arc whisks are the
  workhorses.

`KINDS` has since been **reweighted for Gentle Accent**, which is nearly all
built marks: comb ticks, ladders, tallies, crosshatch, dot chains. Its free
curves can be counted on one hand, so the swept half is now the minority, and
the tightest of them (volute, coil, lasso) are rarer still.

Free curves come from **integrating a curvature profile** rather than plotting a
formula, which maps Kandinsky's own taxonomy in *Point and Line to Plane* (1926)
— straight, angular, "geometric" curve (constant bend), "free" curve (varying
bend) — onto one parameter:

| profile `k(u)`        | mark                                        |
| --------------------- | ------------------------------------------- |
| constant              | arc — his "geometric" curve                 |
| `1/(1-0.88u)`         | `volute`, tightening inward                 |
| `u^2.4`               | `hook` — straight shoulder, curled terminus |
| `(1-u)^2.6`           | `whip` — tight curl flicking out to a tail  |
| `sin(2πu)`            | `ess` — one curvature reversal              |
| `sin(3πu)`            | `wave` — his "wave line", drawn short       |
| `cos(2πu)`            | `clef` — curls at both ends, opposite sense |
| `0`, then hard over   | `lasso` — stalk closing into a crossed loop |
| `0.62 + sin(2πmu)`    | `coil` — cursive loops joined by cusps      |

Specifying **total absolute turning in revolutions** (normalising by `Σ|shape|`
inside `integrate`) rather than an amplitude is what makes these controllable:
"1.1 turns" reliably closes a loop, an amplitude does not.

The built marks are drawn as **one retracing polyline** wherever possible (out
along a tooth, back to the spine, on to the next), so a seven-toothed comb costs
one canvas element rather than seven. Only `hatch` and `beads` genuinely need
several, and they are weighted down accordingly.

Everything with a straight part is drawn freehand — a few percent of wobble per
vertex, bundles fanned by a few degrees. Kandinsky ruled almost nothing;
Barnett, on the 1940 gouaches, has him drawing freehand and "using a compass
only for the circles". *Delicate Tension* (1923) is the exception that proves
it, drawn with ruler and compasses and noticeably the coldest of the group.

### Two mechanisms the marks need

**Varying stroke weight costs nothing if you fill instead of stroke.**
`hs.canvas` has one `strokeWidth` per element, so a stroked polyline cannot
taper. `ribbon()` offsets both sides of a centreline by a width profile and
emits one *filled* closed polygon — same element cost, but with pen pressure.
Keep the half-width under about 0.35 × the coil pitch or a volute fills in and
reads as a disc.

**A mark is not a disc, but placement assumes it is.** `fitPlace`/`clampT`
position a mark by treating it as a disc of radius `half`. A long thin mark
rotated the wrong way reaches further than that, and whatever pokes out gets
flattened against the inward limit by `ringPt` — a clipped comb reads as a row
of stubs. `fitLocal()` shrinks a mark's local path to its bounding **circle**
before mapping. Bounding the box is not enough.

Also worth knowing: the Lehmer PRNG's first output is `seed * 16807 / 2^31`,
which for the small seeds a `theme.lua` actually carries is very close to zero —
so seeds 3, 7 and 11 all chose palette 1 and started in the same place.
`newRng` discards twelve draws before returning.

---

## The containment rule

**No shape may cross `t = +0.5`.** `hs.canvas` cannot clip to the outside of a
shape — both `reversePath` and even-odd composite paths were measured clipping
to the *interior* instead — so there is nothing to trim overspill, and anything
crossing that line draws on top of a window.

The rule is **one-sided**. Overspill past `t = -0.5` is harmless: it falls off
the panel, or on the top edge lands in the menu bar strip, which the canvas sits
under and the ground already covers. This theme uses that deliberately
(`OUT_T`), though far more sparingly than it used to — see "the end of cropping"
above.

The mechanisms, all of which survive the rewrite untouched:

- `fitPlace()` caps a form's **size**, then picks a **position** that fits it.
  Its `inside` flag additionally clears the *outer* edge, so the whole form is
  visible; that is now the default for every round form.
- `addDisc()` re-applies that cap for every circle drawn, so a caller's
  arithmetic cannot push one into a window
- `ringPt()` clamps every polyline vertex as it is created
- `ringRun()` samples long runs so they **follow the ring** round a corner
- `markPath()` does the same for paths given in a mark's or a sign's local
  coordinates
- `fitLocal()` shrinks a mark to the bounding circle placement assumes

All consult `ring.limitAt(s)`, tighter on corners (`ARC_LIMIT` 0.34) than on
straight runs (`STRAIGHT_LIMIT` 0.46), tapering between. Corners need less
because the band bends: a point pushed inward along an arc normal closes on the
window's rounded corner faster than a flat offset suggests. Measured overshoot
at `t = 0.46` on a corner was ~4.7pt.

`limSpan()` is the other half of it. A motif occupies a *stretch* of `s`, so it
must respect the tightest limit anywhere under it — a disc sitting on the last
straight before a corner otherwise reaches into the window with its leading
edge.

### ringRun, and why two-point lines are dangerous

`ringRun()` is not tidiness. A two-point polyline whose ends straddle a corner
draws a straight **chord across that corner**, and the chord cuts diagonally
through the window even though both endpoints sit safely inside the band.
Measured at **34pt on a 60pt band** before this existed. Anything spanning more
than a few points of `s` — the register rules, bars, triangle edges — must go
through `ringRun()`.

The same rule applies **inside a mark or a sign**, and it is easy to miss there
because the coordinates look local. A straight segment in local space — a comb
tooth, a grid line, the top of a rectangle — becomes a straight chord on the
canvas. `markPath()` is the local-space `ringRun()`: it subdivides every segment
to about 0.07 band thicknesses (≈4pt, matching `ringRun`'s spacing) before
mapping.

### Verifying

`sweep.py` renders 120 seeds across five screen/gap geometries and reports the
deepest intrusion into the window rect.

It runs **offline**, in a standalone Lua interpreter, so it needs neither
Hammerspoon running nor `hs -c` (which times out on long computations).
`composition.lua` calls no `hs.*` API at load or call time, which is what makes
that possible — keep it that way.

    python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
    /tmp/luaenv/bin/python sweep.py

Current result, seeds 1–120 × 5 geometries, re-measured after the white-ground
rewrite:

    worst intrusion, exact rounded window : 0.000pt
    worst intrusion, square window        : 0.346pt
    elements per composition              : 89-104 (mean 99)

Two measures are reported. **exact** uses the signed distance to the real window
shape — a rounded rect with 10pt corners — and is the number that matters.
**square** is the older sweep's measure, which treats the window as a square
rect and so over-reports near corners by up to ~4.1pt; it is kept only for
comparison with the 1.25pt quoted for `../kandinsky/` (that theme measures
0.63pt square / 0.00pt exact under this harness).

Anything above zero on the exact measure means a motif has escaped. Find it
before shipping. `sweep.py` exits non-zero if it does.

### Looking at it

The sweep proves containment and says nothing about whether the thing looks any
good. **Every single time this theme has been materially wrong — the pitch
finding, the long lines, the cropped blobs, the front-loaded registers, the
starved edges — it was wrong in a way only visible in a rendered image.** Render
before believing anything.

The same trick as `sweep.py` renders one: drive `composition.lua` from Python
via `lupa` and draw the returned elements with Pillow. Four things worth
knowing:

- **Draw the window rect explicitly**, in a contrasting colour. Judging whether
  a form has crossed the inner edge by eye, without that line drawn, is
  unreliable.
- **Render the radial gradient, do not fall back to the flat fill.** `bloom`
  degrades to a flat tint at a third alpha when the gradient is unavailable, so
  a preview that ignores `fillGradient` shows flat discs where the real frame
  shows soft clouds — which is exactly the "dirty smudge" question this ground
  had to answer. Getting it wrong either way misleads.
- **The window stand-in matters.** A mid-grey block is a fair stand-in for a
  window against a near-white band, but check you are judging the band and not
  the contrast between band and stand-in.
- **A contact sheet of the vocabulary beats whole frames** for tuning shapes.
  Cut `composition.lua` at its final `return function(ctx)`, substitute a return
  of the internals, and call `mark()` or `S.*` directly on a synthetic thick
  band.
- **Pillow fills polygons even-odd; `hs.canvas` defaults to `nonZero`.** So a
  self-crossing ribbon — `coil`, `lasso`, a tight `ess` — shows a hole at its
  crossing in the preview and is solid in the real frame. Not a bug; do not
  "fix" it.

Element count matters too: the frame is rebuilt on every screen, gap and theme
change, and the older theme's ~420 elements are suspected in the CPU problem.
`MAX_SIGNS` and `RBUDGET` bound the work before it happens; `BUDGET` is the
backstop.

## Animation

`composition.lua` receives `ctx.time` and ignores it. Registers suit animation
better than the old groups did: a rule is a `(s, len, t)` triple and its signs
are offsets along it, so drifting a whole register along `s` — which wraps —
moves a coherent phrase rather than a scatter of forms. The containment rule
still applies every frame, not just at spawn: clamp against `ring.limitAt(s)` as
a form moves, since the limit changes under it. Registers must not be drifted
onto corners; see `trimStraight`.

---

# DEPRECATED 2026-08-13

Marked deprecated when the user rejected the dark version on sight. **The flag
is deliberately still set.** Whether to revive the theme is the user's call, not
an agent's — but the reasons for the rejection have since been addressed:

1. It optimised "minimal" hard and several seeds left very large empty
   stretches, with whole edges of the frame doing nothing. Registers, per-edge
   allocation and derived sign pitch fix this.
2. It leaned on long forms running along the band, which the user separately
   said "make it feel more cluttered without adding much visual complexity /
   appeal". Replaced by short marks, and then by signs on straight rules that
   never turn a corner.
3. Its ground was dark; this version is on paper. Rebuilt from
   Gentle Accent (1934), a reference the user supplied.
4. Its forms were large flat discs cropped against the panel edge. Cropping is
   gone entirely.

The engineering worth mining regardless of what happens to the theme:

- `sweep.py` — offline containment verifier driving real Lua via `lupa`, no
  Hammerspoon needed. Measures against the true rounded window shape and samples
  ALONG polyline edges, not just at vertices.
- `ringRun()` — fixes a genuine bug: a two-point polyline whose endpoints
  straddle a corner draws a straight CHORD ACROSS the corner, cutting through
  the window even though both endpoints sit safely inside the band. Size and
  position caps cannot see this; only edge-sampling finds it.
- The Lehmer PRNG's first output is near zero for the small seeds a theme.lua
  carries, so seeds 3, 7 and 11 all chose the same palette and starting
  position. Discard the first ~12 draws.
- The containment rule is ONE-SIDED: overspill past the outer edge is harmless
  (cropped by the canvas), only the inner edge can reach a window.
- The palette-sampling method: k-means over the non-ground pixels of a
  photograph, then a PARTIAL von Kries adaptation onto the target ground. A full
  adaptation over-corrects, because it strips the reproduction's yellowing out
  of the pigments as well as out of the ground.
