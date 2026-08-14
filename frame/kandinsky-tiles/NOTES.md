# kandinsky-tiles — DEPRECATED (2026-08-13)

First pass at the Kandinsky frame. Superseded by `../kandinsky/`, which draws
the same vocabulary procedurally instead of from pre-rendered PNGs.

Kept for reference: the palette and motif set in `generate.py` are the source
the procedural version was ported from, and the contact sheets it produces are
a fast way to audition motif ideas.

## Why we moved off it

1. **No flow.** Each edge is built by cycling ~12 discrete 2:1 tiles. Motifs
   are trapped inside tile boundaries, so the frame reads as a row of separate
   pictures rather than one composition running around the screen. Nothing can
   cross a tile seam or turn a corner.

2. **Can't animate.** Elements are baked into PNGs. Moving a circle means
   regenerating and reloading the image set, so the floating/physics ideas are
   off the table entirely.

3. **Resolution and gap coupling.** Tiles are fixed-aspect rasters. They
   survive gap changes only because `screenframe.lua` rescales by aspect
   ratio; a large gap increase eventually shows softness.

4. **Repetition.** Even with a deterministic scatter across 12 variants, a
   1800pt edge lays ~15 tiles, so motifs visibly recur. Repetition is inherent
   to tiling.

   NOTE: `generate.py` once suppressed concentric circles (weight 1.5 -> 0.7)
   on the theory that a row of bullseyes reads as repetition. That was wrong
   for this theme — the concentric circles and the colour treatment are the
   reason it is kept. Treat them as a wanted, characteristic element; if
   regenerating, put that weight up rather than down.

## What this version does better

Worth carrying forward into any successor:

- Soft translucent colour haloes washed into the ground, rather than a flat
  pale field
- Overlapping semi-transparent discs, so colours layer and mix
- More saturated fills overall; warmer and less austere than the procedural
  version's thin black line work
- Prominent concentric circles

## Regenerating

    python3 generate.py --seed 7

Needs Pillow. The venv used originally is disposable; any Python with Pillow
works.
