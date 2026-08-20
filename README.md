# prettybox

You've got a bigger screen than you really need for work. You have a wallpaper
and a screensaver that you like, but you never see them, because they only
appear when you're not actually using your computer. What if your display had
art... and work... at the same time?

**prettybox** defines a customizable frame around your screen that persists
across window/desktop changes. That way you can do work and have some ambient
visual design elements present.

![prettybox in use](docs/images/screenshot-kandinsky-gentle-accent.png)

## How it works

A tiling window manager already leaves an empty margin around your windows.
prettybox draws in that margin. Hammerspoon paints a click-through,
always-on-top `hs.canvas` in the gap, so the frame sits flush against your
windows and never covers them — it is drawn *only* inside the margin, and there
is a hard verification harness (see below) that proves it.

![the frame alone](docs/images/frame-kandinsky-gentle-accent.png)

<sub>The frame on its own. The dark panel is where your windows go — nothing is
ever drawn there.</sub>

Because it's a canvas and not a wallpaper, it stays put when you switch
workspaces, change apps, or full-screen something in a tile.

Two kinds of theme:

- **Procedural** — Lua that draws shapes. Resolution-independent, rescales when
  you change your gap width, tiny on disk.
- **Image tiles** — PNGs laid end to end around the edge. Right for photos,
  textures, album art, anything you can't express as geometry.

## Install

```bash
brew install --cask hammerspoon

git clone https://github.com/james-bowden/prettybox
cd prettybox

mkdir -p ~/.hammerspoon          # Hammerspoon only creates this on first launch
cp -r screenframe.lua aerogaps.lua frame ~/.hammerspoon/
cp init.lua ~/.hammerspoon/init.lua     # skip if you already have one; see below

open -a Hammerspoon
```

If you already have an `~/.hammerspoon/init.lua`, don't overwrite it — just add:

```lua
require("hs.ipc")                          -- enables the `hs` command line tool
screenframe = require("screenframe")
```

`hs.ipc` is what makes `hs -c '...'` work. Every diagnostic command below
depends on it.

