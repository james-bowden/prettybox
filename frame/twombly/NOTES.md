# twombly — notes

After Cy Twombly's **blackboard paintings, 1966–1971**. Grey house-paint
ground, cursive wax-crayon loops written in registers, rubbed back with a rag
and written over again.

Everything below is either a decision that is not obvious from the code, or a
thing that was measured and came out differently from the guess. The code
carries the rest.

---

## Why the blackboards, and not the Twombly everyone pictures

Three bodies of work were considered and only one of them is a frame.

**The scratched paintings on off-white house paint** (*Olympia*, *Leda and the
Swan*, the 1950s–60s graffiti pictures) are the signature Twombly, and they are
the wrong shape. Their subject is a large pale field with incident scattered
thinly across it — the emptiness is doing the work. Take the field away and
there is no picture left, only the incident, which in a 60pt strip reads as a
border of doodles. This is the same failure `kandinsky-minimal` records for its
own predecessor: a motif whose subject is *space* cannot be put in a margin.

**The late red loops** (*Bacchus*, 2005) are single gestures three metres
across. One does not fit in the band even once, and scaling one down to fit
converts a full-arm sweep into a squiggle — the size relative to the body is
the content.

**The blackboards** are built out of long thin horizontal registers of repeated
cursive loops, drawn left to right, stacked in rows, running off both edges of
the canvas. A window frame is four long thin strips; this is a painting made of
long thin strips. It is the rare case where the constraint and the source
agree.

And the frame gives the source something a stretcher cannot: the register is a
*closed loop*. The writing leaves the top edge, turns the corner, comes back
along the bottom, and rejoins itself. The hand never lifts. That is only
possible because the engine parameterises the band as a ring — and it is also
what makes containment hard here, see below.

## The ground is slate, not black

Twombly's "blackboards" are neither black nor boards. They are oil-based house
paint — a cool grey, rolled and brushed unevenly — with wax crayon on top. The
fill is taken off *Untitled (New York City)*, 1968.

Dark enough that a cream crayon line carries; light enough to read as a painted
surface rather than a hole cut in the desktop. `defaultFill` in the engine is
0.06 — that is a void, and a frame of it would make the band look like absence
rather than material.

`GROUND` in `composition.lua` **must** match `fill` in `theme.lua`. Erasure
works by painting the ground colour back over the writing; if the two drift
apart every wipe turns into a visible grey patch floating on the slate.

## The loop is a trochoid, and `over` is the whole motif

    s(A) = advance(A) - R*sin(A)      forward travel, minus the backstroke
    t(A) = centre(A)  + amp*cos(A)    rise and fall across the band

The curve crosses itself when the backstroke beats the advance, `2πR > P`. The
crossing *is* the loop. `over = 2πR/P` controls how fat it is, and the width of
one loop measured between its crossings is

    2R * (sin(Ac) − Ac/over),   Ac = acos(1/over),  R = P·over/2π

| `over` | loop width | reads as |
|---|---|---|
| 2.5 | 0.36 P | beads threaded on a wire |
| 4.0 | 0.85 P | just touching |
| 6.0 | 1.44 P | overlapping — the paintings |

**The first version used 1.7–3.4 and looked like chalkboard clip art.** The
loops were a third the width of the gaps between them and the row read as a
decorative border, not as writing. It is now 3.8–9.0. Below about 3.5 this is
not the motif.

Two other things separate it from a squiggle:

- It is **not a sine wave**. A sine has no crossing, so it reads as a wave
  border — the other failure mode of a line in a band, and the one
  `kandinsky-minimal` records under `makeLine`.
- **Irregularity has to be at loop frequency.** Amplitude and pitch noise
  originally had 3–6 control points across a run of twenty loops, which makes
  the row swell and shrink smoothly — a spring seen side-on. The noise now has
  roughly one control point per loop. The slow drift is the *sag of the
  register*, which is a different thing and still slow.

## Erasure: a wipe of pure ground colour is invisible

This took three attempts and is the single most important finding here.

Rubbing chalk out does not remove it, it **spreads** it. What is left is
*lighter* than the bare ground — a milky bloom with the ghost of the writing
still in it.

A wipe made only of ground colour **subtracts**: it takes the crayon off and
leaves the slate that was under it, so a wiped passage ends up looking exactly
like a passage that was never written on. Erasure was technically present and
visually absent for several iterations. `wipe()` is now two smears: ground at
strength to knock the writing back, then a thin veil of chalk over the same
stretch to put the residue back.

**Order is the other half of it.** Erasing only the *underwriting* buys depth
behind the picture, which can read as nothing more than a faint first draft.
What these paintings do is erase the thing you are looking at — a passage of
finished writing is rubbed back mid-word and new writing goes over the haze, so
the same register is simultaneously in front of and behind itself. The layers
at the bottom of `composition.lua` are numbered and the numbering is the
mechanism:

    3 underwriting  →  4 wipe-back  →  5 writing  →  6 wipe AND REWRITE  →  7 haze

Put every erasure in one layer underneath everything and you get clean chalk on
a slightly dirty board.

## What the sweep caught

`sweep.py` found a **21.8pt intrusion on a 90pt band**, and it scaled with band
thickness — the signature of a `t` fraction that was never really bounded.

It was `soft()`, the gradient blot. It clamped `t` inward against the limit and
*then* clamped it outward against a floor, in that order, so the second clamp
silently undid the first and pushed an oversized blot back over the window.

This is exactly consequence 1 of THE CONTAINMENT RULE in `CLAUDE.md` — *size
first, then position* — and the lesson is narrower and more useful than the
rule as stated: **two clamps in the wrong order is all it takes**, and the
second one does not look like a clamp on size at all.

