#!/usr/bin/env python3
"""
Offline renderer for kandinsky-gentle-accent. No Hammerspoon involved.

Draws what hs.canvas would draw -- the ground strips and corner notches that
screenframe.lua lays down, then the composition's elements, each through its
own `transformation` matrix -- and can step the real Lua update loop between
frames, so the motion can actually be watched before it is ever loaded.

    render.py still  out.png  [seed]
    render.py sheet  out.png  [seed] [seconds-between-frames] [rows] [cols]
    render.py gif    out.gif  [seed] [seconds-of-motion] [speedup]

`sheet` is the one to look at when you cannot open a GIF: a grid of frames
sampled N seconds apart, which shows drift, clustering and rotation at a
glance. `gif` is for watching it properly.
"""

import math
import os
import sys

import lupa
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
COMP = os.path.join(HERE, "composition.lua")
THEME = os.path.join(HERE, "theme.lua")

W, H, GAP, OX, OY = 1920, 1055, 60, 0, 2
CW, CH = 1920, 1055 + OY
CORNER = 10.0
FPS = 2


def lua_setup(seed, mode=None):
    """theme.lua FIRST. It publishes KANDINSKY_MOTION, and composition.lua
    reads `mode` off it to choose between the still budget (~140 elements) and
    the animated one (18). Building before the theme was loaded silently
    rendered the animated composition and made `still` look empty."""
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    theme = None
    if os.path.exists(THEME):
        theme = L.execute(open(THEME).read())
    if mode:
        L.execute("KANDINSKY_MOTION = { mode = '%s', fps = %d }" % (mode, FPS))
    fn = L.eval("loadfile")(COMP)()
    ctx = L.table_from(
        {"W": W, "H": H, "ix": GAP, "iy": GAP, "iw": W - 2 * GAP,
         "ih": H - 2 * GAP, "ox": OX, "oy": OY, "seed": seed, "time": 0}
    )
    els = fn(ctx)
    return L, ctx, els, theme


def col(c, mul=1.0):
    if c is None:
        return None
    a = c["alpha"] if c["alpha"] is not None else 1
    return (int(c["red"] * 255), int(c["green"] * 255), int(c["blue"] * 255),
            int(a * mul * 255))


def snapshot(els, xf):
    """Freeze the Lua element list + current matrices into plain Python."""
    out = []
    for i, (_, e) in enumerate(els.items(), start=1):
        m = xf[i] if xf is not None else None
        if m:
            mat = (m["m11"], m["m12"], m["m21"], m["m22"], m["tX"], m["tY"])
        else:
            mat = (1, 0, 0, 1, 0, 0)
        act = (e["action"] or "").lower()
        rec = {
            "type": e["type"], "mat": mat,
            "fill": col(e["fillColor"]) if "fill" in act else None,
            "stroke": col(e["strokeColor"]) if "stroke" in act else None,
            "sw": e["strokeWidth"] or 1,
        }
        if e["type"] == "circle":
            rec["c"] = (e["center"]["x"], e["center"]["y"])
            rec["r"] = e["radius"]
            g = e["fillGradientColors"]
            if e["fillGradient"] == "radial" and g is not None:
                gl = [col(c) for _, c in g.items()]
                rec["grad"] = (gl[0], gl[-1])
        else:
            rec["pts"] = [(p["x"], p["y"]) for _, p in e["coordinates"].items()]
            rec["closed"] = bool(e["closed"])
        out.append(rec)
    return out


def apply(mat, x, y):
    m11, m12, m21, m22, tx, ty = mat
    return (m11 * x + m21 * y + tx, m12 * x + m22 * y + ty)


def scale_of(mat):
    m11, m12, m21, m22, _, _ = mat
    return math.sqrt(abs(m11 * m22 - m12 * m21))


def radial(img, cx, cy, r, inner, outer):
    """A real radial gradient, matching hs.canvas: the first colour at the
    centre linearly interpolated to the last at the rim, alpha included."""
    r = int(math.ceil(r))
    if r <= 1:
        return
    n = 2 * r
    yy, xx = np.mgrid[0:n, 0:n]
    u = np.sqrt((xx - r + 0.5) ** 2 + (yy - r + 0.5) ** 2) / r
    u = np.clip(u, 0, 1)
    tile = np.zeros((n, n, 4), dtype=np.uint8)
    for k in range(4):
        tile[:, :, k] = np.clip(inner[k] + (outer[k] - inner[k]) * u, 0, 255)
    tile[:, :, 3] = np.where(u >= 1, 0, tile[:, :, 3])
    patch = Image.fromarray(tile, "RGBA")
    img.alpha_composite(patch, (int(cx) - r, int(cy) - r))


