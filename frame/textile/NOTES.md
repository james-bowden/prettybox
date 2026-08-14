# textile

A **library of cloths** for `screenframe.lua`: 29 theme folders, all generated
by the one `generate.py` in this folder. They are meant to differ in **density
and rhythm**, not just in motif — dense and banded, sparse and scattered, soft
and blurry, strictly ruled, nearly plain — so switching theme actually changes
the character of the frame rather than its colour.

Every folder is a normal image theme: 12 variants per edge (top/bottom
480x240, left/right 240x480) plus 4 corners at 240x240, 52 PNGs, plus a
`theme.lua`. They all set `secondary = true`, which drops the whole family
into the menu's second tier — below the main themes, above the retired ones —
where they sort together under the shared `textile` prefix.

## The folders

Knitted and woven, drawn on the 16-cell stitch grid:

| folder | what it is |
|---|---|
| `textile` | Fair Isle peerie band — dense, banded, the original |
| `textile-nordic-star` | eight-point star yoke |
| `textile-kilim` | flatweave: chevron guards, stepped diamond |
| `textile-argyle` | sparse diamond net, allover |
| `textile-houndstooth` | dogtooth check, dense and diagonal |
| `textile-herringbone` | fine broken twill, reversing every four stitches |
| `textile-birdseye` | dobby pinhead spot — no bands, no direction |
| `textile-chevron` | bold flatweave zigzag |
| `textile-cross-stitch` | sampler: X motifs between dashed rules |

Printed, dyed, stitched and scattered, drawn as continuous fields:

| folder | what it is |
|---|---|
| `textile-nightsky` | dark sky, scattered stars, constellations, a faint milky lane |
| `textile-green-squares` | pale ground, tight clusters of small green/yellow squares |
| `textile-sashiko` | indigo cotton, white running-stitch diamond net |
| `textile-mudcloth` | bogolanfini: rows of bold irregular hand marks |
| `textile-ikat` | feathered resist-dye bars, no hard edges anywhere |
| `textile-gingham` | plain-weave check, three tones |
| `textile-tartan` | woven sett in warp and weft, 2/2 twill grain |
| `textile-ticking` | lengthwise bed-ticking stripes on slubby linen |
| `textile-polka-dot` | half-drop grid of big plain spots |
| `textile-terrazzo` | scattered stone chips and grit on pale cement |
| `textile-shibori` | itajime clamp resist: soft blooms, arashi wrinkle |
| `textile-batik-crackle` | wax crackle: a fine vein net over dyed blocks |
| `textile-seigaiha-waves` | blue-sea-wave scallops in fish-scale rows |
| `textile-block-print` | ajrakh rosettes with hand-block misregistration |
| `textile-tweed` | donegal twill, near-solid, peppered with coloured neps |
| `textile-windowpane` | one navy hairline every eight cells — the sparsest check |
| `textile-leopard` | broken rosettes on sun-bleached tan |
| `textile-paisley` | bandana boteh droplets and filler florets |
| `textile-eyelet-whitework` | broderie anglaise: punched holes, scalloped selvedge |
| `textile-kantha` | rippling rows of running stitch in mismatched threads |

Density runs from `textile-eyelet-whitework` and `textile-ticking` (almost
nothing happening) through `textile-green-squares` and `textile-nightsky`
(sparse, scattered) to `textile-houndstooth` and `textile` (wall-to-wall).

## Why any tile can follow any other

`screenframe.lua` deals tiles from reshuffled decks (`tileSequence`), so every
run of 12 tiles uses all 12 variants once, in an order that changes per edge,
and **any** ordered pair can end up adjacent. Two rules make that read as one
bolt of cloth:

1. **Geometry is shared and exactly periodic.** Every variant draws the same
   pattern in the same phase, periodic over `REPEAT` cells along the band. An
   edge tile is a whole number of repeats, so the rhythm continues through
   every joint. Grid families snap to the stitch grid with `REPEAT = 16`;
   painted families place motifs at arbitrary sub-cell positions from a point
   set defined once over `[0, REPEAT)` with `REPEAT = 32` (a whole tile), and
   stamp it at `u + k*REPEAT` — *including* the copies that hang off each end,
   so a motif straddling a seam is drawn from identical numbers by both tiles.
2. **Colour is anchored at the seams.** Everything variant-specific is faded
   in by `bloom(u / 32)`, a raised cosine with one full wave per tile. It is
   zero at both tile edges, and because its period (one tile) is a multiple of
   the geometry period, a motif drawn at `u` by one tile and at `u + 32` by
   its neighbour gets **the same** colour. Variant-independent base colours
   therefore always meet variant-independent base colours.

Scattered families keep their identity through the drift because each motif
carries a **variant-independent base colour** from the colourway's `motifs`
list and only leans a fraction of the way toward the variant's accent
mid-tile. The green/yellow squares stay green and yellow everywhere; the tile
just changes dye lot along the band.

### Corners

A corner is the band reflected about its 45 degree diagonal —
`field(depth = min(x,y), along = max(x,y))`. For grid families that is
`chart[min][max]`; for painted families it is the square one-repeat band
pasted over its own transpose through a triangular mask, which is the same
operation at pixel resolution.

