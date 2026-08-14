#!/usr/bin/env python3
"""Render a screenframe composition.lua to PNG without Hammerspoon."""
import sys, lupa
from PIL import Image, ImageDraw

path, out = sys.argv[1], sys.argv[2]
theme = sys.argv[3] if len(sys.argv) > 3 else None
SEED = int(sys.argv[4]) if len(sys.argv) > 4 else 7
S = 2                      # supersample
W, H, GAP, OX, OY = 1920, 1055, 60, 0, 2
CW, CH = 1920, 1055 + OY   # canvas

L = lupa.LuaRuntime(unpack_returned_tuples=True)
fn = L.execute(open(path).read())
ctx = L.table(W=W, H=H, ix=GAP, iy=GAP, iw=W-2*GAP, ih=H-2*GAP, ox=OX, oy=OY, seed=SEED, time=0)
els = fn(ctx)

bg = (110,110,110,255)     # stands in for the window area
img = Image.new("RGBA", (CW*S, CH*S), bg)
d = ImageDraw.Draw(img, "RGBA")

def col(c):
    if c is None: return None
    return (int(c['red']*255), int(c['green']*255), int(c['blue']*255),
            int((c['alpha'] if c['alpha'] is not None else 1)*255))

# ground strips, mirroring buildFor
if theme:
    t = L.execute(open(theme).read())
    f = col(t['fill'])
    inx, iny = OX+GAP, OY+GAP
    iw, ih = W-2*GAP, H-2*GAP
    for r in [(0,0,CW,iny),(0,iny+ih,CW,CH-(iny+ih)),(0,iny,inx,ih),(inx+iw,iny,CW-(inx+iw),ih)]:
        x,y,w,h = [v*S for v in r]
        d.rectangle([x,y,x+w,y+h], fill=f)

n = 0
for _, e in els.items():
    n += 1
    t_ = e['type']; act = e['action'] or ''
    fill = col(e['fillColor']) if 'fill' in act.lower() else None
    stroke = col(e['strokeColor']) if 'stroke' in act.lower() else None
    sw = max(1, int((e['strokeWidth'] or 1)*S))
    if t_ == 'circle':
        c = e['center']; r = e['radius']*S
        box = [c['x']*S-r, c['y']*S-r, c['x']*S+r, c['y']*S+r]
        if fill: d.ellipse(box, fill=fill)
        if stroke: d.ellipse(box, outline=stroke, width=sw)
    elif t_ == 'segments':
        pts = [(p['x']*S, p['y']*S) for _, p in e['coordinates'].items()]
        if len(pts) < 2: continue
        if fill: d.polygon(pts, fill=fill)
        if stroke:
            d.line(pts + ([pts[0]] if e['closed'] else []), fill=stroke, width=sw, joint="curve")

img.resize((CW, CH), Image.LANCZOS).convert("RGB").save(out)
print(f"{n} elements -> {out}")