def draw(recs, theme, S=1):
    fill = col(theme["fill"]) if theme is not None else (25, 27, 34, 255)
    img = Image.new("RGBA", (int(CW * S), int(CH * S)), (110, 110, 110, 255))
    d = ImageDraw.Draw(img, "RGBA")

    inx, iny = OX + GAP, OY + GAP
    iw, ih = W - 2 * GAP, H - 2 * GAP
    for r in [(0, 0, CW, iny), (0, iny + ih, CW, CH - (iny + ih)),
              (0, iny, inx, ih), (inx + iw, iny, CW - (inx + iw), ih)]:
        x, y, w, h = [v * S for v in r]
        d.rectangle([x, y, x + w, y + h], fill=fill)
    # corner notches
    for (px, py, cx, cy, a1, a2) in [
        (inx, iny, inx + CORNER, iny + CORNER, 180, 270),
        (inx + iw, iny, inx + iw - CORNER, iny + CORNER, 270, 360),
        (inx + iw, iny + ih, inx + iw - CORNER, iny + ih - CORNER, 0, 90),
        (inx, iny + ih, inx + CORNER, iny + ih - CORNER, 90, 180),
    ]:
        pts = [(px * S, py * S)]
        for i in range(13):
            a = math.radians(a1 + (a2 - a1) * i / 12)
            pts.append(((cx + math.cos(a) * CORNER) * S,
                        (cy + math.sin(a) * CORNER) * S))
        d.polygon(pts, fill=fill)

    for rec in recs:
        mat, k = rec["mat"], scale_of(rec["mat"])
        if rec["type"] == "circle":
            x, y = apply(mat, *rec["c"])
            r = rec["r"] * k
            box = [(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S]
            if rec.get("grad"):
                radial(img, x * S, y * S, r * S, rec["grad"][0], rec["grad"][1])
            elif rec["fill"]:
                d.ellipse(box, fill=rec["fill"])
            if rec["stroke"]:
                d.ellipse(box, outline=rec["stroke"], width=max(1, int(rec["sw"] * k * S)))
        else:
            pts = [apply(mat, px, py) for px, py in rec["pts"]]
            pts = [(x * S, y * S) for x, y in pts]
            if len(pts) < 2:
                continue
            if rec["fill"]:
                d.polygon(pts, fill=rec["fill"])
            if rec["stroke"]:
                d.line(pts + ([pts[0]] if rec["closed"] else []),
                       fill=rec["stroke"], width=max(1, int(rec["sw"] * k * S)),
                       joint="curve")
    return img


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "still"
    out = sys.argv[2] if len(sys.argv) > 2 else "/tmp/km.png"
    seed = int(sys.argv[3]) if len(sys.argv) > 3 else 5

    # `still` renders whatever theme.lua says. `sheet` and `gif` exist only to
    # watch motion, so they force it on regardless.
    L, ctx, els, theme = lua_setup(
        seed, "physics" if what in ("sheet", "gif") else None)
    world, step = ctx.world, ctx.step
    dt = 1.0 / FPS

    if what == "still":
        img = draw(snapshot(els, world.xf), theme, S=2)
        img.resize((CW, CH), Image.LANCZOS).convert("RGB").save(out)
        print(f"{len(list(els.items()))} elements -> {out}")

    elif what == "sheet":
        gap = float(sys.argv[4]) if len(sys.argv) > 4 else 20.0
        rows = int(sys.argv[5]) if len(sys.argv) > 5 else 5
        cols = int(sys.argv[6]) if len(sys.argv) > 6 else 2
        s = 0.5
        tiles = []
        for n in range(rows * cols):
            if n > 0:
                for _ in range(int(gap * FPS)):
                    step(world, dt)
            im = draw(snapshot(els, world.xf), theme, S=s).convert("RGB")
            tiles.append(im)
        tw, th = tiles[0].size
        sheet = Image.new("RGB", (tw * cols + 6 * (cols - 1),
                                  th * rows + 6 * (rows - 1)), (0, 0, 0))
        for i, im in enumerate(tiles):
            sheet.paste(im, ((i % cols) * (tw + 6), (i // cols) * (th + 6)))
        sheet.save(out)
        print(f"{rows * cols} frames, {gap}s apart -> {out} ({sheet.size[0]}x{sheet.size[1]})")

    elif what == "gif":
        secs = float(sys.argv[4]) if len(sys.argv) > 4 else 20.0
        speed = float(sys.argv[5]) if len(sys.argv) > 5 else 1.0
        s = 0.42
        every = max(1, int(round(speed * FPS / 12.5)))  # 12.5fps playback
        frames = []
        total = int(secs * FPS)
        for n in range(total):
            if n % every == 0:
                frames.append(draw(snapshot(els, world.xf), theme, S=s)
                              .convert("P", palette=Image.ADAPTIVE, colors=128))
            step(world, dt)
        frames[0].save(out, save_all=True, append_images=frames[1:],
                       duration=80, loop=0, optimize=True)
        print(f"{len(frames)} frames, {secs}s of motion at {speed}x -> {out}")


if __name__ == "__main__":
    main()
