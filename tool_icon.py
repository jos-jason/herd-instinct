"""Draws the Herd Instinct icon: three simple sheep on grass green."""
from PIL import Image, ImageDraw

S = 4096  # supersample, downsized to 1024
INK = (17, 17, 17)
WOOL = (255, 255, 255)
GRASS = (159, 209, 139)

def sheep(d, cx, cy, u):
    # legs
    for dx in (-0.55, 0.35):
        d.rounded_rectangle([cx+dx*u-0.09*u, cy+0.45*u, cx+dx*u+0.09*u, cy+1.05*u], 0.05*u, fill=INK)
    # wool: cluster of circles
    for ox, oy, r in [(-0.55,0.0,0.5),(0.0,-0.2,0.58),(0.55,0.0,0.5),(-0.25,0.25,0.5),(0.3,0.25,0.5)]:
        d.ellipse([cx+(ox-r)*u, cy+(oy-r)*u, cx+(ox+r)*u, cy+(oy+r)*u], fill=WOOL, outline=INK, width=int(0.045*u))
    # redraw interior to hide inner outlines
    for ox, oy, r in [(-0.55,0.0,0.46),(0.0,-0.2,0.54),(0.55,0.0,0.46),(-0.25,0.25,0.46),(0.3,0.25,0.46)]:
        d.ellipse([cx+(ox-r)*u, cy+(oy-r)*u, cx+(ox+r)*u, cy+(oy+r)*u], fill=WOOL)
    # head (facing right) with eye
    hx, hy = cx+1.0*u, cy+0.05*u
    d.ellipse([hx-0.34*u, hy-0.3*u, hx+0.34*u, hy+0.36*u], fill=INK)
    d.ellipse([hx-0.02*u, hy-0.12*u, hx+0.1*u, hy], fill=WOOL)

def draw(size_frac, bg):
    img = Image.new("RGBA", (S, S), bg)
    d = ImageDraw.Draw(img)
    # (centre x, centre y, unit) in 0..1 coordinates of the safe area
    for fx, fy, u in [(0.30, 0.40, 0.095), (0.50, 0.56, 0.12), (0.22, 0.70, 0.085)]:
        pass
    k = size_frac
    off = (1 - k) / 2
    def P(x, y): return ((off + x * k) * S, (off + y * k) * S)
    for x, y, u in [(0.32, 0.30, 0.10), (0.60, 0.50, 0.11), (0.34, 0.72, 0.12)]:
        cx, cy = P(x, y)
        sheep(d, cx, cy, u * k * S)
    # grass line
    return img.resize((1024, 1024), Image.LANCZOS)

draw(1.0, GRASS + (255,)).convert("RGB").save("assets/icon/icon.png")
draw(0.66, (0, 0, 0, 0)).save("assets/icon/icon_fg.png")