Worth noting what did *not* leak. Every polyline in this file is built by one
function, `stPoly`, which subdivides and clamps; none of them had a problem at
any geometry. `soft()` was the one motif that did not go through the
chokepoint. That is a decent argument for the chokepoint.

The current figure is **0.000pt exact** across 6 geometries × 90 seeds
(540 compositions, ~311,000 measured points each), with the numpy cross-check
agreeing on every sampled composition.

## Two bugs that looked like the composition and were not

**The frame came out half blank, and the element count said it was fine.**
Runs were being placed using `OUT_CLAMP` — the safety stop, most of a band
outside the panel — as their outward *placement* bound. A whole register could
be positioned past the panel edge; on the bottom band that is below the screen.
The run was generated, contained, measured and counted, and could not be seen.
The bound is now written in the form `outer + amp`, which says what it means:
the *outermost point of the loops*, not their centre, is what may hang over the
edge.

It also has to VARY. Held at one value it applies to all four sides at once,
and a frame whose writing is clipped by exactly the same amount the whole way
round does not read as registers running off the edge — it reads as a frame
that has been cropped. `run.outer` puts one run in four well over the edge and
keeps the rest inside the band.

**A dead strip of bare slate along the inside of every straight.** Runs were
sized to the tightest limit anywhere under them. A run long enough to be worth
drawing usually crosses a corner; the corner limit (`ARC_LIMIT` 0.34) is much
tighter than the straight one (0.46); so nearly every run was sized and shoved
outward to clear a corner it spends a tenth of its length in. `loopST` now fits
each *sample* to the room at its own `s`. Both bounds move smoothly with `s`,
so the row narrows without a kink — and it is better drawing besides: the
writing swells where the band is wide and pinches coming into a turn, which is
what a hand does when the space runs out.

## Drips obey gravity, which is not a ring direction

`ring.frame(s)` returns the local tangent and inward normal, so screen-down
`(0, 1)` can be decomposed into `(ds, dt)`. The results differ per edge and all
three are correct:

| edge | what a drip does |
|---|---|
| top | runs straight **inward** and fetches up against the limit — a short run that stops |
| bottom | inward is upward, so it runs **outward**, off the screen |
| left / right | the tangent is vertical, so it runs **along** the band — and on the left edge `s` *decreases*, because the ring goes up there |

Faking this with a fixed direction gets three of the four edges wrong.

## Element budget

`hs.canvas` redraws the whole canvas on any change, at ~`2.05 + 0.652 × n` ms
(CLAUDE.md). Nothing here animates, so it is paid once per rebuild — but a
rebuild happens on every theme switch, screen change and gap change.

Two things were measured and fixed:

- **Blots were half the frame.** Circle elements ran to 168 of 332. `smear`
  caps its blot count and the wipe residue uses fewer, larger ones.
- **Thin bands cost three times as much for the same picture.** Run lengths and
  gaps were measured in band thicknesses, so a 24pt gap around a 1920pt screen
  wanted ~27 runs where a 60pt gap wanted 11 — 737 elements against 226. They
  are now measured in `unit = max(TH, L/95)`, which holds the run *count*
  roughly constant. That is also the truer answer: a narrow register does not
  get chopped into more paragraphs, it gets more words to the line. The loop
  *pitch* stays tied to `TH`, because how big the writing is depends on how
  much band there is to write in.

Now 178–462 elements (mean ~328) over 540 compositions, and flat across
geometries — the six geometries' maxima now sit within 5% of each other, where
before they spanned 226 to 737. `BUDGET` guards
only the optional layers — second registers, wipe-and-rewrite, haze — so
running into it costs richness in the overwriting and never the picture.

Point count is free: `hs.canvas` charges per element, not per vertex. Paths
here are sampled at ~3pt, which is what makes containment cheap.

## The notation is asemic on purpose

Twombly does write legible numerals in some of these paintings. It was tried
and reverted: real digits in a window frame stop being a painting and start
being a status readout — the eye goes straight to them and tries to *read* them
instead of looking at the frame. The glyphs are near-letters: they keep the
gesture and drop the reading.

## Tools in this folder

    render.py   render to PNG, no Hammerspoon.  render.py out.png [seed] [geometry]
    sweep.py    containment sweep. Must report 0.000pt.  sweep.py [--seeds N] [--verify]

`tools/render_comp.py` in the repo root exists and is not sufficient for this
theme. It draws each element with a plain PIL call, and three things this
composition depends on are invisible to it: radial gradients (every blot — so
erasure comes out as a row of hard grey discs), dash patterns (the dry skipping
crayon pass), and per-element alpha compositing. That last one matters most:
PIL's `line()` draws each segment separately, so a semi-transparent polyline
double-darkens itself at *every vertex*, and with paths several hundred points
long a 40% line renders as a solid one. The local `render.py` composites each
element once, as CoreGraphics does.

`sweep.py` does its traversal in Lua. The Kandinsky sweeps pull every element
across the lupa boundary and measure in Python, which is fine for a hundred
elements of a few points each; this composition runs to ~300,000 measured
points and that approach put a full sweep into the tens of minutes — which in
practice means the sweep does not get run. The measuring code still knows
nothing about the composition: it reads the finished element table exactly as
`hs.canvas` would, and it must never call `ring.limitAt` or anything else the
composition uses to contain itself. Checking containment with the containment
code would prove nothing. `--verify` re-measures a sample in Python with numpy
and fails on disagreement.
