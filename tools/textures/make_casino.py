#!/usr/bin/env python3
"""Draws the Flight Path Casino's card textures into Textures/Casino/ (uncompressed
32-bit TGA, like Textures/Icon.tga). Run from the repo root: python3 tools/textures/make_casino.py
  Suits.tga    256x64  spade, heart, diamond, club (CS.SUITS order), white: tinted in game
  CardBack.tga  64x128 the back of a card
  Felt.tga     256x256 the table's cloth
  Chip.tga      64x64  a casino chip, white: tinted by its value in game
  Glow.tga     128x128 a soft round glow, white: tinted in game
  Rays.tga     256x256 light rays from the middle, white: turned and tinted in game
  Pointer.tga   32x32  a triangle pointing down (the goblin case's marker)
With --png, also writes PNG previews next to them (to look at, not shipped)."""
import math, os, random, struct, sys, zlib

OUT = "Textures/Casino"
SS = 4  # samples per pixel each way (smooth edges)

def tga(path, w, h, px):
    # px[y][x] = (r, g, b, a) floats 0..1, y = 0 at the top; TGA rows go bottom up
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8))
    for y in range(h - 1, -1, -1):
        for x in range(w):
            r, g, b, a = (max(0, min(255, int(round(c * 255)))) for c in px[y][x])
            out += bytes((b, g, r, a))
    open(path, "wb").write(out)

def png(path, w, h, px):
    raw = b"".join(b"\0" + bytes(max(0, min(255, int(round(c * 255)))) for p in row for c in p) for row in px)
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))

def coverage(inside, x0, y0, size):
    """How much of the pixel at (x0, y0) of a size x size cell is inside; u, v in 0..1, v up"""
    n = 0
    for i in range(SS):
        for j in range(SS):
            u = (x0 + (i + 0.5) / SS) / size
            v = 1 - (y0 + (j + 0.5) / SS) / size
            n += inside(u, v)
    return n / (SS * SS)

# --- the suits, each in a 0..1 square ---------------------------------------------
def heart_at(u, v, cx, cy, s, flip=False):
    x = (u - cx) / s
    y = (v - cy) / s
    if flip: y = -y
    return (x * x + y * y - 1) ** 3 - x * x * y ** 3 <= 0

def heart(u, v): return heart_at(u, v, 0.5, 0.47, 0.38)

def tri(u, v, a, b, c):
    def side(p, q, r): return (p[0] - r[0]) * (q[1] - r[1]) - (q[0] - r[0]) * (p[1] - r[1])
    d1, d2, d3 = side((u, v), a, b), side((u, v), b, c), side((u, v), c, a)
    neg, pos = d1 < 0 or d2 < 0 or d3 < 0, d1 > 0 or d2 > 0 or d3 > 0
    return not (neg and pos)

def stem(u, v):
    # a flared foot under a spade or a club
    if v < 0.06 or v > 0.42: return False
    t = (v - 0.06) / 0.36  # 0 at the foot, 1 at the top
    half = 0.05 + 0.15 * (1 - t) ** 2.2
    return abs(u - 0.5) <= half

def spade(u, v): return heart_at(u, v, 0.5, 0.555, 0.335, flip=True) or stem(u, v)

def diamond(u, v): return abs(u - 0.5) / 0.34 + abs(v - 0.5) / 0.46 <= 1

def club(u, v):
    r = 0.175
    for cx, cy in ((0.5, 0.71), (0.29, 0.47), (0.71, 0.47)):
        if (u - cx) ** 2 + (v - cy) ** 2 <= r * r: return True
    if (u - 0.5) ** 2 + (v - 0.52) ** 2 <= 0.12 ** 2: return True
    return stem(u, v)

def suits():
    w, h, cell = 256, 64, 64
    px = [[(1, 1, 1, 0)] * w for _ in range(h)]
    for k, shape in enumerate((spade, heart, diamond, club)):
        for y in range(h):
            for x in range(cell):
                a = coverage(shape, x, y, cell)
                px[y][k * cell + x] = (1, 1, 1, a)
    return w, h, px

