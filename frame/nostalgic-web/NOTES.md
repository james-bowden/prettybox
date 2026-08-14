# nostalgic-web

An image-tile frame theme for `screenframe.lua`: the personal homepage,
c. 1996. Black starfield wallpaper, ordered-dithered gradients, rainbow
`<hr>` rules, "under construction" hazard tape, Windows 95 chrome, hit
counters, 88x31 link buttons, spinning-globe / floppy / envelope pixel
icons, and a light CRT/VHS pass over everything.

## The look

Every tile sits on the same deep-space ground and carries **one** idea. The
frame renders as a ~60pt band, so anything with two competing subjects turns
to mush; the tiles that work are the ones with a single bold silhouette and
a lot of black around it.

The vocabulary, one recipe per tile:

| | |
|---|---|
| `starfield` | stars plus a joined constellation — the quiet tile |
| `rainbow_rule` | the animated rainbow horizontal rule |
| `marquee` | a scrolling word on a black bar, letters often rainbow |
| `construction` | yellow/black hazard tape with a cone or road drum |
| `win95_window` | beveled window, gradient title bar, content lines |
| `dialog` | message box with a warning triangle or red X, and an OK |
| `dither_panel` | a slab of 256-colour ramp with chevrons or shouted type |
| `globe` | the spinning-world GIF, with an orbit ring |
| `counter` | odometer hit counter in LCD green / amber / cyan |
| `badges` | 88x31 link buttons |
| `icons` | floppy, envelope, CD-ROM, arrow cursor |
| `grid_horizon` | perspective wireframe with a dithered sun |
| `flame` | layered flame with "HOT!" / "FIRE" |
| `wallpaper` | a swatch of tiled background plus gradient bullet spheres |
| `comet` | shooting stars with sparkle heads |
| `progress` | "LOADING" over a blocky Win95 progress bar |
| `chrome_strip` | a toolbar, or a scrollbar with its arrows and thumb |
| `bigglyph` | one huge pixel word — `@`, `WWW`, `56K`, `1996` |
| `smiley` | dithered yellow smiley |
| `glitch` | SMPTE colour bars chopped by tape dropout |
| `starburst` | the "NEW!" explosion badge |
| `link_chain` | `<` `HOME` `>` nav buttons |
| `email_shout` | envelope plus "E-MAIL ME" |

Vertical tiles are drawn natively rather than rotated, so type on the left
and right edges stacks one letter per line instead of lying on its side.

## Palette

Everything is drawn from the **216-colour web-safe cube** (channels are
multiples of `0x33`) plus pure black and white — the palette a 1996 page was
actually built against. Antialiasing from the Lanczos downscale is the only
place off-palette colours appear.

| | | |
|---|---|---|
| `#000033` | ground / `theme.lua` fill | deep space |
| `#000066` | | night |
| `#CCCCCC` `#999999` `#666666` `#333333` | Win95 face, greys | |
| `#000099` -> `#3399FF` | title-bar gradient | |
| `#FF0000` `#FF9900` `#FFCC00` `#FFFF00` | rainbow warm | |
| `#00FF00` `#009900` `#00FFFF` `#009999` | rainbow cool | |
| `#0000FF` `#9900FF` `#FF00FF` `#FF0099` | rainbow / neon | |

Gradients are **ordered-dithered** with an 8x8 Bayer matrix through 2-3
stops. That banding is the single most period-correct texture available and
it survives being shrunk far better than a smooth ramp does.

The CRT pass at the end: horizontal scanlines (period 6px, which divides both
240 and 480 exactly so the texture stays continuous where tiles butt), a
one-pixel red/blue chroma split on ~55% of tiles, and displaced tape-dropout
slices on ~30%. Offsets use `ImageChops.offset`, which wraps, so tile edges
stay filled and seams stay invisible. There is deliberately **no vignette** —
darkening tile edges would draw the tile grid.

## Tile counts

21 tiles for `top`/`bottom`, 11 for `left`/`right`, plus 4 corners = **68
PNGs**. The counts are not arbitrary. `screenframe.lua` scatters tiles with

    pick(i) = ((i*2654435761 + seed*40503) % 2^31-1) // 97 % n

which is an LCG stepping by a fixed amount mod `n`, so for some `n` the walk
has a short cycle. At `n = 13` a long edge lays only **six** distinct tiles
and visibly loops every four. Scoring `n` against the four edge seeds over
the tile counts a real screen lays:

| n | long edge (14 laid) | short edge (7 laid) |
|---|---|---|
| 13 | 6-7 distinct, repeats every 4 | 5 distinct |
| 16 | 10 distinct, min gap 7 | all distinct |
| 18 | 10-11 distinct, min gap 8 | all distinct |
| **21** | **13 distinct, min gap 8** | — |
| **11** | — | **all distinct, min gap 7 beyond** |

So 21 and 11. On a 1700pt screen the only repeat on a long edge is eight
tiles (~960pt) apart.

Recipes are dealt from a **deck** — reshuffled full passes of the recipe set —
rather than sampled independently per edge. Sampling left whole motifs unused
by chance; the deck guarantees each of the 21 tiles on a long edge is a
different recipe.

## Regenerating

    python3 generate.py --seed 1996          # writes into this folder
    python3 generate.py --seed 7 --out /tmp/try

Needs Pillow (developed against 12.3). Runs in about a second. Everything is
generated programmatically — no fetched or third-party assets.

Tiles are supersampled 4x and downscaled with LANCZOS, since `ImageDraw` has
no antialiasing. Pixel-art motifs are drawn on multiples of the supersample
factor so their edges land on exact output pixels and stay crisp.

Auditioning a change: render the recipe set to a folder and montage it at
the size the frame actually draws (`240x120` is the top/bottom tile at 2x a
60pt band) — anything that stops reading there will not read on screen.

    magick montage top-*.png -tile 6x -geometry 200x100+3+3 \
      -background '#222' /tmp/sheet.png

## Possible tuning

- The scanline strength (`scanlines(strength=0.14)`) is conservative. Raising
  it deepens the CRT feel but starts eating the darker tiles.
- `chrome_strip` and `starfield` are the two calm tiles. If the frame reads as
  too loud, widen their share by listing them twice in `RECIPES`.
- Tape damage fires on 30% of tiles (`glitchy` in `main`). It sometimes tears
  a Win95 title bar in a way that looks like a rendering bug rather than an
  artifact; drop to ~0.15 if that reads wrong in place.
