# kandinsky — procedural (current)

One continuous Kandinsky composition running around the whole frame. Replaces
`../kandinsky-tiles/`, which could not flow across edges or animate.

## How it works

Everything is placed in **ring coordinates** `(s, t)`:

- `s` — distance along the band's centre line, wrapping at the perimeter
- `t` — position across the band, `-0.5` outer edge .. `+0.5` inner edge

The centre line is a *rounded* rectangle, so a long form bends around a corner
instead of breaking at it. A wave starting on the left edge finishes on the top
edge without knowing a corner happened. That is what makes the frame read as
one composition rather than four decorated strips.

Sizes are fractions of the local band thickness, so the whole composition
rescales when the AeroSpace gap changes. Nothing is pre-rendered.

`seed` in `theme.lua` selects the composition; same seed, same frame, every
reload.

## The containment rule

**Every shape must stay within the band.** `hs.canvas` cannot clip to the
outside of a shape — both `reversePath` and even-odd composite paths were
measured clipping to the *interior* instead — so there is nothing to trim
overspill. Anything crossing `t = 0.5` lands on top of a window.

Two mechanisms enforce it:

- `fitFrac()` caps a shape's **size** to what fits at that point
- `safeT()` then picks a **position** that leaves room for that size

Both consult `ring.limitAt(s)`, which is tighter on corners (`ARC_LIMIT` 0.34)
than on straight runs (`STRAIGHT_LIMIT` 0.46), tapering between. Corners need
less because the band bends: a point pushed inward along an arc normal closes
on the window's rounded corner faster than a flat offset suggests. Measured
overshoot at `t = 0.46` on a corner was ~4.7pt.

Sizing alone is not enough and positioning alone is not enough — a shape too
big for a corner overshoots even when perfectly centred.

### Verifying

Any change to a motif's size or position must be re-checked. The sweep renders
60 seeds and reports the deepest intrusion into the rounded window rect:

    hs -c "return dofile('/path/to/sweep.lua')"

Current worst case: **1.25pt** (seed 4), on a corner arc. That is roughly one
point of a thin stroke clipping a window corner, and sits within the error of
the assumed 10pt window corner radius. Anything materially above this means a
motif has escaped its bounds — find it before shipping.

## Animation

`composition.lua` already receives `ctx.time` and ignores it. An animated
variant drives that value from an `hs.timer` and re-runs the composition, or
better, keeps a shape list and advances `s`/`t` per frame:

- **drift + bounce** — each shape gets a velocity in `(s, t)`; `s` wraps freely
  around the perimeter, `t` reflects at `±ring.limitAt(s)`
- **physics** — same, plus collisions between shapes

`s` wrapping is what makes this pleasant: a shape drifting along `s` travels
around the entire frame and returns, with corners handled for free.

Whatever the motion, the containment rule still applies — clamp `t` against
`ring.limitAt(s)` **every frame**, not just at spawn, since the limit changes
as a shape moves onto a corner.