# --- the back of a card: deep red, a lattice, a white border ----------------------
def card_back():
    w, h = 64, 128
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            edge = min(x, y, w - 1 - x, h - 1 - y)
            if edge < 3:
                row.append((0.96, 0.94, 0.9, 1)); continue
            if edge < 4:
                row.append((0.55, 0.42, 0.18, 1)); continue
            # a diagonal lattice, lighter where the lines cross
            a = (x + y) % 10
            b = (x - y) % 10
            line = (a < 1.5) + (b < 1.5)
            base = (0.50, 0.07, 0.08)
            k = (0, 0.18, 0.32)[line]
            # a gold diamond in the middle
            if abs(x - w / 2) / 14 + abs(y - h / 2) / 22 <= 1:
                inner = abs(x - w / 2) / 11 + abs(y - h / 2) / 18 <= 1
                row.append((0.78, 0.6, 0.22, 1) if not inner else (0.62, 0.09, 0.1, 1)); continue
            row.append((base[0] + k * 0.9, base[1] + k * 0.45, base[2] + k * 0.4, 1))
        px.append(row)
    return w, h, px

# --- felt: green cloth, a little grain, darker toward the rim ---------------------
def felt():
    random.seed(7)
    w = h = 256
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            dx, dy = (x - w / 2) / (w / 2), (y - h / 2) / (h / 2)
            vign = 1 - 0.35 * min(1, (dx * dx + dy * dy) ** 1.4 / 1.6)
            g = random.uniform(-0.025, 0.025)
            row.append(((0.06 + g) * vign, (0.33 + g * 1.4) * vign, (0.17 + g) * vign, 1))
        px.append(row)
    return w, h, px

# --- a chip: white (tinted in game), stripes round the edge, a ring inside --------
def chip():
    w = h = 64
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            def at(u, v):
                return (u - 0.5) ** 2 + (v - 0.5) ** 2 <= 0.48 ** 2
            a = coverage(at, x, y, w)
            dx, dy = (x + 0.5 - w / 2) / (w / 2), (y + 0.5 - h / 2) / (h / 2)
            r = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)
            shade = 1.0
            if r > 0.72:
                # stripes on the rim
                shade = 1.0 if int((ang + math.pi) / (2 * math.pi) * 16) % 2 == 0 else 0.55
            elif 0.6 < r <= 0.66:
                shade = 0.6
            elif r <= 0.6:
                shade = 0.85 + 0.15 * (1 - r)
            row.append((shade, shade, shade, a))
        px.append(row)
    return w, h, px

# --- light: a soft glow, rays, a pointer ------------------------------------------
def glow():
    w = h = 128
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            r = math.hypot(x + 0.5 - w / 2, y + 0.5 - h / 2) / (w / 2)
            a = max(0.0, 1 - r) ** 2.2
            row.append((1, 1, 1, a))
        px.append(row)
    return w, h, px

def rays():
    w = h = 256
    n = 12
    px = []
    for y in range(h):
        row = []
        for x in range(w):
            dx, dy = x + 0.5 - w / 2, y + 0.5 - h / 2
            r = math.hypot(dx, dy) / (w / 2)
            ang = math.atan2(dy, dx)
            beam = (math.cos(ang * n) + 1) / 2  # n soft beams
            beam = beam ** 3
            fade = max(0.0, 1 - r) ** 1.3 * min(1.0, r * 6)
            row.append((1, 1, 1, beam * fade))
        px.append(row)
    return w, h, px

def pointer():
    w = h = 32
    def inside(u, v): return tri(u, v, (0.1, 0.9), (0.9, 0.9), (0.5, 0.15))
    px = [[(1, 1, 1, coverage(inside, x, y, w)) for x in range(w)] for y in range(h)]
    return w, h, px

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, make in (("Suits", suits), ("CardBack", card_back), ("Felt", felt), ("Chip", chip),
                       ("Glow", glow), ("Rays", rays), ("Pointer", pointer)):
        w, h, px = make()
        tga(os.path.join(OUT, name + ".tga"), w, h, px)
        if "--png" in sys.argv:
            png(os.path.join(sys.argv[sys.argv.index("--png") + 1], name + ".png"), w, h, px)
        print("wrote", name, w, h)
