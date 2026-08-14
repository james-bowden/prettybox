#!/usr/bin/env python3
"""Measure how much a tile joint is WORSENED by the two tiles being different.

The engine deals tiles from reshuffled decks, so any ordered pair of variants
can end up adjacent. The pattern is periodic over exactly one tile, so tile i
butted against ANOTHER COPY OF ITSELF is continuous by construction -- that is
the reference. The only thing that can break a seam is the two tiles carrying
different colour, so the number that matters is:

    excess(i, j) = |step(last col of i, first col of j)
                  - step(last col of i, first col of i)|

plus the same thing measured on the local mean colour, which is what the eye
actually picks up on a band that is 60pt tall on screen.
"""
import os, sys
from PIL import Image, ImageStat


def cols(im, x):
    w, h = im.size
    return [im.getpixel((x, y)) for y in range(h)]


def step(a, b):
    return sum(abs(p[i] - q[i]) for p, q in zip(a, b) for i in range(3)) / (3.0 * len(a))


def meancol(im, x0, x1):
    return ImageStat.Stat(im.crop((x0, 0, x1, im.size[1]))).mean[:3]


def dist(a, b):
    return sum(abs(a[i] - b[i]) for i in range(3)) / 3.0


def check_edge(folder, edge, rotate):
    ims = [Image.open(os.path.join(folder, f"{edge}-{k}.png")).convert("RGB")
           for k in range(1, 13)]
    if rotate:
        ims = [im.transpose(Image.ROTATE_90) for im in ims]
    w, h = ims[0].size
    last = [cols(im, w - 1) for im in ims]
    first = [cols(im, 0) for im in ims]
    lmean = [meancol(im, w - 8, w) for im in ims]
    fmean = [meancol(im, 0, 8) for im in ims]
    # In-tile reference for the mean-colour step: the step between the two
    # 8px slabs just inside the tile edge.
    ref = max(dist(meancol(im, w - 16, w - 8), meancol(im, w - 8, w)) for im in ims)

    px_excess = 0.0
    mean_excess = 0.0
    for i in range(12):
        selfstep = step(last[i], first[i])
        selfmean = dist(lmean[i], fmean[i])
        for j in range(12):
            if i == j:
                continue
            px_excess = max(px_excess, abs(step(last[i], first[j]) - selfstep))
            mean_excess = max(mean_excess, abs(dist(lmean[i], fmean[j]) - selfmean))
    return px_excess, mean_excess, ref


def check_corner(folder):
    tl = Image.open(os.path.join(folder, "corner-tl.png")).convert("RGB")
    cw, _ = tl.size
    rc = cols(tl, cw - 1)
    rm = meancol(tl, cw - 8, cw)
    vals, mvals = [], []
    for k in range(1, 13):
        im = Image.open(os.path.join(folder, f"top-{k}.png")).convert("RGB")
        vals.append(step(rc, cols(im, 0)))
        mvals.append(dist(rm, meancol(im, 0, 8)))
    return max(vals) - min(vals), max(mvals)


if __name__ == "__main__":
    root = sys.argv[1]
    bad = 0
    for name in sorted(os.listdir(root)):
        d = os.path.join(root, name)
        if not os.path.isdir(d) or not os.path.exists(os.path.join(d, "top-1.png")):
            continue
        tp, tm, tref = check_edge(d, "top", False)
        lp, lm, lref = check_edge(d, "left", True)
        cs, cm = check_corner(d)
        worst = max(tm, lm)
        flag = ""
        if worst > 6.0 or max(tp, lp) > 12.0:
            flag = "  <-- CHECK"
            bad += 1
        print(f"{name:<24} variant-excess: px {max(tp, lp):5.2f}  "
              f"mean {worst:5.2f}/255   corner spread {cs:5.2f} mean {cm:5.2f}{flag}")
    print(f"\n{bad} folder(s) flagged")
