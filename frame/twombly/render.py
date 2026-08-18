#!/usr/bin/env python3
"""
Offline renderer for frame/twombly. No Hammerspoon involved.

    render.py out.png [seed] [geometry]

geometry is one of the keys in GEOMETRIES below; default "wide".

tools/render_comp.py in the repo root already renders a composition to PNG,
but it draws each element with a plain PIL call, and three of the things this
theme depends on are invisible to it:

  * RADIAL GRADIENTS. Every soft blot here -- the unevenness of the house
    paint, the rag marks, the chalk haze, the erasure that makes the whole
    thing read as a blackboard -- is a gradient-filled circle. The shared
    renderer draws the flat fallback colour instead, so erasure comes out as
    a row of hard grey discs and the picture looks nothing like itself.
  * DASH PATTERNS. The dry, skipping crayon pass is a strokeDashPattern.
  * ALPHA COMPOSITING PER ELEMENT. PIL's line() draws each segment
    separately, so a semi-transparent polyline double-darkens itself at every
    single vertex. With paths several hundred points long that turns a 40%
    line into a solid one. Each element here is rendered opaque into its own
    small layer and composited once, which is what CoreGraphics does.

Round caps and joins are honoured too, which matters for a theme whose
subject is the end of a crayon stroke.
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

CORNER = 10.0      # screenframe.lua M.cornerRadius
OVERLAP = 2.0      # screenframe.lua M.windowEdgeOverlap
S = 2              # supersample

# (W, H, gap, ox, oy)
GEOMETRIES = {
    "wide": (3440, 1415, 90, 0, 25),
    "hd": (1920, 1055, 60, 0, 25),
    "tight": (1920, 1055, 32, 0, 25),
    "laptop": (1512, 920, 46, 0, 25),
    "uneven": (1920, 1055, (60, 40, 60, 40), 0, 25),
}

# Stands in for the desktop/window area, so any overspill is glaring.
WINDOW_BG = (168, 172, 176, 255)


def col(c):
    if c is None:
        return None
    a = c["alpha"] if c["alpha"] is not None else 1.0
    return (int(round(c["red"] * 255)), int(round(c["green"] * 255)),
            int(round(c["blue"] * 255)), a)


def dash_split(pts, pattern):
    """Split a polyline into the drawn runs of a dash pattern."""
    pat = [max(0.1, float(p)) for p in pattern]
    if not pat:
        return [pts]
    runs, cur = [], [pts[0]]
    idx, left, on = 0, pat[0], True
    for i in range(1, len(pts)):
        ax, ay = pts[i - 1]
        bx, by = pts[i]
        seg = math.hypot(bx - ax, by - ay)
        pos = 0.0
        while seg - pos > left:
            pos += left
            u = pos / seg
            px, py = ax + (bx - ax) * u, ay + (by - ay) * u
            if on:
                cur.append((px, py))
                if len(cur) > 1:
                    runs.append(cur)
                cur = []
            else:
                cur = [(px, py)]
            idx = (idx + 1) % len(pat)
            left = pat[idx]
            on = not on
        left -= (seg - pos)
        if on:
            cur.append((bx, by))
    if on and len(cur) > 1:
        runs.append(cur)
    return runs


def stroke_layer(size, pts, width, closed, cap_round):
    """An opaque white stroke on a transparent layer, for compositing."""
    layer = Image.new("L", size, 0)
    d = ImageDraw.Draw(layer)
    seq = list(pts) + ([pts[0]] if closed else [])
    w = max(1, int(round(width)))
    if len(seq) >= 2:
        d.line(seq, fill=255, width=w, joint="curve")
    if cap_round and w > 2:
        rad = w / 2.0
        for (x, y) in (seq[0], seq[-1]):
            d.ellipse([x - rad, y - rad, x + rad, y + rad], fill=255)
    return layer


def composite(img, layer_l, rgb, alpha, box):
    """Alpha-composite an opaque-mask layer onto img at `box` (x0, y0)."""
    if alpha <= 0:
        return
    x0, y0 = box
    a = np.asarray(layer_l, dtype=np.float32) / 255.0 * alpha
    if a.max() <= 0:
        return
    h, w = a.shape
    region = np.asarray(img.crop((x0, y0, x0 + w, y0 + h)),
                        dtype=np.float32)
    a3 = a[..., None]
    src = np.array(rgb, dtype=np.float32)[None, None, :]
    region[..., :3] = region[..., :3] * (1 - a3) + src * a3
    img.paste(Image.fromarray(region.astype(np.uint8), "RGBA"), (x0, y0))


def radial_blot(img, cx, cy, rad, rgb, stops):
    """A radial gradient disc: `stops` is a list of alphas, evenly spaced."""
    if rad < 0.5:
        return
    x0, y0 = int(math.floor(cx - rad)) - 1, int(math.floor(cy - rad)) - 1
    x1, y1 = int(math.ceil(cx + rad)) + 1, int(math.ceil(cy + rad)) + 1
    W, H = img.size
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(W, x1), min(H, y1)
    if x1 <= x0 or y1 <= y0:
        return
    ys, xs = np.mgrid[y0:y1, x0:x1]
    d = np.hypot(xs - cx, ys - cy) / rad
    a = np.interp(np.clip(d, 0, 1), np.linspace(0, 1, len(stops)), stops)
    a = np.where(d <= 1.0, a, 0.0).astype(np.float32)
    region = np.asarray(img.crop((x0, y0, x1, y1)), dtype=np.float32)
    a3 = a[..., None]
    src = np.array(rgb, dtype=np.float32)[None, None, :]
    region[..., :3] = region[..., :3] * (1 - a3) + src * a3
    img.paste(Image.fromarray(region.astype(np.uint8), "RGBA"), (x0, y0))


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "twombly.png"
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else None
    geo = sys.argv[3] if len(sys.argv) > 3 else "wide"

    W, H, gap, OX, OY = GEOMETRIES[geo]
    gl, gt, gr, gb = gap if isinstance(gap, tuple) else (gap,) * 4
    CW, CH = W, H + OY

    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    theme = L.eval("loadfile")(THEME)()
    if seed is None:
        seed = int(theme["seed"] or 7)
    fn = L.eval("loadfile")(COMP)()
    ctx = L.table_from({
        "W": W, "H": H, "ix": gl, "iy": gt,
        "iw": W - gl - gr, "ih": H - gt - gb,
        "ox": OX, "oy": OY, "seed": seed, "time": 0,
    })
    els = fn(ctx)

    img = Image.new("RGBA", (CW * S, CH * S), WINDOW_BG)

    # The ground strips screenframe.lua lays down, plus the rounded notches.
    f = col(theme["fill"])
    ground = f[:3]
    inx, iny = OX + gl + OVERLAP, OY + gt + OVERLAP
    giw, gih = W - gl - gr - 2 * OVERLAP, H - gt - gb - 2 * OVERLAP
    d = ImageDraw.Draw(img)
    for (x, y, w, h) in [
        (0, 0, CW, iny),
        (0, iny + gih, CW, CH - (iny + gih)),
        (0, iny, inx, gih),
        (inx + giw, iny, CW - (inx + giw), gih),
    ]:
        d.rectangle([x * S, y * S, (x + w) * S, (y + h) * S], fill=ground + (255,))
    for (cx, cy) in [(inx + CORNER, iny + CORNER),
                     (inx + giw - CORNER, iny + CORNER),
                     (inx + CORNER, iny + gih - CORNER),
                     (inx + giw - CORNER, iny + gih - CORNER)]:
        pass  # notches only shave the ground; irrelevant to what we look at

    n = 0
    for _, e in els.items():
        n += 1
        etype = e["type"]
        action = (e["action"] or "fill").lower()

        if etype == "circle":
            c = e["center"]
            rad = float(e["radius"]) * S
            cx, cy = c["x"] * S, c["y"] * S
            grad = e["fillGradient"]
            if grad == "radial" and e["fillGradientColors"] is not None:
                cols = [col(g) for _, g in e["fillGradientColors"].items()]
                rgb = cols[0][:3]
                radial_blot(img, cx, cy, rad, rgb, [c2[3] for c2 in cols])
            else:
                fc = col(e["fillColor"])
                if fc:
                    box = (max(0, int(cx - rad) - 2), max(0, int(cy - rad) - 2))
                    size = (int(rad * 2) + 6, int(rad * 2) + 6)
                    lay = Image.new("L", size, 0)
                    ImageDraw.Draw(lay).ellipse(
                        [cx - rad - box[0], cy - rad - box[1],
                         cx + rad - box[0], cy + rad - box[1]], fill=255)
                    composite(img, lay, fc[:3], fc[3], box)
            continue

        if etype != "segments":
            continue

        pts = [(p["x"] * S, p["y"] * S) for _, p in e["coordinates"].items()]
        if len(pts) < 2:
            continue
        closed = bool(e["closed"])
        sw = float(e["strokeWidth"] or 1) * S

        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        pad = int(sw) + 4
        x0 = max(0, int(min(xs)) - pad)
        y0 = max(0, int(min(ys)) - pad)
        x1 = min(CW * S, int(max(xs)) + pad)
        y1 = min(CH * S, int(max(ys)) + pad)
        if x1 <= x0 or y1 <= y0:
            continue
        size = (x1 - x0, y1 - y0)
        local = [(p[0] - x0, p[1] - y0) for p in pts]

        if "fill" in action:
            fc = col(e["fillColor"])
            if fc:
                lay = Image.new("L", size, 0)
                ImageDraw.Draw(lay).polygon(local, fill=255)
                composite(img, lay, fc[:3], fc[3], (x0, y0))

        if "stroke" in action:
            sc = col(e["strokeColor"])
            if sc:
                dash = e["strokeDashPattern"]
                runs = [local]
                if dash is not None:
                    pat = [float(v) * S for _, v in dash.items()]
                    runs = dash_split(local, pat)
                lay = Image.new("L", size, 0)
                dd = ImageDraw.Draw(lay)
                w = max(1, int(round(sw)))
                for run in runs:
                    seq = list(run) + ([run[0]] if closed else [])
                    if len(seq) >= 2:
                        dd.line(seq, fill=255, width=w, joint="curve")
                    if w > 2:
                        rad = w / 2.0
                        for (x, y) in (seq[0], seq[-1]):
                            dd.ellipse([x - rad, y - rad, x + rad, y + rad], fill=255)
                composite(img, lay, sc[:3], sc[3], (x0, y0))

    img.resize((CW, CH), Image.LANCZOS).convert("RGB").save(out)
    print(f"scheme seed {seed}  geometry {geo}  {n} elements -> {out}")


if __name__ == "__main__":
    main()
