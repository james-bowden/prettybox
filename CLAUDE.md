# CLAUDE.md

Guidance for Claude Code (or any LLM) working in this repository.

## What this is

A decorative frame drawn around the edges of a screen, in the margin a tiling
window manager leaves around tiled windows. Hammerspoon draws it with
`hs.canvas`; the margin comes from the window manager. The frame never covers a
window because it only ever draws inside that margin.

## Setup

```bash
brew install --cask hammerspoon
git clone https://github.com/james-bowden/prettybox
cd prettybox
mkdir -p ~/.hammerspoon        # Hammerspoon only creates it on first launch
cp -r screenframe.lua aerogaps.lua frame ~/.hammerspoon/
cp init.lua ~/.hammerspoon/init.lua        # only if you have none already
open -a Hammerspoon
```

No permissions are required. The frame draws; it never reads other apps'
windows, so neither Accessibility nor Screen Recording is needed. If something
asks for them, something is wrong.

Themes that use images ship their **generator**, not its output — the repo
would be ~180MB otherwise. Run `generate.py` inside a theme folder before
selecting it, or it will render as a plain colour band. Generators need Pillow,
sweeps need lupa; see `requirements.txt`, and use a venv (macOS refuses
`pip install` into the system Python).

## Layout

```
screenframe.lua     the engine: geometry, themes, menu bar, watchers
aerogaps.lua        reads gap widths out of ~/.aerospace.toml
init.lua            example Hammerspoon config
frame/<theme>/      one folder per theme
tools/render_comp.py  render a procedural theme to PNG, no Hammerspoon needed
```

A theme is a folder. `theme.lua` returns a table (`fill`, `seed`, optional
`secondary` / `deprecated` / `group`). Then either:

- **procedural** — `composition.lua` returns `f(ctx) -> { canvas elements }`
- **image tiles** — PNGs named `top-1.png`, `left-3.png`, `corner-tl.png`, …
  discovered automatically. Horizontal tiles are 2:1, vertical 1:2, corners 1:1.

## THE CONTAINMENT RULE

**Read this before touching any composition.**

`hs.canvas` cannot clip to the *outside* of a shape. Both `reversePath` and
even-odd composite paths were measured clipping to the interior instead — the
opposite of what is wanted. There is therefore **nothing to trim overspill**:
any shape crossing the inner edge of the band draws on top of the user's
windows.

Three consequences, each of which has already caused a real bug here:

1. **Size first, then position.** A shape must be sized to what fits at that
   point on the ring (`fitFrac`), and only then positioned with room reserved
   for its own extent (`safeT`). Centring an oversized shape is not enough.
2. **Corners are tighter than straights.** The band bends, so a point pushed
   inward along an arc normal closes on the window corner faster than a flat
   offset suggests. Measured overshoot at `t = 0.46` on a corner: ~4.7pt. Use
   `ring.limitAt(s)`.
3. **A two-point polyline straddling a corner draws a chord THROUGH the
   window.** Both endpoints can be individually safe while the straight line
   between them cuts the corner. This bug has appeared twice, once at 95pt of
   intrusion on a 90pt band. Route every multi-point form through `ringPath` /
   `ringRun`, which samples along the ring.

Never draw a full-canvas fill and expect a clip to protect the window area.
Draw the band as four strips that by construction exclude the window rect.

### Verifying

Every procedural theme ships a sweep. Run it after any change to a motif's
size, position, or vertex handling:

```bash
python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
cd frame/kandinsky-minimal && /tmp/luaenv/bin/python sweep.py
```

`kandinsky-gentle-accent` has the same. `twombly` has one too, but it needs
`numpy` as well as `lupa` and takes its own route: that composition measures
~300k points per render, so the traversal runs inside Lua and returns one
number, with `sweep.py --verify` cross-checking a sample against an independent
numpy implementation. `kandinsky` is the exception: it ships `sweep.lua`, an
older in-Hammerspoon version fixed to one screen geometry.

It loads `composition.lua` into a real Lua interpreter via `lupa` — no
Hammerspoon — and reports the deepest intrusion into the window across many
seeds and screen geometries. **It must report 0.000pt.** Sweeps take minutes on
dense themes; run them in the background and poll.

Measure against the *rounded* window rect. A square-rect approximation
over-reports near corners by several points and will send you chasing
phantoms.

## Performance

`hs.canvas` redraws the **whole canvas** whenever anything changes. Measured:

```
ms per frame = 2.05 + 0.652 x (total elements on the canvas)
```

- Canvas **area is irrelevant**. So is `wantsLayer`. So is the number of
  attribute writes — one write costs what eighty-five do.
- A **static element costs exactly as much as a moving one**.
- This is a **per-frame** cost, so it only applies while a timer runs. A still
  frame is drawn once; ~350 elements costs ~0.3% of a core.
- Animation is therefore brutally expensive: ~3.8% of a core for 18 elements at
  2fps. `frame/kandinsky-gentle-accent/` has the machinery and it is switched
  off; `probe.lua` there reproduces all of the above.

### Watchers are the other CPU trap

Four separate CPU regressions in this project were watchers doing too much:

- No coalescing — a burst of file writes queued one rebuild *per file* (12.5%).
- A canvas spanning the **menu bar** — a full-screen floating window under the
  menu bar makes the window server churn continuously, and makes the menu bar
  itself beachball (3.7%).
- `init.lua` watching `~/.hammerspoon/` recursively and reloading on any
  `.lua`, sweeping in every theme file (25%).
- The theme watcher rebuilding on changes to **any** theme rather than the
  active one (42%, 7 rebuilds in 10s).

If CPU is high, check `screenframe.rebuildCount` twice a few seconds apart
before suspecting the drawing.

## Useful commands

```bash
hs -c 'screenframe.status()'                  # theme, geometry, gaps
hs -c 'screenframe.listThemes()'
hs -c 'screenframe.setTheme("kandinsky")'
hs -c 'screenframe.setEnabled(false)'         # panic switch; menu bar has it too
hs -c 'screenframe.snapshot("/tmp/f.png")'    # render the frame, no permissions
hs -c 'screenframe.rebuildCount'
```

`hs -c` intermittently hangs on long-running calls. Have the Lua write results
to a file and poll it rather than blocking on the return value.

## Working style here

- **Look at the output.** Every theme has a renderer or a contact-sheet script.
  Rendering and actually viewing the image has caught bugs that reasoning did
  not: doubled highlight lines, colour-duplicate variants, covers landing next
  to themselves, a comb clipped into a row of stubs.
- **Measure, don't infer.** Two confident cost models in this project were
  wrong (cost-per-write, cost-per-area). Both were settled in minutes by a
  probe. If a change is justified by a performance argument, measure it first.
- **Don't restructure the engine on a hypothesis.** A four-canvas rewrite was
  proposed and then disproved by measurement before any code moved.
- Themes are self-contained. Adding one should touch nothing outside its
  folder. If you think you need an engine change, say what and why.
- Superseded themes are kept, marked `deprecated = true`, with a `NOTES.md`
  recording *why* — several contain findings worth reusing.