**No permissions needed.** prettybox draws; it never inspects other apps'
windows. It needs neither Accessibility nor Screen Recording. (Your window
manager needs Accessibility, but that's between you and it.)

A `▣` appears in your menu bar: pick a theme, or turn the frame off.
Themes that don't suit every attached screen are greyed out; see
[More than one monitor](#more-than-one-monitor).

### Themes that use images

To keep this repo under a megabyte instead of ~180MB, image themes ship their
**generator**, not its output. The generators need Pillow. On current macOS
`pip3 install` into the system Python is blocked, so use a venv:

```bash
python3 -m venv ~/.hammerspoon/frame/.venv
~/.hammerspoon/frame/.venv/bin/pip install -r /path/to/prettybox/requirements.txt
```

Then, **from inside the theme's own folder** (the generators write beside
themselves, and the engine only looks in `~/.hammerspoon/frame/`):

```bash
cd ~/.hammerspoon/frame/textile        && ~/.hammerspoon/frame/.venv/bin/python generate.py
cd ~/.hammerspoon/frame/nostalgic-web  && ~/.hammerspoon/frame/.venv/bin/python generate.py
cd ~/.hammerspoon/frame/kandinsky-tiles && ~/.hammerspoon/frame/.venv/bin/python generate.py
```

Until you do, they render as a plain colour band. The three procedural themes —
`kandinsky`, `kandinsky-gentle-accent`, `kandinsky-minimal` — need no
generation and work immediately. (`kandinsky-tiles` is an image theme despite
the name.)

## You need something that leaves a gap

prettybox draws in a margin; it does not create one. Something has to reserve
that space or the frame will simply sit on top of your windows.

This was built against **[AeroSpace](https://github.com/nikitabobko/AeroSpace)**,
and that's the only integration that is automatic: `aerogaps.lua` parses
`~/.aerospace.toml` and reads your `[gaps]` values directly, including
AeroSpace's per-monitor syntax. Change your gaps and the frame follows, live.

```toml
[gaps]
inner.horizontal = 6
inner.vertical   = 6
outer.left   = 60
outer.right  = 60
outer.top    = 60
outer.bottom = 60
```

**Using yabai, or something else?** See [Other window
managers](#other-window-managers) below. The engine only needs four numbers,
and swapping the source is one small file.

## Configuration

Everything below is in `~/.hammerspoon/screenframe.lua`, near the top.

### Frame width

The frame width *is* your window manager's outer gap — they're read from the
same place, so they can't drift apart. Want a chunkier frame? Change the gap:

```toml
outer.top = 100      # in ~/.aerospace.toml
```

The frame redraws automatically. Procedural themes rescale their motifs to the
new width; image themes rescale by aspect ratio. Each side is read
independently, so asymmetric gaps work — a fat bottom edge and thin sides is
fine.

### Which monitors get a frame

By default the frame appears on **every screen except your laptop's built-in
display** — the assumption being that the big external monitor has room to
spare and the laptop screen doesn't.

```lua
M.skipPattern = "Built%-in"
```

That's a Lua pattern matched against the display name (note `%-` escapes the
hyphen). Some variations:

```lua
M.skipPattern = "Built%-in"        -- default: external monitors only
M.skipPattern = "^$"               -- every screen, including the laptop
M.skipPattern = "Built%-in|DELL"   -- skip the laptop and any Dell
```

To find your display names: `hs -c 'hs.screen.allScreens()[1]:name()'`, or just
run `hs -c 'screenframe.status()'`, which lists every screen and marks the
skipped ones.

You can also give different monitors different frame widths — that's an
AeroSpace feature, and prettybox follows it per screen:

```toml
outer.top = [{ monitor."Your Display Name" = 80 }, 0]   # 80 there, 0 elsewhere
```

### More than one monitor

Every screen gets the **same theme**. There is one active theme and it is
painted on each screen, so plugging in a second monitor never leaves you
with two different frames to keep in sync.

That does mean a theme has to suit every attached screen at once. Themes that
don't are **greyed out in the menu**, with the reason beside the name, and
`setTheme` refuses them:

```
ytmusic  -- Sceptre B34: lays 34x8 tiles, built for 32x32
```

Most themes fit anything, and that is measured rather than assumed: the
engine sizes image tiles from their aspect ratio and procedural themes draw
along the ring, so both follow whatever panel they land on. All the themes
shipped here render identically proportioned on a 21:9 panel and a 16:9 one.

**A new monitor starts with no frame at all, and that is the usual surprise.**
AeroSpace matches gap values per monitor name, so a display you haven't listed
gets the trailing default — usually `0` — and there is then no margin to draw
in. Add it:

```toml
outer.top = [{ monitor."D3218HN" = 60 }, { monitor."Sceptre" = 60 }, 0]
```

The menu says so directly when it happens (`! Sceptre B34: no gap set,
nothing to draw in`), and so does `hs -c 'screenframe.status()'`.

For what each attached screen looks like to the checks above:

```bash
hs -c 'screenframe.screenFacts()'         # aspect, gap, tile counts per screen
hs -c 'screenframe.themeIssues("ytmusic")' # why one theme is greyed out
```

A theme states its own requirements in `theme.lua`, and states only the ones
it actually has:

```lua
requires = {
  minGap = 40,                        -- pt of band its motifs need
  aspect = { min = 1.2, max = 2.6 },  -- panel aspect it is verified for
  tiles  = { h = 32, v = 32 },        -- per-edge tile counts it can serve
}
```

### Rounded corners

macOS rounds window corners, which would leave a notch of desktop showing at
each inner corner of a square frame. prettybox fills those with a matching
radius:

```lua
M.cornerRadius = 10     -- raise if your windows are rounder, lower if it
                        -- covers window content
```

### How far the frame reaches above the tiling area

```lua
M.menuBarOverscan = 2
```

The canvas pokes 2pt above your windows' top edge, because otherwise a 1pt
sliver of desktop shows between the menu bar and the frame. Do **not** raise
this a lot: a full-screen canvas sitting under the menu bar makes the window
server churn continuously and the menu bar beachball on hover. Two points is
enough to hide the seam and small enough to be harmless.

## Included themes

| Theme | Kind | |
|---|---|---|
| `kandinsky` | procedural | Bauhaus vocabulary — concentric circles, triangles, fans, checkerboards, calligraphic marks |
| `kandinsky-gentle-accent` | procedural | After *Gentle Accent* (1934): small signs written along hairline staves, on warm paper |
| `kandinsky-minimal` | procedural | Same reference, sparser — signs on registers with real silence between |
| `kandinsky-tiles` | image | The first pass, kept as a worked example of the tiling path |
| `textile` (+28 more) | image | Fair Isle, kilim, sashiko, ikat, shibori, night sky, terrazzo, argyle… 29 pattern families × 21 colourways |
| `nostalgic-web` | image | GeoCities-era web: star fields, rainbow rules, Win95 chrome, hit counters, CRT scanlines |
| `ytmusic` | image | Album covers from your own listening history |
| `solid-blue`, `solid-dark` | — | Flat colour. Useful for telling whether a problem is your theme or your geometry |

In use, on a real desktop:

`ytmusic` — album covers from your own listening history:

![ytmusic in use](docs/images/screenshot-ytmusic.png)

`textile-green-squares` — one of 29 textile variants:

![textile-green-squares in use](docs/images/screenshot-textile-green-squares.png)

`nostalgic-web`:

![nostalgic-web in use](docs/images/screenshot-nostalgic-web.png)

### The 29 textile variants

`generate.py` builds all of them. Run it from
`~/.hammerspoon/frame/textile/` — it writes sibling folders that the engine
picks up, so running it inside the git clone produces 29 folders nothing reads:

```bash
python3 generate.py --list                        # families and colourways
python3 generate.py --chart kilim --colourway indigo
python3 generate.py --all                         # every family, ~3.5 min
```

Any of the 29 families can be built in any of the 21 colourways, so
`nightsky` isn't locked to navy and `green-squares` isn't locked to green.

### ytmusic

Builds a frame from album covers of things you've actually listened to.

YouTube Music's OAuth path has been broken since 2025-08-29 (calls return
`HTTP 400` even with a valid token —
[ytmusicapi#813](https://github.com/sigma67/ytmusicapi/issues/813)), so it uses
browser-header auth:

```bash
cd ~/.hammerspoon/frame/ytmusic

# setup_auth.sh expects this venv to exist, one level above the theme folder
python3 -m venv ~/.hammerspoon/ytmusic-venv
~/.hammerspoon/ytmusic-venv/bin/pip install ytmusicapi Pillow requests

./setup_auth.sh                                          # copy request headers
~/.hammerspoon/ytmusic-venv/bin/python fetch_history.py  # 30 most recent albums
~/.hammerspoon/ytmusic-venv/bin/python build.py          # covers -> tiles
```

`build.py --contact-sheet` additionally shells out to ImageMagick (`magick`).

`manifest.json` lists every album with an `include` flag — flip one to `false`
and re-run `build.py` alone to drop it, no re-fetching. Album art is **not**
committed to this repo; it is fetched to your machine and stays there.

## Making your own

A theme is a folder in `frame/`. Nothing else needs to change — drop it in and
it appears in the menu.

The smallest possible theme is one file:

```lua
-- frame/sunset/theme.lua
return {
  fill = { red = 0.98, green = 0.72, blue = 0.45, alpha = 1 },
}
```

For images, add PNGs with these names and they're picked up automatically:

```
top-1.png … top-N.png        2:1  (480x240 works well)
bottom-1.png … bottom-N.png  2:1
left-1.png … left-N.png      1:2  (240x480)
right-1.png … right-N.png    1:2
corner-tl.png, corner-tr.png, corner-bl.png, corner-br.png   1:1
```

The engine deals tiles from reshuffled decks, so every run of *N* tiles uses
all *N* exactly once and no image ever lands next to itself. More variants =
less visible repetition; a long edge lays about 15 tiles.

For procedural themes, add `composition.lua` returning `f(ctx) -> {elements}`.
Start from `frame/kandinsky-minimal/` — it's the clearest — and read its
`NOTES.md`.

`tools/render_comp.py` renders a procedural theme straight to a PNG without
Hammerspoon running, which makes iterating much faster:

```bash
/tmp/luaenv/bin/python tools/render_comp.py frame/kandinsky/composition.lua /tmp/out.png frame/kandinsky/theme.lua 7
```

It assumes a 1920x1055 screen with 60pt gaps and only draws `circle` and
`segments` elements — a theme using rectangles will render incomplete. Themes
with per-form transforms ship their own `render.py` instead.

### Doing it with an LLM

This is genuinely a good task to hand to a coding agent, and the repo is set up
for it. `CLAUDE.md` contains the architecture, the safety rule that matters,
and the traps that have already bitten. Things that work well:

- *"Make me a theme based on [painting / album cover / era / colour palette].
  Research it first, then generate tiles with Pillow."*
- *"Arrange these 40 photos into a frame, cropped square, with even gutters."*
- *"Take the textile generator and add a family that looks like [thing]."*
- *"Read this image and derive a palette from it, then build a procedural
  theme in that palette."*

Two things to insist on, both learned the hard way:

1. **Make it look at its own output.** Every theme here has a renderer or a
   contact-sheet script. Rendering a PNG and actually viewing it caught bugs
   that reasoning never would: doubled highlight lines, colour-identical
   "variants", album covers landing beside themselves, a motif clipped into a
   row of stubs.
2. **Make it run the containment sweep.** For procedural themes this is not
   optional — see below.

### The one rule

`hs.canvas` cannot clip to the *outside* of a shape. Nothing trims overspill,
so any shape crossing the inner edge of the band **draws on top of your
windows**. Procedural themes must therefore size a shape to what fits *and
then* position it with room reserved. Corners are tighter than straight runs,
and a two-point line whose endpoints straddle a corner cuts a chord straight
through the window even though both ends are safe.

Each procedural theme ships a sweep that checks this offline, without
Hammerspoon:

```bash
python3 -m venv /tmp/luaenv && /tmp/luaenv/bin/pip install lupa
cd ~/.hammerspoon/frame/kandinsky-minimal && /tmp/luaenv/bin/python sweep.py
```

It must report `0.000pt`. `CLAUDE.md` has the full explanation.

`kandinsky-gentle-accent` has the same `sweep.py`. `kandinsky` is the odd one
out: it ships `sweep.lua`, an older in-Hammerspoon version driven with
`hs -c 'dofile(...)'`, fixed to one screen geometry. Port it if you change that
theme's motifs.

## Other window managers

**Only AeroSpace is implemented.** Everything below is a sketch of what
adapting would take — none of it is written, and none of it has been tested.

The engine asks for exactly four numbers per screen. `aerogaps.lua` is the only
file that knows where they come from, and it exposes one function:

```lua
aerogaps.forScreen(screen)  -->  { top =, bottom =, left =, right = }
```

Swap that for something else and everything downstream — themes, geometry,
menu — works unchanged. If you hardcode the numbers you don't even need a
window manager's config; you just need it to actually leave the gap.

| Manager | Outer gap setting | How to read it |
|---|---|---|
| **AeroSpace** *(implemented)* | `gaps.outer.top/right/bottom/left` | parse `~/.aerospace.toml` |
| **yabai** | `top_padding`, `bottom_padding`, `left_padding`, `right_padding` | `yabai -m config top_padding` prints the current value |
| **Amethyst** | `screen-padding-top/bottom/left/right` | parse `~/.amethyst.yml` |
| **Rectangle** | `screenEdgeGapTop/Bottom/Left/Right` | `defaults read com.knollsoft.Rectangle screenEdgeGapTop` |
| **Loop** | padding blob under `com.MrKai77.Loop` | awkward — easier to type the number into `aerogaps.lua` |
| **macOS built-in tiling** (Sequoia+) | on/off only | not readable — see below |

**yabai** looks like the easiest port. Two things to know. Its config is a
*shell script*, not a declarative file, and padding can be changed at runtime
with `yabai -m space --padding`, so parsing the file is the wrong approach —
query the running instance instead. And padding does **not** require disabling
SIP; yabai's man page annotates every SIP-dependent feature, and no padding or
gap setting carries that annotation. You'd want a per-space read, since yabai
scopes padding to spaces rather than displays:
`yabai -m config --space 3 top_padding`. Its `display_added` / `display_resized`
/ `space_changed` signals are also SIP-independent and would map neatly onto
prettybox's existing redraw triggers. (Note the repo now lives at
[`asmvik/yabai`](https://github.com/asmvik/yabai).)

**macOS's built-in tiling won't work.** Sequoia added a *Tiled Windows Have
Margins* switch under Desktop & Dock → Windows, but it's on/off with no size,
no documented defaults key, and nothing to read — so the frame can't be aligned
to it.

**With no tiling manager, the frame will overlap your windows, and there is no
fix.** macOS provides no way for a third-party app to reserve screen space.
`NSScreen.visibleFrame` excludes only the menu bar, Dock and camera housing,
and has no setter; there is no public *or private* equivalent of an appbar. The
clinching evidence is yabai's own source — it never calls `visibleFrame`, it
starts from raw `CGDisplayBounds` and subtracts padding by hand, and yabai is
as private-API-aggressive as macOS software gets. The only alternative is
watching windows via the Accessibility API and resizing them yourself, which is
reactive rather than preventive: you cannot pre-empt the green zoom button
(its target frame is decided inside the target app's process), and full-screen
windows get their own Space and will cover the frame regardless. If you have no
tiler, the honest options are to run one, or make the frame thin enough that
overlap doesn't matter.

### Windows and Linux — not implemented, but both look tractable

**Windows may actually be a better fit than macOS.** `SHAppBarMessage` lets an
app register as a desktop toolbar, and Microsoft's docs are explicit that "the
system prevents other applications from using the desktop area used by an
appbar" and that any number of appbars can coexist — so four appbars, one per
edge, would shrink the work area and **maximised windows would obey it with no
tiling manager at all**. That's the thing macOS can't do. The drawing side is a
layered window with `WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST |
WS_EX_NOACTIVATE` (click-through requires *both* LAYERED and TRANSPARENT —
TRANSPARENT alone only affects paint order), which AutoHotkey v2 can put up in
a few lines. If you'd rather sit on a tiler, GlazeWM's
`gaps.outer_gap.{top,right,bottom,left}` in a plain YAML file is the cleanest
to read; komorebi's `default_workspace_padding` is readable too but note it's
under a source-available, non-OSI licence. One unverified assumption worth
prototyping first: whether an appbar can hold its reservation *and* be
click-through at the same time.

**Linux is the easiest port** — a layer-shell surface with
`set_exclusive_zone(0)` and an empty input region, or on X11 an
override-redirect window with an empty Shape input region. Reading gaps is a
small adapter per WM: i3 exposes them over IPC
(`i3-msg -t get_tree | jq '..|select(.type?=="workspace")|.gaps'`), Hyprland via
`hyprctl getoption general:gaps_out -j` (query it, don't parse
`hyprland.conf` — that format is being retired), bspwm via
`bspc query -T -m focused`. sway is the awkward one and is easiest handled by
subtracting `workspace.rect` from `output.rect`.

If you build any of these, a PR would be welcome.

## Troubleshooting

| Symptom | |
|---|---|
| Frame doesn't appear | `hs -c 'screenframe.status()'` — check the screen isn't `[skipped]` and gaps aren't 0 |
| Frame covers my windows | Your window manager's gap and the frame width disagree; `status()` prints both |
| Plain colour band, no pattern | Image theme with no images — run its `generate.py` |
| High CPU | Check `screenframe.rebuildCount` twice, a few seconds apart. If it's climbing, a watcher is looping, not the drawing |
| Menu bar beachballs | `M.menuBarOverscan` is too large |
| Everything looks wrong | Switch to `solid-blue` — if that looks right, it's the theme, not the geometry |

Panic switch: the menu bar's **Turn frame OFF**, or `hs -c
'screenframe.setEnabled(false)'`. It persists across reloads.

## License

MIT — see [LICENSE](LICENSE).

Two things the licence does not cover, because they aren't mine to license:

- **Album art** fetched by the `ytmusic` theme is third-party artwork. It is
  downloaded to your machine and is deliberately not committed here.
- **Artwork references.** The Kandinsky themes are original generative
  compositions in the visual language of specific paintings — they contain no
  reproduction of any painting, and none is distributed.

## Acknowledgements

Built with [Hammerspoon](https://www.hammerspoon.org/) and
[AeroSpace](https://github.com/nikitabobko/AeroSpace). Artwork references are
noted in each theme's `NOTES.md`; the Kandinsky themes are original
compositions in the visual language of specific paintings, not reproductions.