A corner is 16 cells long but the painted repeat is 32, so painted corners
render the **second half** of the repeat (`u0 = 16`). Their outgoing end is
then at `u = 32 ≡ 0`, exactly where the adjoining edge tile starts — and,
because `bloom` has the same period, both land on the anchor colour too. Get
this wrong and every corner shows a phase jump.

### Measured

`seamcheck.py` (shipped in this folder) compares, for all 12x11 ordered pairs
per edge, the step across the joint against the step that tile makes against
*itself* — the only thing that can break a seam is the two tiles carrying
different colour, and butting a tile against a copy of itself is continuous by
construction. Worst mean-colour excess across the whole library is
**3.4/255**, on the original Fair Isle; most painted families are under
**1/255**. Corner-to-edge joints were checked by eye on every family.

## Traps, all of which were hit at least once

- **`ImageDraw` silently ignores alpha on an RGBA image.** `ImageDraw.Draw(im,
  "RGBA")` only *blends* when `im` is RGB; when `im` is already RGBA the fill
  **replaces** the pixel, alpha and all, and `convert("RGB")` then keeps the
  full-strength colour. Every alpha in the painters was a no-op until the
  painted renderer was switched to an RGB base — soft star halos were coming
  out as hard-edged buttons. The chart renderer still draws on RGBA and is
  left alone: its marl and weave grain are tuned to that behaviour.
- **Sub-pixel stroke widths vanish.** `stroke` rounds to whole supersampled
  pixels and the tile is downscaled 4x, so anything under about 0.07 cells is
  less than a final pixel. The batik crackle was first drawn a quarter of a
  pixel wide and was simply not there.
- **`c` (the heart colour) must never touch a tile edge.** Its anchor changes
  with the variant. The chevron chart ran `c` right through the edge and cost
  12/255 of mean-colour step per seam — four times the Fair Isle.
- **A shuffle can come out monotonic.** The scattered squares picked cluster
  depths with `rng.shuffle`, drew a near-ascending order, and fifteen tiles in
  a row turned into a visible sawtooth. Walking the ladder with a stride
  coprime to its length is reliable.
- **Uniform random placement clumps and leaves bands bare.** Both scattered
  families use a jittered grid instead; the night sky's few bright stars were
  otherwise all landing in the same row.
- **A single translucent disc is not a glow.** It has a hard edge and reads as
  a ring. `glow()` stacks discs of shrinking radius at low alpha instead.
- **A cardioid is not a paisley.** Its point is a cusp *at the origin*, so it
  renders as a circle with a dimple bitten out. And offsetting a spiral spine
  along the tangential direction rather than perpendicular to the spine's own
  tangent makes the outline self-intersect: the fill comes out as a crescent
  with a loose leaf inside it.
- **Bicubic upscaling clamps at the image edge.** `soft_field` evaluates one
  cell of padding on every side and crops back, or the resampler puts a faint
  mismatched sliver at every seam.

## Geometry

| | cells | px |
|---|---|---|
| stitch cell | — | 15 |
| band depth | 16 | 240 |
| grid-family repeat | 16 | 240 |
| painted-family repeat | 32 | 480 |
| edge tile | 32 x 16 | 480 x 240 |
| corner | 16 x 16 | 240 x 240 |

At a 60pt frame band a stitch is 3.75pt, so a painted repeat is 120pt and a
tile on screen is about 120x60pt. Anything meant to be *seen* wants to be at
least 0.25 cells across.

Tiles are saved as 256-colour PNGs with Floyd–Steinberg dithering. The
gaussian tooth these carry is close to incompressible, and quantising is
visually identical at this size — checked side by side on the night sky, the
worst case for banding — at about 40% of the bytes. The whole library is
~140 MB rather than ~250 MB.

## Regenerating

```sh
python3 generate.py --list                 # families, colourways, folders
python3 generate.py --all                  # rebuild all 29 folders
python3 generate.py --all --only nightsky  # rebuild one, in place
python3 generate.py --chart sashiko --colourway indigo --seed 4 \
        --out /tmp/try --no-theme          # audition a combination elsewhere
```

`--all` writes into sibling folders of this one (`--root` defaults to
`frame/`). Any family can be built in any colourway, so the 29 shipped folders
are one pick from 29 x 17 combinations; `--list` prints both lists. Needs
Pillow (developed against 12.3).

`preview.py <folder>` writes a contact sheet, a stitched strip in the engine's
real tile order, the same strip at on-screen scale, and a corner-to-edge
join, into `./out`. `seamcheck.py <parent-folder>` measures every folder
under it.

Auditioning a change: build the family, then stitch 8+ tiles in the order the
engine would actually deal them (`tileSequence(count, seed, n)`, edge seeds
top=1, bottom=2, left=3, right=4) and look at the joints — a tile can look
fine alone and still break the repeat. Look at it at *screen* scale too: at
120x60pt per tile, a lot of careful detail turns into noise and a lot of
subtle detail disappears entirely.
