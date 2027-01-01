"""Build an atlas and a collection of flat-shaded Blender meshes. Dimensions in 1/24 tile."""

import bpy, math, random, re
from math import sin, cos, pi, tau
from mathutils import Matrix, Vector, Euler
from pathlib import Path

root = Path(__file__).resolve().parents[2]
out = root / "game/props"
bpy.ops.wm.read_factory_settings(use_empty=True)
palette = re.search('HEX := "(.*?)"', (root / "game/pixel/palette.gd").read_text()).group(1).split()
rng = random.Random(77)
S = (-1, 1)
N = 512
pixels = [0] * (N * N)
ax = ay = row = 0


def swatch(w, h, draw):
    global ax, ay, row
    if ax + w + 2 > N:
        ax = 0
        ay += row
        row = 0
    assert ay + h + 2 <= N

    def rect(x, y, a, b, c):
        for j in range(max(y, 0), min(h, y + b)):
            for i in range(max(x, 0), min(w, x + a)):
                pixels[(ay + j + 1) * N + ax + i + 1] = c

    draw(rect)
    uv = (ax + 1, ay + 1, w, h)
    ax += w + 2
    row = max(row, h + 2)
    return uv


solids = [swatch(2, 2, lambda p: p(0, 0, 2, 2, c)) for c in range(64)]


def grain(p):
    p(0, 0, 48, 24, 20)
    for y in range(0, 24, 6):
        p(0, y, 48, 5, 21)
        p(0, y, 35, 1, 22)
        for i in range(3):
            x = rng.randrange(40)
            p(x, y + 2, 7, 1, 20)
            p(x + 6, y + 3, 5, 1, 20)


grain = swatch(48, 24, grain)


def stone(p):
    p(0, 0, 24, 18, 1)
    for y in range(0, 18, 6):
        for x in range(-(y % 12), 24, 12):
            p(x, y, 11, 5, rng.choice([2, 6, 6]))
            p(x + 1, y, 9, 1, 7)
            p(x, y + 1, 1, 2, 7)


stone = swatch(24, 18, stone)


def planks(p):
    p(0, 0, 16, 20, 10)
    for x in range(0, 16, 4):
        p(x, 0, 3, 20, 21)
        p(x, 1, 1, 13, 22)
        p(x + 2, rng.randrange(9), 1, 6, 20)


planks = swatch(16, 20, planks)


def tile(ramp):
    def draw(p):
        d, m, c, l = ramp
        p(0, 0, 80, 36, d)
        for j in range(6):
            for i in range(-1, 10):
                x = i * 8 + (j % 2) * 4
                y = j * 6
                p(x, y, 7, 5, m)
                p(x + 1, y + 5, 5, 1, m)
                p(x + 1, y + 1, 6, 3, c)
                p(x + 1, y + 4, 5, 1, c)
                p(x + 1, y + 1, rng.choice([2, 3, 5]), 2, l if rng.random() < 0.7 else c)
                p(x + 2, y + 4, 3, 1, l if rng.random() < 0.24 else c)

    return swatch(80, 36, draw)


roofs = {
    "smithy": (10, 11, 12, 13),
    "clinic": (39, 40, 41, 42),
    "dojo": (44, 45, 46, 47),
    "tailor": (58, 59, 60, 57),
    "garden": (29, 30, 31, 32),
}
tiles = {k: tile(r) for k, r in roofs.items()}


def leafpaint(r):
    def draw(p):
        p(0, 0, 32, 32, r[0])
        for j in range(7):
            for i in range(6):
                x = i * 7 - 5 + rng.randrange(4)
                y = j * 5 - 2 + rng.randrange(3)
                n = max(1, min(3, round(3.4 - math.hypot(x - 9, y - 9) / 7 + rng.uniform(-0.5, 0.5))))
                p(x + 1, y, 5, 2, r[n])
                p(x, y + 2, 7, 2, r[n])
                p(x + 2, y + 4, 3, 2, r[n])
                if rng.random() < 0.65:
                    p(x + 1, y + 1, 3, 2, r[n + 1])

    return swatch(32, 32, draw)


leaves = [leafpaint(r) for r in [(29, 30, 31, 32, 33), (35, 29, 30, 31, 32), (54, 55, 56, 57, 63)]]
roofs["tavern"] = (49, 50, 51, 52)
tiles["tavern"] = tile(roofs["tavern"])
atlas = bpy.data.images.new("Enamel", width=N, height=N, alpha=False)

rgb = [tuple(i / 255 for i in bytes.fromhex(h)) + (1.0,) for h in palette]
atlas.pixels.foreach_set([v for y in reversed(range(N)) for x in range(N) for v in rgb[pixels[y * N + x]]])
atlas.pack()
mat = bpy.data.materials.new("Enamel")
if not mat.use_nodes:
    mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
node.image = atlas
node.interpolation = "Closest"
mat.node_tree.links.new(node.outputs[0], mat.node_tree.nodes.get("Principled BSDF").inputs[0])
verts = []
faces = []
maps = []
tr = Matrix.Identity(4)


def at(x=0, y=0, z=0, rx=0, ry=0, rz=0, size=1):
    global tr
    tr = (
        Matrix.Translation((x, y, z))
        @ Euler((rx, ry, rz), "XYZ").to_matrix().to_4x4()
        @ Matrix.Scale(size, 4)
    )


def flush():
    if not verts:
        return
    if name.startswith("gate"):
        assert max(v[2] for v in verts) <= 1.25, "Portcullis would protrude when open"
    m = bpy.data.meshes.new(name)
    m.from_pydata(verts, [], faces)
    m.update()
    uv = m.uv_layers.new()
    for loop, v in zip(uv.data, maps):
        loop.uv = v
    m.materials.append(mat)
    o = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(o)
    verts.clear()
    faces.clear()
    maps.clear()


def part(id="body"):
    global name
    flush()
    at()
    name = kind + "__" + id


def start(k):
    global kind
    kind = k
    part()


def face(c, vs, uv=None):
    if uv is None:
        uv = [(0, 0), (1, 0), (1, 1), (0, 1)] if len(vs) == 4 else [(0.5, 0.5)] * len(vs)
    a, b, w, h = solids[c] if isinstance(c, int) else c
    faces.append(list(range(len(verts), len(verts) + len(vs))))
    for v, (u, t) in zip(vs, uv):
        x, y, z = tr @ Vector(v)
        verts.append((x / 24, -z / 24, y / 24))
        maps.append(((a + 0.03 + u * (w - 0.06)) / N, 1 - (b + 0.03 + t * (h - 0.06)) / N))


def box(c, x, y, z, w, h, d, top=None, front=None):
    a, b = x - w / 2, x + w / 2
    l, u = y - h / 2, y + h / 2
    p, q = z - d / 2, z + d / 2
    v = [(a, u, p), (b, u, p), (b, u, q), (a, u, q), (a, l, p), (b, l, p), (b, l, q), (a, l, q)]
    for col, ids in [
        (top if top != None else c, [3, 2, 1, 0]),
        (front if front != None else c, [2, 3, 7, 6]),
        (c, [0, 1, 5, 4]),
        (c, [1, 2, 6, 5]),
        (c, [3, 0, 4, 7]),
        (c, [4, 5, 6, 7]),
    ]:
        face(
            col,
            [v[i] for i in ids],
            [(0, 1), (1, 1), (1, 0), (0, 0)]
            if ids[0] == 3 and ids[1] == 2
            else [(1, 0), (0, 0), (0, 1), (1, 1)],
        )


def turn(x, y, z, profile, n=10, depth=1):
    # Bands specified as height, radius, colour of the surface leading into that ring.
    prev = None
    for h, r, c in profile:
        ring = [
            (x + r * sin((i + 0.5) * tau / n), y + h, z + r * depth * cos((i + 0.5) * tau / n))
            for i in range(n)
        ]
        if prev is None:
            face(c, ring[::-1])
        else:
            for i in range(n):
                j = (i + 1) % n
                face(c[i % len(c)] if isinstance(c, list) else c, [prev[i], prev[j], ring[j], ring[i]])
        prev = ring
    face(c if not isinstance(c, list) else c[0], ring)


def disc(c, x, y, z, r, h, n=10, top=None):
    turn(
        x,
        y - h / 2,
        z,
        [(0, r, c), (h, r, c), (h, r * 0.98, top)] if top != None else [(0, r, c), (h, r, c)],
        n,
    )


def jewel(c, x, y, z, r, h):
    turn(x, y, z, [(-h * 0.5, r * 0.22, c), (-h * 0.08, r, c), (h * 0.19, r, c), (h * 0.5, r * 0.32, c)], 6)


def poly(c, pts, z, d, side=None):
    # front-facing relief, points drawn counterclockwise in XY
    if sum(a * v - b * u for (a, b), (u, v) in zip(pts, pts[1:] + pts[:1])) < 0:
        pts = pts[::-1]
    a = [(x, y, z + d / 2) for x, y in pts]
    b = [(x, y, z - d / 2) for x, y in pts]
    face(c, a)
    face(c, b[::-1])
    for i in range(len(a)):
        face(side if side != None else c, [b[i - 1], b[i], a[i], a[i - 1]])


def clump(x, y, z, r, k, seed):
    rand = random.Random(seed)
    prev = None
    n = 20
    radii = [rand.uniform(0.85, 1.12) if i % 2 == 0 else rand.uniform(0.73, 0.9) for i in range(n)]
    for j, (w, h) in enumerate(((0.68, -0.34), (1, 0), (0.76, 0.39), (0.33, 0.65))):
        ring = []
        uv = []
        for i in range(n):
            a = tau * i / n
            u = sin(a) * w * radii[i]
            v = cos(a) * w * radii[i]
            ring.append((x + u * r, y + (h + rand.uniform(-0.09, 0.09)) * r, z + v * r))
            uv.append((0.5 + u * 0.28, 0.5 + v * 0.28))
        if prev:
            for i in range(n):
                face(
                    [29, 35, 54][k] if j == 1 else leaves[k],
                    [prev[i - 1], prev[i], ring[i], ring[i - 1]],
                    [old[i - 1], old[i], uv[i], uv[i - 1]],
                )
        else:
            face([29, 35, 54][k], ring[::-1])
        prev = ring
        old = uv
    face(leaves[k], ring, uv)


def tree(k):
    turn(0, 0, 0, [(0, 8, 10), (5, 5, 20), (28, 4, [20, 21, 10, 20, 21])], 8)
    for i in range(5):
        at(0, 0, 0, ry=i * tau / 5)
        box(20, 0, 2, 6, 4, 4, 7, 21)
        box(21, 0, 13, 4, 2, 13, 1)
    at()
    if k == 1:
        for j in range(3):
            y = 24 + 13 * j
            r = 22 - j * 4
            for i in range(9):
                at(0, y, 0, ry=tau * i / 9 + j)
                a = [(-r * 0.44, 2, r * 0.48), (0, -4, r), (r * 0.44, 2, r * 0.48), (0, 20, 0)]
                face(leaves[1], a, [(0.38, 0.4), (0.5, 0.64), (0.62, 0.4), (0.5, 0.27)])
                face(35, a[::-1])
            at()
            turn(0, y, 0, [(-2, r * 0.78, 35), (6, r * 0.45, 29), (14, 1, 31)], 9)
    else:
        for i in range(8):
            a = i * tau / 8
            clump(sin(a) * 14, 31 + 3 * cos(a * 3), cos(a) * 12, 12 + (i % 3), k, i)
        for i in range(5):
            a = i * tau / 5 + 0.4
            clump(sin(a) * 9, 41, cos(a) * 9, 12, k, i + 10)
        clump(-2, 48, -1, 13, k, 33)
        if k == 2:
            for i in range(12):
                a = i * tau / 12
                radius = 19 if i % 2 else 11
                x = sin(a) * radius
                z = cos(a) * radius
                y = 39 if i % 2 else 49
                box(57, x, y, z, 6, 2, 3, 63)
                box(57, x, y, z, 3, 2, 6, 63)
                box(23, x, y + 1, z, 2, 2, 2, 28)
        if k == 0:
            for a in (0.4, 2, 3, 4.5, 5.5):
                x = sin(a) * 21
                z = cos(a) * 20
                jewel(12, x, 34, z, 3, 6)
                box(62, x - 1, 36, z, 2, 2, 2)


for i, k in enumerate(["tree", "pine", "blossom"]):
    start(k)
    tree(i)
start("bush")
for i in range(4):
    clump(6 * sin(i * 1.57), 6 + i, 5 * cos(i * 1.57), 8, 0, i)
for x in (-6, 2, 6):
    jewel(60, x, 12, x % 5, 2, 4)


def fence(x, z, w):
    for s in S:
        box(20, x + s * (w / 2 - 2), 7, z, 4, 14, 4, 23, planks)
        box(21, x, 7 + s * 3, z + 1, w, 3, 3, 22, grain)


def badge(k, x, y, z, scale=1):
    at(x, y, z, rx=-0.94, size=scale)
    for i, (r, c) in enumerate([(12, 10), (11, 18), (9, 0)]):
        pts = [(sin(a * tau / 12) * r, cos(a * tau / 12) * r) for a in range(12)]
        poly(c, pts, i, 1.2)
    if k == "tavern":
        poly(23, [(-7, -4), (-5, 1), (-1, 2), (5, 8), (7, 6), (1, 0), (1, -4), (-3, -7)], 3, 2)
        box(10, -3, -2, 5, 3, 3, 2)
        box(22, 5, 6, 4, 4, 4, 2)
    elif k == "clinic":
        box(15, 0, 0, 3, 13, 5, 2)
        box(15, 0, 0, 3, 5, 13, 2)
        box(62, -1, 4, 4, 2, 4, 1)
    elif k == "smithy":
        poly(22, [(-6, -5), (-4, -7), (4, 4), (2, 6)], 3, 2)
        poly(7, [(-5, 4), (-2, 7), (7, 1), (4, -3)], 4, 2)
        poly(8, [(-5, 4), (-2, 7), (0, 5), (-3, 2)], 5, 1)
    elif k == "garden":
        poly(31, [(-6, 2), (-3, 4), (4, 4), (6, 1), (3, -5), (-3, -5)], 3, 2)
        box(33, -3, 1, 4, 3, 3, 1)
        box(22, 0, 5, 3, 2, 4, 2)
        box(32, 3, 6, 3, 4, 2, 2)
    else:
        for s in S:
            poly(8, [(s * 6, 6), (s * 3, 5), (-s * 4, -4), (-s * 2, -4), (s * 6, 3)], 3, 2)
            if k == "tailor":
                box(60, s * 3.5, -4, 4, 5, 6, 2)
                box(0, s * 3.5, -4, 5, 2, 3, 1)
            else:
                poly(18, [(s * 1, -5), (s * 3, -6), (s * 6, -2), (s * 5, 0)], 4, 2)
                box(21, s * 5, -5, 3, 2, 3, 2)
    at()


def roof(k, x, y, w, d, h):
    dark, mid, bright, lit = roofs[k]
    for s in S:
        at(x, y, 0, rx=s * math.atan2(h, d))
        run = math.hypot(d, h)
        box(dark, 0, 0, s * run / 2, w, 4, run)
        span = (w - 6) / 80
        v = run / 36
        face(
            tiles[k],
            [
                (-(w - 6) / 2, 2.04, s * run),
                ((w - 6) / 2, 2.04, s * run),
                ((w - 6) / 2, 2.04, 0),
                (-(w - 6) / 2, 2.04, 0),
            ][::s],
            [(0, v), (span, v), (span, 0), (0, 0)][::s],
        )
        for t in S:
            box(mid, t * (w / 2 - 1.5), 1, s * run / 2, 3, 5, run + 2, lit)
        box(mid, 0, 1, s * run, w, 3, 2, bright)
    at()
    box(mid, x, y + 2, 0, w + 1, 5, 5, lit)
    for s in S:
        box(20, x + s * (w / 2 - 2), y + 2, 0, 4, 6, 6, 23)


def lantern(x, y, z, r):
    turn(
        x,
        y,
        z,
        [
            (-r, r * 0.66, 10),
            (-r * 0.8, r, 18),
            (r * 0.7, r, 28),
            (r, r * 0.85, 17),
            (r * 1.1, r * 1.2, 1),
            (r * 1.9, r * 0.34, 45),
        ],
        6,
    )
    box(9, x - r * 0.35, y, z + r * 0.87, r * 0.46, r * 1.24, 1)


def chimney(x, y, z):
    box(stone, x, y - 8, z, 10, 20, 10)
    box(2, x, y + 2, z, 13, 4, 13, 7)
    box(0, x, y + 4, z, 8, 1, 8)


def building(k, lv):
    start(k + str(lv))
    dark, mid, c, lit = roofs[k]
    if not lv:
        for s in S:
            fence(0, s * 18, 65)
            box(20, s * 30, 5, 0, 2, 2, 35, 22)
            for j in range(3):
                box(grain, s * 19, 2 + j * 4, 5, 15, 4, 14)
            for a in S:
                box(23, s * 19 + a * 5, 12, 5, 2, 1, 14)
        for j in range(4):
            box(stone, j * 9 - 14, 3, -9, 9, 6, 8, 7)
        box(20, 0, 12, 0, 5, 24, 4)
        at(0, 21, 0, -0.94)
        box(dark, 0, 0, 0, 29, 19, 4, None, grain)
        badge(k, 0, 23, 2, 0.89)
        return
    garden = k == "garden"
    x = -16 if garden else 0
    w = ([0, 23, 27, 32] if garden else [0, 42, 55, 66])[lv]
    d = 13 + lv * 2
    h = 22 + lv * 5
    ridge = h + 11 + lv
    box(2, x, 3, 0, w + 2, 6, 2 * d, 6, stone)
    box(3 if k == "smithy" else 63, x, h / 2 + 2, 0, w, h - 4, d * 2, None, stone if k == "smithy" else 63)
    for s in S:
        for a in S:
            box(20, x + s * (w / 2 - 2), h / 2, a * d, 4, h, 4, 22, planks)
        box(10, x + 8 * s, 13, d + 1, 3, 24, 4)
    box(10, x, 12, d + 1, 16, 21, 3, None, planks)
    box(18, x + 4, 11, d + 3, 3, 4, 2)
    for i in range(lv):
        box(20, x, 1 + i * 2, d + 6 - i * 2, 23 - i * 2, 3, 7, grain)
    box(10, x, h - 2, d + 1, w + 2, 5, 4, None, grain)
    if not garden:
        for s in S:
            a = x + s * w * 0.32
            box(10, a, 16, d + 1, 11, 18, 3)
            box(23, a, 16, d + 3, 8, 13, 2)
            box(28, a, 19, d + 4, 8, 7, 1)
            box(20, a, 16, d + 5, 2, 14, 2)
            box(20, a, 16, d + 5, 9, 2, 2)
            if lv >= 2:
                box(20, a, 6, d + 5, 14, 5, 6, 29, grain)
                for i in (-1, 0, 1):
                    box(30, a + i * 4, 9, d + 6, 4, 4, 4, 32)
                    jewel([60, 28, 12][i], a + i * 4, 12, d + 7, 2, 4)
            if lv == 3:
                box(20, a, 29, d + 2, 15, 4, 5, 22)
                lantern(x + s * (w / 2 - 2), 21, d + 5, 3)
    roof(k, x, ridge, w + 8, d + 2, 11 + lv)
    if k == "tavern":
        for side in [-1] if lv == 1 else S:
            turn(
                side * (w / 2 - 1),
                0,
                d + 6,
                [(0, 5, 10), (3, 6, 45), (9, 6, [20, 21]), (11, 6, 45), (12, 5, 23), (12, 4, 21)],
                10,
            )
        if lv >= 2:
            chimney(-w * 0.32, ridge + 9, -6)
            for i in range(lv): jewel(7 if i==0 else 8,-w*.32-i*2,ridge+16+i*5,-6-i*2,3+i,7)
        if lv == 3:
            for j in range(3):
                lantern(17 + j * 7, ridge + 7 - j % 2 * 3, 8, 3)
            box(20, 24, ridge + 13, 8, 23, 2, 3, 23)
    elif k == "smithy":
        chimney(-w * 0.31, ridge + 7, -6)
        if lv >= 2:
            box(1, w * 0.32, 9, d + 7, 8, 14, 8, 6)
            box(1, w * 0.32, 16, d + 7, 14, 5, 8, 7)
        if lv == 3:
            for a in (16, 26):
                box(1, a, ridge, -5, 7, 16, 8, 6)
                box(2, a, ridge + 7, -5, 9, 4, 10, 7)
                box(16, a, ridge + 10, -5, 6, 2, 6, 18)
        for i in range(lv + 1):
            jewel(7 if i == 0 else 8, -w * 0.31 + i * 3, ridge + 15 + i * 5, -6 - i * 2, 3 + i * 0.5, 7)
    elif k in ("clinic", "tailor"):
        n = 7 + lv * 2
        for i in range(n):
            at(x + (i - n / 2 + 0.5) * w / n, h + 1, d + 4, 0.25)
            col = c if i % 2 == 0 else 8
            box(col, 0, 0, 0, w / n + 0.05, 3, 10, lit if i % 2 == 0 else 9)
            box(col, 0, -1, 4, w / n - 0.3, 4, 3)
        at()
        if lv >= 2:
            for s in S:
                a = s * (w / 2 - 9)
                if lv == 3:
                    turn(a, ridge, -6, [(0, 7, 63), (9, 7, 63), (10, 9, mid), (19, 2, [mid, c, c, lit])], 8)
                    jewel(18, a, ridge + 20, -6, 2.5, 5)
                else:
                    box(20, a, ridge + 10, -9, 2, 22, 2)
                    poly(lit, [(a, ridge + 21), (a + 10, ridge + 19), (a, ridge + 12)], -9, 2)
    elif k == "dojo":
        for s in S:
            for a in S:
                at(s * (w / 2 + 2), h + 3, a * (d + 2), rz=s * 0.55)
                box(44, 0, 0, 0, 11, 5, 6, 46)
                box(18, s * 4, 1, 0, 3, 6, 7)
            at()
            box(14, s * (w / 2 - 1), h / 2 + 2, d + 4, 6, h - 6, 2)
            box(18, s * (w / 2 - 1), 11, d + 6, 6, 3, 2)
        if lv >= 2:
            roof(k, 0, ridge + 13, w * 0.72, 12, 7)
        if lv == 3:
            for s in S:
                jewel(18, s * 21, ridge + 18, 0, 4, 10)
    elif garden:
        box(10, 22, 1, 0, 30, 2, 36, 20)
        for s in S:
            fence(22, s * 18, 31)
        for j in range(lv):
            for a in S:
                b = 11 + j * 10
                clump(b, 5, a * 8, 7, 0, j)
                jewel(1, b, 10, a * 8, 5, 10)
                box(18, b, 15, a * 8, 3, 3, 3)
        if lv >= 2:
            for a in (7, 36):
                box(20, a, 16, -18, 3, 32, 3, 23)
            box(21, 21, 32, -18, 32, 3, 3, 23)
            for j in range(5):
                b = 9 + j * 6
                poly([12, 18, 8][j % 3], [(b - 3, 31), (b + 3, 31), (b, 20)], -17, 2)
        if lv == 3:
            for a in (-1, 1):
                clump(-16 + 8 * a, ridge + 2, -4, 8, 0, a)
    if lv == 3 and k == "tailor":
        at(0, ridge + 21, -6, -0.95)
        for s in S:
            poly(60, [(0, 0), (s * 9, 6), (s * 11, 3), (s * 10, -5)], 0, 4, 59)
            poly(57, [(s * 4, 0), (s * 9, 3), (s * 9, 0)], 3, 2)
        jewel(18, 0, 0, 3, 4, 8)
        at()
    if lv == 3 and not garden:
        # A projecting dormer raises the sign above the main roof.
        box(20, x, ridge + 3, -1, 24, 12, 15, None, grain)
        roof(k, x, ridge + 12, 30, 10, 6)
    # Pull the medallion forward along the sight line to clear the second roof.
    offset = 10 if k == "dojo" and lv > 1 else 0
    badge(k, x, ridge + (5 if lv == 3 and not garden else 0) + offset, 12 + offset * .7, 0.84 + lv * 0.07)


for k in roofs:
    for level in range(4):
        building(k, level)


def sprig(r=1):
    for i in range(7):
        at(0, 2, 0, ry=i * tau / 7, size=r)
        for s in S:
            pts = [(0, 0, 0), (s * 4, 4, 6), (0, 6, 12), (0, 9, 6)]
            face(32 if s == 1 else 30, pts[::-s])
            face(29, pts[::s])
    at()


start("pot")
turn(
    0,
    0,
    0,
    [
        (0, 5, 10),
        (3, 7, 20),
        (6, 8.5, 21),
        (7, 8.6, 23),
        (10, 8.4, 39),
        (13, 5, 22),
        (14, 5, 10),
        (14, 7, 20),
        (16, 7, 21),
        (16, 5, 23),
        (15, 4, 10),
        (14, 4, 0),
    ],
    12,
)
for s in S:
    box(20, s * 8, 10, 0, 4, 5, 5, 22)
    box(10, s * 8, 13, 0, 2, 1, 2)
box(63, -4, 12, 5, 2, 2, 2)
for i in range(6):
    at(ry=i * tau / 6)
    box(23, 0, 9, 8, 3, 4, 1, 28)
at()
part("eyes")
for s in S:
    box(43, s * 3, 12, 7, 2.5, 5, 2)


def bomb():
    turn(
        0,
        0,
        0,
        [(0, 3, 0), (3, 7, 0), (6, 8, 1), (8, 8, 14), (12, 7, 44), (15, 4, 45), (15, 3, 1), (18, 3, 17)],
        10,
    )
    box(7, -3, 14, 3, 3, 2, 3)
    box(8, -5, 13, 2, 2, 2, 2)
    box(23, 0, 20, 0, 2, 5, 2)
    box(28, 2, 22, 0, 5, 2, 2)
    box(12, 5, 22, 0, 2, 3, 3)


start("bomb")
bomb()
part("spark")
box(28, 5, 23, 0, 3, 8, 3)
box(18, 5, 23, 0, 8, 3, 3)
box(9, 5, 23, 0, 3, 4, 5)
start("plant")
sprig(1.05)
disc(29, 0, 3, 0, 5, 5, 8, 32)
part("fruit")
at(0, 5, 0, size=0.82)
bomb()


def lock(x, y, z, s=1):
    at(x, y, z, -0.89, size=s)
    for i, (r, c) in enumerate([(7, 10), (6, 18), (5, 23)]):
        poly(
            c,
            [
                (-r, -r + 2),
                (-r + 2, -r),
                (r - 2, -r),
                (r, -r + 2),
                (r, r - 2),
                (r - 2, r),
                (-r + 2, r),
                (-r, r - 2),
            ],
            i,
            1.1,
        )
    box(0, 0, 1, 3, 5, 4, 2)
    box(0, 0, -2, 3, 2, 4, 2)
    box(28, -3, 4, 3, 4, 2, 1)
    at()


for gold in (False, True):
    start("chest_gold" if gold else "chest")
    wood = 17 if gold else grain
    band = 28 if gold else 23
    box(10, 0, 5, 0, 23, 10, 16, 0, wood)
    for s in S:
        box(20 if gold else 1, s * 8, 6, 0, 4, 12, 17, band, band)
        jewel(43, s * 4, 11, 0, 3, 6)
    box(10, 0, 2, 8, 22, 3, 2)
    part("lid")
    for x, w, c in [(0, 23, wood), (-8, 4, band), (8, 4, band)]:
        prev = None
        for i in range(7):
            a = pi * i / 6
            y = sin(a) * (8 if x else 7)
            z = 8 - cos(a) * (9 if x else 8)
            if prev:
                p, q = prev
                face(c, [(x - w / 2, p, q), (x - w / 2, y, z), (x + w / 2, y, z), (x + w / 2, p, q)])
                for s in S:
                    face(c, [(x + s * w / 2, 0, 8), (x + s * w / 2, p, q), (x + s * w / 2, y, z)][::s])
            prev = (y, z)
    box(10, 0, 0, 8, 23, 2, 17, 20)
    for i in (4, 9, 14):
        box(20, 0, -1, i, 18, 1, 4)
    for s in S:
        box(21, s * 8, -1, 8, 3, 2, 16)
        for j in (3, 13):
            box(band, s * 8, -2, j, 2, 1, 2)
    lock(0, 2, 16, 0.65)
    if gold:
        jewel(18, 0, 8, 7, 4, 7)


def fire(c, m, l):
    # Bent flame with a separate fork, tilted toward the orthographic camera.
    at(0, 9, 0, -0.81)
    poly(
        c, [(-6, -4), (-7, 3), (-3, 0), (-4, 7), (1, 13), (1, 7), (6, 2), (7, -4), (3, -8), (-3, -8)], 0, 5
    )
    poly(m, [(-5, -3), (-1, 6), (1, 1), (4, 3), (5, -3), (1, -7), (-3, -6)], 3, 2)
    poly(l, [(-2, -5), (0, 1), (3, -4), (1, -7)], 5, 2)
    jewel(m, -7, 10, 0, 1.8, 4)
    jewel(l, 6, 13, 1, 1.6, 4)


for k, r in [("altar", 12), ("pedestal", 10), ("brazier", 9)]:
    start(k)
    turn(
        0,
        0,
        0,
        [
            (0, r, 1),
            (3, r, 45),
            (5, r - 2, 7),
            (6, r - 3, 1),
            (10, r - 3, 2),
            (12, r, 20 if k == "brazier" else 6),
            (14, r, 23 if k == "brazier" else 7),
            (15, r - 2, 18 if k == "brazier" else 8),
            (15, r - 3, 1),
        ],
        8,
    )
    for s in S:
        if k == "altar":
            at(10 * s, 14, 0, rz=-s * 0.24)
            turn(0, 0, 0, [(0, 3, 39), (7, 3, 40), (13, 0.5, 42)], 5)
            jewel(43, 0, 16, 0, 2, 4)
        else:
            box(18, s * (r - 2), 13, 0, 3, 5, 5, 28)
    at()
    box(18, 0, 8, r - 2, 4, 5, 2)
    part("flame")
    if k == "pedestal":
        turn(0, 0, 0, [(0, 7, 18), (2, 7, 18), (2, 5, 28), (1, 5, 1)], 8)
        jewel(18, 0, 3, 0, 3, 6)
    elif k == "altar":
        fire(40, 42, 43)
    else:
        fire(12, 17, 28)
for side in (False, True):
    suffix = "_side" if side else ""
    length = 3 * 1.2208 * 24 if side else 48
    start("doorframe" + suffix)
    for s in S:
        at(0, 0, s * (length / 2 + 5)) if side else at(s * (length / 2 + 5), 0, 0)
        box(1, 0, 3, 0, 14, 6, 14, 6)
        for i in range(3):
            box(2, 0, 10 + i * 6, 0, 11, 5.8, 11, 6, stone)
        box(1, 0, 27, 0, 15, 4, 15, 7)
        box(6, 0, 30, 0, 11, 3, 11, 7)
        box(45, 0, 32, 0, 7, 1, 7, 2)
        box(23, 0, 33, 0, 4, 1, 4)
    for boss in (False, True):
        start(("gate_boss" if boss else "gate") + suffix)
        at(ry=pi / 2 if side else 0)
        n = 9 if side else 5
        box(0, 0, 13, 0, length, 5, 5, 2, 14 if boss else 45)
        for i in range(n):
            a = (i - (n - 1) / 2) * (length - 6) / (n - 1)
            box(44, a, 10, 0, 4, 20, 4, 7, 2 if boss else 6)
            box(14 if boss else 1, a, 18, 0, 6, 4, 6, 18 if boss else 7)
            turn(
                a,
                20,
                0,
                [(0, 4, 14 if boss else 6), (3 if boss and abs(a) < 11 else 8, 0.45, 18 if boss else 7)],
                4,
            )
            box(23 if boss else 8, a, 13, 3, 2, 2, 2)
        if boss:
            lock(0, 20, 9, 1.3)
for gong in (False, True):
    start("gong" if gong else "plate")
    r = 9 if gong else 15
    if gong:
        for s in S:
            box(20, s * 10, 12, 0, 3, 24, 4, 23, planks)
            box(10, s * 10, 2, 0, 6, 4, 9, 21)
        box(10, 0, 25, 0, 28, 4, 5, 22, grain)
        at(0, 13, 2, 1.124)
    turn(
        0,
        0,
        0,
        [
            (0, r, 1),
            (2, r, 20 if gong else 45),
            (4, r - 1, 18 if gong else 7),
            (4, r - 3, 1),
            (4, r - 4, 21 if gong else 2),
        ],
        12,
    )
    if gong:
        disc(17, 0, 5, 0, 4, 3, 8, 28)
    else:
        at(ry=pi / 4)
        box(7, 0, 4, 0, 10, 2, 10, 8)
        box(45, 0, 5, 0, 5, 1, 5)
    part("timer")
    turn(0, 0, 0, [(0, r - 3, 40), (1, r - 3, 42), (1, r - 5, 28), (1.1, r - 6, 42)], 12)
start("dummy")
disc(10, 0, 2, 0, 7, 4, 8, 21)
box(20, 0, 13, 0, 4, 23, 4)
part("straw")
box(20, 0, 15, 0, 24, 4, 4, grain)
turn(0, 0, 0, [(7, 5, 20), (10, 7, 22), (18, 7, 23), (20, 5, 21), (22, 6, 23), (27, 6, 23), (30, 4, 22)], 8)
for s in S:
    box(23, s * 10, 15, 0, 5, 6, 6, 33)
    box(14, s * 9, 15, 0, 2, 7, 7)
    box(0, s * 2.5, 25, 5, 2, 3, 2)
disc(14, 0, 28, 0, 6.5, 2, 8, 15)
at(0, 16, 6, 0.78)
for i, c in enumerate([14, 8, 15]):
    disc(c, 0, i * 1.4, 0, 6.5 - i * 2, 1.5)
start("chicken")
turn(0, 0, 0, [(3, 4, 23), (6, 6, 8), (10, 6, 9), (13, 4, 9)], 8, 1.22)
turn(0, 0, 4, [(10, 4, 8), (14, 5, 9), (18, 4, 9)], 8)
for s in S:
    box(17, 2 * s, 2, 2, 3, 3, 5, 18)
    box(0, s * 3, 16, 7.5, 2, 4, 2)
box(15, 0, 13, 8, 3, 5, 3)
box(17, 0, 15, 9, 4, 2, 4, 18)
for i in range(3):
    box(14, 0, 19 + i % 2, 6 - i * 2.8, 3, 4, 3, 15)
at(0, 11, -6, -0.58)
box(8, 0, 0, 0, 6, 9, 4, 9)
for s in S:
    part("wing" + str(s))
    turn(2 * s, 0, 0, [(-4, 1, 7), (-1, 3, 8), (3, 3, 9), (4, 1, 9)], 6, 1.5)
start("stairs")
for i in range(5):
    box(1, 0, 1 + i, 13 - i * 5, 27, 2, 5, [8, 7, 6, 2, 1][i])
for s in S:
    box(2, s * 13, 13, -10, 6, 26, 9, 6, stone)
    box(45, s * 13, 25, -10, 8, 5, 11, 7)
    jewel(42, s * 13, 31, -10, 3, 9)
box(45, 0, 28, -10, 24, 6, 10, 7, stone)
for s in S:
    box(17, s * 8, 28, -10, 3, 7, 11, 23)
jewel(18, 0, 31, -7, 5, 10)
jewel(43, 0, 32, -5, 3, 7)
part("portal")
box(39, 0, 15, -10, 20, 21, 3)
for i in range(3):
    box([40, 41, 42][i], 0, 10 + i * 5, -7, 19, 5, 2)
at(0, 12, 3, -0.96)
for y in (0, 6):
    poly(28, [(-6, y - 2), (-6, y + 1), (0, y + 5), (6, y + 1), (6, y - 2), (0, y + 2)], 0, 2)
start("fountain")
turn(0, 0, 0, [(0, 24, 1), (5, 24, 6), (7, 23, 7), (7, 19, 8), (5, 18, 45), (5, 17, 40)], 16)
for i in range(12):
    at(0, 0, 0, ry=tau * i / 12)
    box(6, 0, 7, 21, 10, 3, 5, 8 if i % 3 else 7)
    box(42, 0, 6, 14, 6, 1, 2)
at()
turn(0, 0, 0, [(4, 9, 45), (9, 6, 7), (20, 5, 6), (23, 13, 45), (26, 13, 7), (27, 11, 8), (26, 10, 41)], 12)
for i in range(6):
    at(0, 0, 0, ry=tau * i / 6)
    box(42, 0, 16, 13, 3, 22, 3, 43)
    box(43, 0, 27, 11, 3, 1, 5)
    box(43, 0, 7, 13, 5, 2, 4)
part("jet")
turn(0, 0, 0, [(0, 6, 42), (3, 3, 43), (10, 2, 42), (12, 1, 43)], 8)
jewel(43, 0, 16, 0, 2.5, 6)
start("fence")
fence(0, 0, 24)
start("lamp")
turn(
    0,
    0,
    0,
    [(0, 5, 1), (3, 5, 45), (4, 3, 7), (10, 3, 20), (12, 2, 23), (28, 2, 20), (29, 5, 1), (31, 6, 18)],
    8,
)
for s in S:
    box(1, s * 5, 35, 0, 2, 14, 3)
turn(0, 0, 0, [(41, 7, 1), (43, 7, 45), (48, 2, [44, 45, 46, 45]), (49, 2, 18)], 8)
jewel(23, 0, 50, 0, 2, 5)
part("light")
disc(23, 0, 36, 0, 5, 11, 8, 28)
box(28, 0, 36, 4, 6, 10, 2)
start("flower")
sprig(0.69)
box(29, 0, 5, 0, 2, 9, 2)
for i in range(5):
    disc(60, 4.5 * sin(tau * i / 5), 9, 4.5 * cos(tau * i / 5), 2.5, 3, 6, 57)
disc(18, 0, 11, 0, 2.7, 3, 6, 28)
for k in ("mushroom", "glowcap"):
    start(k)
    if k == "glowcap":
        part("cap")
    for s in S:
        at(4 * s, 0, s * -2, rz=-s * 0.13, size=1 if s == 1 else 0.76)
        turn(
            0,
            0,
            0,
            [
                (0, 3, 4),
                (7, 2, 63),
                (7, 6, 8),
                (9, 6, 40 if k == "glowcap" else 14),
                (13, 4, 41 if k == "glowcap" else 15),
                (14, 2, 42 if k == "glowcap" else 12),
            ],
            8,
        )
        for a, b in ((-2, 2), (2, -1), (3, 3)):
            box(43 if k == "glowcap" else 63, a, 13, b, 2.5, 2, 2.5)
start("fern")
sprig(0.86)
for i in range(4):
    at(0, 1, 0, ry=i * pi / 2 + 0.37)
    face(31, [(-3, 8, 4), (0, 14, 7), (3, 8, 4), (0, 0, 0)])
    face(32, [(0, 0, 0), (3, 8, 4), (0, 14, 7), (-3, 8, 4)])
for k in ("crystal", "stalagmite"):
    start(k)
    for i in (-1, 0, 1):
        at(5 * i, 0, abs(i) * 3, rz=-i * 0.33, size=1 if i == 0 else (0.75 if i == 1 else 0.6))
        if k == "crystal":
            turn(0, 0, 0, [(0, 4, 44), (12, 5, [46, 45, 47, 46, 48]), (21, 0.3, [48, 47, 48, 43, 9])], 5)
        else:
            turn(0, 0, 0, [(0, 6, 1), (6, 5, [2, 1, 2, 6]), (16, 2, [6, 2, 6, 7]), (20, 0.6, 7)], 6)
start("bones")
at(0, 2, 0, ry=0.55)
box(4, 0, 0, 0, 20, 3, 3, 8)
for i in S:
    for j in S:
        box(4, i * 9, 0, j * 1.5, 4, 4, 4, 8)
at(0, 6, 0, -0.92)
poly(
    8, [(-6, -1), (-6, 4), (-3, 6), (3, 6), (6, 4), (6, -1), (4, -2), (4, -5), (-4, -5), (-4, -2)], 0, 6, 4
)
for s in S:
    box(1, s * 3, 1, 3, 3, 4, 2)
box(2, 0, -2, 3, 2, 2, 2)
start("barrel")
turn(
    0,
    0,
    0,
    [
        (0, 8, 20),
        (3, 9, 21),
        (6, 10, 45),
        (15, 10, [20, 21]),
        (18, 10, 6),
        (21, 9, 21),
        (22, 8, 23),
        (21, 7, 10),
    ],
    12,
)
for i in range(-1, 2):
    box(21, 0, 21, i * 4, 13 - abs(i) * 3, 1, 3.5, 22)
start("crate")
box(grain, 0, 10, 0, 20, 20, 20)
for s in S:
    box(20, s * 9, 10, 0, 3, 22, 22, 23, 22)
    box(20, 0, 20, s * 9, 20, 3, 3, 22)
    box(20, 0, 2, 10, 20, 3, 3, 22)
at(0, 21, 0, ry=0.78)
box(20, 0, 0, 0, 3, 2, 23, 23)
start("banner")
box(20, 0, 16, 0, 3, 32, 3, 23)
box(20, 0, 32, 0, 21, 3, 4, 23)
at(0, 22, 6, -0.48)
poly(14, [(-8, 10), (8, 10), (8, -7), (0, -14), (-8, -7)], 0, 2)
poly(18, [(-6, 0), (0, 7), (6, 0), (0, -7)], 2, 2)
jewel(59, 0, 0, 3, 3, 7)
start("lantern")
lantern(0, 6, 0, 5)


# Relief icons retain a thick edge while the pickups turn.
def heart(x, y, c, r):
    poly(
        c,
        [
            (x + a * r, y + b * r)
            for a, b in [
                (-7, 1),
                (-7, 4),
                (-5, 6),
                (-2, 6),
                (0, 4),
                (2, 6),
                (5, 6),
                (7, 4),
                (7, 1),
                (0, -7),
            ]
        ],
        0,
        4,
        14,
    )
    box(9, x - 4 * r, y + 3 * r, 2, 3 * r, 2 * r, 1)


start("heart")
heart(0, 0, 60, 1)
start("gem")
poly(40, [(-5, 2), (0, 8), (5, 2), (5, -2), (0, -8), (-5, -2)], 0, 5)
poly(42, [(-5, 2), (0, 8), (2, 2), (0, -6)], 3, 1)
box(43, -2, 3, 4, 2, 3, 1)
start("key")
poly(18, [(-5, 2), (-5, 6), (-3, 8), (3, 8), (5, 6), (5, 2), (3, 0), (-3, 0)], 0, 3, 17)
box(10, 0, 4, 2, 4, 4, 1)
box(28, -2, 6, 2, 3, 2, 2)
box(18, 0, -4, 0, 3, 9, 3)
box(18, 2, -7, 0, 5, 3, 3)
start("arrow")
box(21, 0, 0, 0, 2, 2, 16, 23)
at(rx=-pi / 2)
poly(28, [(-4, -3), (0, -11), (4, -3)], 0, 3)
for s in S:
    poly(8, [(0, 4), (s * 3, 7), (s * 3, 10), (0, 8)], 0, 2)
start("bolt")
at(rx=pi / 2)
turn(0, 0, 0, [(-9, 0.5, 46), (-2, 4, 47), (4, 4, 43), (7, 2, 9)], 6)
start("bone")
box(14, 0, 0, 0, 3, 3, 12, 60)
for i in S:
    for j in S:
        box(63, i * 2, 0, j * 6, 4, 4, 4, 8)
start("spore")
for i in range(6):
    jewel(60, 5 * sin(tau * i / 6), 0, 5 * cos(tau * i / 6), 2, 5)
disc(59, 0, 0, 0, 5, 5, 8, 60)
disc(28, 0, 3, 0, 2, 2, 6)
start("wave")
at(rx=-pi / 2)
poly(42, [(-10, 4), (-5, -1), (0, -3), (5, -1), (10, 4), (7, -3), (0, -7), (-7, -3)], 0, 2)
box(43, 0, -4, 1, 6, 2, 2)
start("relic_feather")
poly(8, [(-6, -4), (-5, 2), (-1, 6), (7, 9), (6, 3), (2, 1), (5, 1), (0, -4), (-5, -5)], 0, 3, 7)
poly(23, [(-8, -7), (-7, -9), (5, 6)], 2, 2)
start("relic_bowling")
turn(0, 0, 0, [(-8, 3, 44), (-4, 7, 44), (1, 9, 45), (5, 7, 45), (8, 4, 46)], 12)
for x, y in ((-3, 2), (2, 3), (0, -2)):
    box(0, x, y, 7, 3, 3, 3)
box(48, -5, 4, 5, 3, 2, 2)
start("relic_arms")
poly(
    22,
    [
        (-8, -5),
        (-8, 3),
        (-6, 7),
        (-1, 7),
        (1, 3),
        (-3, 2),
        (-3, -1),
        (1, 2),
        (5, 2),
        (8, -1),
        (8, -5),
        (3, -7),
        (-5, -7),
    ],
    0,
    6,
    20,
)
box(15, -5, 2, 0, 6, 3, 7)
box(23, 3, 0, 3, 5, 3, 2)
start("relic_fang")
poly(8, [(-6, 6), (6, 6), (5, -1), (2, -6), (-4, -9), (-1, -3), (-2, 1)], 0, 5, 7)
box(6, 0, 6, 0, 13, 5, 6)
box(15, 0, 3, 0, 13, 3, 7)
start("relic_crown")
poly(18, [(-9, 6), (-4, 1), (0, 8), (4, 1), (9, 6), (7, -6), (-7, -6)], 0, 5, 17)
box(23, 0, -5, 0, 15, 3, 6)
jewel(15, 0, -2, 3, 3, 7)
for i in (-1, 0, 1):
    box(28, i * 8, 6, 0, 3, 3, 4)
start("relic_soup")
turn(0, 0, 0, [(-7, 4, 10), (-2, 8, 14), (1, 8, 15), (1, 7, 23)], 10, 0.8)
box(21, 5, 5, 0, 2, 10, 2)
for s in S:
    box(8, s * 2 - 2, 5, 0, 2, 5, 2)
start("relic_echo")
poly(8, [(-2, -3), (-2, 6), (0, 9), (2, 6), (2, -3)], 0, 4, 7)
box(18, 0, -3, 0, 10, 2, 5)
box(21, 0, -6, 0, 3, 5, 3)
for s in S:
    poly(43, [(s * 5, 5), (s * 7, 6), (s * 9, 2), (s * 7, -2), (s * 5, -1), (s * 7, 2)], 0, 3)
start("relic_storm")
poly(18, [(-7, -1), (-1, 9), (6, 9), (1, 2), (7, 2), (-4, -10), (-1, -1)], 0, 4, 17)
poly(28, [(-5, 0), (0, 8), (3, 8), (-2, 0)], 3, 1)
start("relic_thorns")
for i in range(8):
    at(rz=i * tau / 8)
    box(30, 0, 6, 0, 6, 4, 4)
    poly(32, [(-2, 6), (2, 6), (3, 11)], 1, 3)
start("relic_magnet")
poly(
    15,
    [(-8, 7), (-8, -4), (-4, -8), (4, -8), (8, -4), (8, 7), (3, 7), (3, -3), (-3, -3), (-3, 7)],
    0,
    5,
    14,
)
for s in S:
    box(8, s * 5.5, 6, 0, 5, 5, 6)
start("relic_bff")
heart(-4, 2, 60, 0.86)
at(0, 0, 5)
heart(4, -2, 42, 0.86)
start("relic_lungs")
for s in S:
    poly(60, [(s * 2, 6), (s * 5, 6), (s * 8, -1), (s * 8, -6), (s * 5, -7), (s * 1, -4)], 0, 5, 55)
    poly(63, [(0, 4), (s * 5, 0), (s * 5, -3), (0, 1)], 3, 2)
box(8, 0, 6, 3, 3, 7, 2)
# Frozen Larder. The outer boughs droop under separate snow ledges.
start("snowpine")
turn(0, 0, 0, [(0, 8, 44), (6, 6, 20), (30, 4, [10, 21, 20])], 8)
for i in range(5):
    at(0, 0, 0, ry=tau * i / 5)
    box(20, 0, 3, 6, 5, 5, 8, 48)
for j, r in enumerate([23, 18, 13]):
    y = 24 + j * 13
    at()
    turn(0, y, 0, [(-4, r * 0.75, 44), (6, r * 0.6, 39), (17, 1, 40)], 9)
    for i in range(9):
        at(0, y, 0, ry=tau * i / 9 + j)
        for lift, reach, col in [(0, 1, 40), (4, 0.92, 48)]:
            end = r * reach
            tip = (0, lift - 5 + (i % 2) * 2, end)
            peak = (0, 17 + lift, 0)
            mid = (0, lift + 7, end * 0.64)
            for s in S:
                side = (s * end * 0.43, lift + 1, end * 0.62)
                face(col if s == 1 else (9 if lift else 39), [tip, side, peak, mid][::s])
                face(47 if lift else 44, [tip, (0, tip[1] - 3, end * 0.92), side][::s])
at()
turn(0, 51, 0, [(0, 9, 47), (6, 10, 48), (19, 1, [9, 48, 9])], 7)

start("icespike")
for i in [-1, 1, 0]:
    at(i * 5, 1, abs(i) * 3, rz=-i * 0.39, size=[1, 0.68, 0.53][i])
    turn(0, 0, 0, [(-1, 4, 46), (10, 5, [48, 47, 46, 47, 43]), (23, 0.25, [9, 48, 47, 48, 43])], 5)
    box(9, -1, 10, 4, 2, 5, 1)


def snow(x, y, z, r):
    turn(
        x,
        y,
        z,
        [(0, r, 46), (r * 0.21, r * 0.98, 47), (r * 0.47, r * 0.75, 48), (r * 0.6, r * 0.46, 9)],
        9,
        0.78,
    )


start("snowdrift")
snow(0, 0, 0, 14)
snow(-7, 1, -2, 9)
snow(8, 0, 3, 8)
snow(-2, 0, 8, 6)
snow(6, 3, -4, 8)
snow(-11, 0, 5, 5)

start("ham")
# A warm cut surface seen through the centre of a faceted ice casing.
box(46, 0, 9, 0, 23, 18, 21, 47)
box(47, 0, 10, 0, 21, 18, 23, 48)
box(43, 0, 19, 0, 19, 2, 19, 43)
for s in S:
    box(48, s * 10, 11, 0, 3, 16, 21, 9)
    box(48, 0, 10, s * 10, 19, 17, 3, 9)
box(9, -7, 20, -7, 5, 2, 3)
box(9, 7, 20, 6, 3, 2, 5)
at(-1, 24, 5, -0.96)
tr = tr @ Matrix.Rotation(-0.67, 4, "Z")
box(46, 0, 9, 0, 6, 10, 3)
box(9, 0, 9, 2, 4, 10, 3)
for s in S:
    box(9, 2 * s, 14, 2, 4, 4, 4)
poly(20, [(-8, 0), (-4, 7), (4, 7), (8, 0), (7, -5), (4, -8), (-4, -8), (-7, -5)], 1, 3, 10)
poly(21, [(-7, 0), (-4, 6), (4, 6), (7, 0)], 3, 1)
for z, r, c in [(4, 7, 63), (5, 5.5, 15)]:
    poly(c, [(r * cos(a * tau / 10), r * .76 * sin(a * tau / 10) - 3) for a in range(10)], z, 1.3)
box(63, 1, -3, 6, 3, 3, 1)
box(9, -4, -1, 6, 3, 2, 1)
at()
box(48, 0, 14, 11, 20, 3, 3, 43)
box(9, -7, 15, 12, 4, 4, 2)
box(43, 7, 8, 12, 2, 8, 1)

start("fishbarrel")
turn(
    0,
    0,
    0,
    [
        (0, 9, 10),
        (3, 10, 21),
        (5, 11, 45),
        (15, 11, [20, 21, 22]),
        (18, 11, 45),
        (20, 10, 7),
        (20, 8, 9),
        (19, 8, 47),
    ],
    12,
)
for i, (x, z, a) in enumerate([(-5, -2, 0.42), (4, -2, -0.38), (0, 4, 0.12)]):
    at(x, 21, z, -0.65, 0, a)
    poly(46, [(-3, -4), (-4, 2), (-2, 7), (2, 7), (4, 2), (3, -4)], 0, 5, 40)
    poly(48, [(-3, -3), (-2, 4), (0, 6), (0, -3)], 3, 1)
    box(9, 1, 4, 3, 3, 3, 2)
    box(0, 1, 4, 4, 2, 2, 1)
    box(43, 0, 7, 0, 5, 2, 5)
at()
snow(-6, 20, 5, 5)
disc(45, 0, 7, 0, 11.5, 3, 12, 7)
at(-6, 25, 0, -0.86, 0, 0.55)
poly(40, [(-5, 8), (0, 5), (5, 8), (4, 4), (1, 1), (2, -4), (-2, -4), (-1, 1), (-4, 4)], 2, 3, 39)


# Clockwork Deep. Each tooth follows the axle's local axis.
def cog(x, y, z, r, tilt=0, angle=0, bronze=False, n=8):
    frame = Matrix.Translation((x, y, z)) @ Matrix.Rotation(tilt, 4, "X")
    global tr
    tr = frame
    edge, base, shine = (10, 20, 22) if bronze else (20, 17, 23)
    turn(
        0,
        0,
        0,
        [
            (-r * 0.18, r * 0.77, edge),
            (r * 0.12, r * 0.77, base),
            (r * 0.2, r * 0.66, shine),
            (r * 0.2, r * 0.48, base),
            (r * 0.18, r * 0.42, edge),
            (r * 0.18, r * 0.26, 39),
        ],
        n * 2,
    )
    for i in range(n):
        tr = frame @ Matrix.Rotation(angle + tau * i / n, 4, "Y")
        box(edge, 0, -0.02 * r, r * 0.84, r * 0.33, r * 0.34, r * 0.39, shine)
    if r >= 11:
        for i in range(5):
            tr = frame @ Matrix.Rotation(tau * i / 5, 4, "Y")
            disc(edge, 0, r * 0.22, r * 0.56, 1.5, 1, 6)
    tr = frame
    disc(base, 0, r * 0.19, 0, r * 0.34, r * 0.18, 8, shine)
    disc(1, 0, r * 0.29, 0, r * 0.19, r * 0.06, 8)
    at()


start("gearstack")
cog(-5, 12, -3, 15, 1.02, 0.2, False, 10)
cog(8, 8, 6, 11, 0.79, -0.18, True)
cog(-10, 3, 10, 7, 0.24)
start("cog")
cog(0, 2, 0, 9, angle=0.16)
start("gear")
cog(0, 0, 0, 9, angle=0.05)


def valve(x, y, z):
    global tr
    for i in range(8):
        a = tau * i / 8
        at(x, y, z, -0.95)
        tr = tr @ Matrix.Rotation(a, 4, "Z")
        box(14, 0, 9, 0, 8, 3, 4, None, 15)
        if i % 2 == 0:
            box(10, 0, 4, 0, 3, 8, 3, None, 12)
    box(18, 0, 0, 1, 6, 6, 4, None, 23)
    at()


start("pipes")
for i, (x, z, h, r) in enumerate([(-11, -3, 47, 7), (1, -7, 62, 7), (12, 0, 38, 6), (-5, 7, 31, 6)]):
    turn(
        x,
        0,
        z,
        [
            (0, r + 1, 1),
            (6, r + 1, 20),
            (8, r, 23),
            (h - 10, r, [20, 21, 22, 21]),
            (h - 8, r + 2, 10),
            (h - 2, r + 2, 20),
            (h, r + 1, 23),
            (h, r - 2, 18),
            (h - 2, r - 2, 10),
            (h - 4, r - 2, 0),
        ],
        10,
    )
    for band in [12, h - 14]:
        disc(39, x, band, z, r + 1, 5, 10, 41)
    box(23, x - 2, h * 0.5, z + r, 2, h * 0.38, 1)
box(1, 0, 16, 9, 31, 8, 5, 40, 39)
valve(2, 30, 18)

start("boiler")
turn(
    0,
    0,
    0,
    [
        (0, 19, 1),
        (5, 19, 20),
        (7, 17, 23),
        (10, 18, 39),
        (32, 18, [39, 40, 40, 39]),
        (34, 20, 10),
        (39, 20, 21),
        (40, 18, 23),
        (47, 13, 40),
        (49, 9, 41),
        (50, 6, 39),
        (54, 6, 20),
        (55, 5, 23),
        (55, 3, 1),
    ],
    16,
)
for i in range(12):
    at(0, 0, 0, ry=tau * i / 12)
    box(18, 0, 37, 20, 3, 3, 2, 28)
    box(39, 0, 47, 12, 3, 3, 3, 23)
    box(18, 0, 6, 18, 3, 3, 2, 23)
for s in S:
    at()
    turn(s * 17, 0, -6, [(0, 4, 10), (26, 4, 21), (27, 5, 23), (32, 5, 20), (34, 4, 23)], 8)
    box(21, s * 15, 32, -6, 9, 6, 8, 22)
at(0, 35, 19, 0.68)
for y, r, c in [(0, 12, 10), (2, 11, 18), (4, 9, 1)]:
    disc(c, 0, y, 0, r, 2.2, 10)
part("light")
at(0, 35, 19, 0.68)
disc(16, 0, 5, 0, 7, 2, 10, 17)
disc(28, 0, 6, 1, 4, 2, 8)
for x in (-3, 3):
    box(10, x, 8, 0, 2, 2, 14)

start("clock")
box(10, 0, 4, 0, 28, 8, 16, grain)
box(20, 0, 26, 0, 23, 42, 13, 22, planks)
box(1, 0, 25, 7, 15, 33, 3, None, 39)
for s in S:
    box(20, s * 10, 25, 7, 4, 38, 5, 23, planks)
    box(23, s * 10, 10, 7, 5, 4, 6)
box(23, 0, 26, 10, 3, 25, 2)
at(0, 18, 11, 0.87)
disc(20, 0, 0, 0, 6, 4, 8, 18)
disc(28, 0, 2, 0, 3, 1, 8)
at()
box(20, 0, 51, 0, 29, 22, 18, grain, grain)
box(10, 0, 63, 0, 33, 5, 21, 22)
for s in S:
    box(20, s * 13, 65, 0, 4, 6, 20, 23)
poly(20, [(-16, 63), (0, 76), (16, 63)], 0, 15, 21)
jewel(18, 0, 75, 0, 4, 8)
at(0, 59, 17, 0.67)
for y, r, c in [(0, 15, 10), (2, 14, 18), (4, 12, 1), (5, 11, 8)]:
    disc(c, 0, y, 0, r, 2.1, 12)
for s in S:
    box(20, s * 9, 6, 0, 2, 2, 3)
    box(20, 0, 6, s * 9, 3, 2, 2)
for a, length in [(-1.1, 7), (0.43, 9)]:
    at(0, 59, 17, 0.67)
    tr = tr @ Matrix.Rotation(a, 4, "Y")
    box(1, 0, 7, -length / 2, 2.5, 2, length)
disc(14, 0, 8, 0, 2, 2, 8)

start("snowball")
turn(0, 0, 0, [(-7, 3, 46), (-4, 6, 47), (1, 7, 48), (5, 6, 8), (7, 3, 9)], 9)
box(9, -3, 5, 2, 4, 3, 4)
box(48, 3, 4, 3, 3, 2, 3)

start("relic_popcorn")
poly(14, [(-5, -8), (5, -8), (7, 3), (-7, 3)], 0, 7, 15)
for i in (-1, 0, 1):
    poly(9, [(3.5 * i - 1, -7), (3.5 * i + 1, -7), (4.5 * i + 1, 3), (4.5 * i - 1, 3)], 3.6, 1)
box(18, 0, 3, 0, 15, 2, 8)
for x, y in [(-5, 5), (0, 7), (5, 5), (-2, 5), (3, 6)]:
    jewel(28 if x % 2 else 9, x, y, 2 if y == 5 else 0, 3.2, 6)

start("relic_spring")
for j in range(3):
    for i in range(12):
        a = i * tau / 12
        at(6 * sin(a), -8 + 5.4 * (j + i / 12), 5 * cos(a), ry=a, rz=0.14)
        box(44, 0, 0, 0, 3.8, 3, 3, 48, 8 if i in (0, 1, 11) else 45)
at()
box(8, -3, 7, 4, 4, 3, 3)

start("relic_ember")
poly(15, [(-9, -6), (-3, -4), (0, 1), (1, 5), (5, 6), (8, 3), (7, -2), (3, -6), (-2, -8)], 0, 6, 14)
poly(17, [(-7, -6), (0, -5), (4, 1), (3, -4), (0, -7)], 3, 2)
box(28, 3, 2, 3, 2, 3, 2)
poly(31, [(0, 4), (2, 7), (4, 7), (6, 10), (8, 9), (6, 6), (8, 4)], 0, 5, 29)

start("relic_drum")
at(rz=-0.77)
box(8, 0, -5, 0, 4, 10, 4)
for s in S:
    box(9, s * 2, -10, 0, 4, 4, 4)
turn(0, 0, 0, [(-4, 3, 10), (1, 6, 20), (6, 7, 21), (10, 5, 22), (11, 3, 23)], 9, 0.77)
box(23, -2, 6, 5, 3, 4, 2)

start("relic_quilt")
box(55, 0, -2, 0, 18, 11, 9, 57)
box(63, 1, -5, 3, 16, 3, 4)
box(60, 0, -7, 2, 18, 2, 6)
for j in range(2):
    for i in range(4):
        box([42, 57, 23, 51][(i + j * 2) % 4], i * 4.5 - 6.75, 5 - j * 5, 2, 4.5, 5, 7)
for s in S:
    box(63, 6.5 * s, 3, 6, 2, 2, 1)

start("relic_ladle")
at(rz=-0.7)
box(17, 0, 3, 0, 3, 18, 3, None, 18)
box(23, 0, 11, 0, 5, 4, 4)
box(10, 0, 11, 2, 2, 2, 1)
for z, r, c in [(0, 6, 20), (1, 5.5, 18), (2, 4, 21), (3, 3, 17)]:
    poly(c, [(r * cos(a * tau / 10), r * sin(a * tau / 10) - 6) for a in range(10)], z, 1.5)
box(28, -3, -4, 4, 3, 2, 1)


# Branches and broken spars are tapered six-sided beams, joined in world coordinates.
def limb(a, b, r, t, c):
    global tr
    v = Vector(b) - Vector(a)
    tr = Matrix.Translation(a) @ Vector((0, 1, 0)).rotation_difference(v).to_matrix().to_4x4()
    turn(0, 0, 0, [(0, r, c[0] if isinstance(c, list) else c), (v.length, t, c)], 6)
    at()


def sprout(path, width, colors):
    for a, b in zip(path, path[1:]):
        limb(a, b, width, width * 0.82, colors)
        width *= 0.82


start("coralfan")
for s in S:
    for j in range(3):
        x = s * (5 + 7 * j)
        p = (x, 22 - 3 * j, 2 * j - 3)
        sprout([(0, 0, 0), (s * 4, 10, 0), p, (x + s * 2, 36 - 4 * j, 2 * j - 3)], 4.5, [59, 60, 57, 60])
        sprout(
            [p, (x + s * 6, 26 - 3 * j, 2 * j - 4), (x + s * 6, 31 - 3 * j, 2 * j - 4)], 2.6, [15, 13, 61]
        )
        jewel(62, x + s * 2, 36 - 4 * j, 2 * j - 3, 2.4, 5)
sprout([(0, 0, 0), (-1, 17, 6), (3, 28, 7)], 4, [12, 13, 61])
jewel(63, 3, 28, 7, 3, 5)

start("coraltube")
for i, (x, z, h, r) in enumerate([(-9, -1, 23, 6), (2, -6, 32, 7), (10, 3, 19, 6), (-2, 6, 14, 6)]):
    at(x, 0, z, rz=-x * 0.021)
    turn(
        0,
        0,
        0,
        [
            (0, r, 19),
            (h - 6, r * 0.8, [11, 12, 13]),
            (h - 3, r, 16),
            (h, r, 13),
            (h, r - 2, 23),
            (h - 1, r - 2, 11),
            (h - 3, r - 2, 19),
        ],
        9,
    )
    for j in range(2):
        box(62, -2 + j * 3, h * 0.42 + j * 5, r * 0.8, 2, 3, 2)

start("palm")
for i in range(8):
    at(-5 + 8 * sin(i * 0.27), i * 6, 0, rz=-0.12)
    turn(0, 0, 0, [(0, 4.2, 10), (4, 5, [20, 21, 22]), (6, 4, 23)], 7)
for i in range(9):
    at(2, 47, 0, ry=tau * i / 9, size=1 if i % 2 else 0.85)
    for s in S:
        for j, (z, y, w, z2, y2, w2) in enumerate(
            [(0, 0, 1, 10, 7, 6), (10, 7, 6, 18, 6, 6), (18, 6, 6, 25, 1, 4), (25, 1, 4, 29, -6, 0)]
        ):
            a = [(0, y, z), (s * w, y - 3, z + 2), (s * w2, y2 - 4, z2 - 1), (0, y2, z2)]
            face(([32, 31, 31, 30] if s < 0 else [31, 30, 30, 29])[j], a[::-s])
            face(29, a[::s])
    box(32, 0, 7, 13, 2, 2, 8)
at()
for x, y, z in [(-3, 43, 12), (5, 44, 12), (2, 39, 14)]:
    jewel(21, x, y, z, 4.5, 9)

start("shipwreck")
for i in range(4):
    w = 17 + 2 * i
    for s in S:
        box(20, -3, 3 + i * 4, s * (7 + i), w * 2, 4, 3, 22, grain)
        at(-3 + w * s, 3 + i * 4, 0, ry=s * 0.6)
        box(20, 0, 0, 0, 4, 4, 14 + i * 2, 22, grain)
        at()
box(grain, 0, 8, 0, 36, 3, 16)
for x in [-20, -11, 0, 11]:
    box(10, x, 10, 11, 3, 18, 3, 23)
    jewel(18, x, 14, 13, 1.8, 4)
at(-4, 9, 0, rz=-0.21)
box(20, 0, 25, 0, 5, 52, 5, 23, 21)
box(20, 0, 35, 0, 39, 4, 4, 22, grain)
for i in range(5):
    x = (i - 2) * 6
    h = [13, 22, 13, 7, 19][i]
    box(8, x, 33 - h * 0.5, 3, 6, h, 2, None, 14 if i % 2 else 8)
poly(14, [(2, 51), (22, 48), (14, 43), (18, 39), (2, 40)], 1, 3, 19)
box(18, 0, 52, 0, 6, 4, 6, 23)
box(18, 9, 46, 3, 4, 5, 2)
at()
for x in [-15, 14]:
    limb((x, 7, 0), (4, 45, 0), 1.3, 1.3, 23)

start("shell")
at(0, 5, 0, -1.18)
poly(56, [(-3, -7), (-9, 1), (-7, 6), (0, 9), (7, 6), (9, 1), (3, -7)], 0, 4, 55)
for j in range(-2, 3):
    at(0, 4, 5, -1.18)
    tr = tr @ Matrix.Rotation(j * 0.39, 4, "Z")
    poly(63 if j % 2 else 62, [(-1, 0), (-2, 11), (0, 14), (2, 11), (1, 0)], 3, 2, 57)
start("starfish")
at(0, 2, 0, -pi / 2)
poly(12, [(sin(i * tau / 10) * r, cos(i * tau / 10) * r) for i, r in enumerate([11, 5] * 5)], 0, 3, 11)
for j in range(5):
    box(23, 4 * sin(j * tau / 5), 4 * cos(j * tau / 5), 2, 2, 2, 2)
start("driftwood")
sprout([(-12, 3, 4), (-2, 3, 1), (10, 4, -4)], 4, [3, 4, 63])
sprout([(-2, 3, 1), (-2, 5, -6), (2, 6, -9)], 2.5, 4)
limb((4, 4, -1), (9, 6, 5), 2, 1, 63)

start("bubble")
turn(0, 0, 0, [(-7, 3, 45), (-4, 6, 46), (1, 8, 47), (5, 6, 43), (7, 3, 48)], 12)
at(0, 0, 0, -0.96)
for z, r, c in [(6, 7, 43), (7, 6, 47)]:
    poly(c, [(r * sin(i * tau / 12), r * cos(i * tau / 12)) for i in range(12)], z, 1.2)
box(9, -3, 4, 8, 4, 2, 2)
box(9, -5, 2, 8, 2, 3, 2)
box(53, 3, -4, 8, 4, 2, 2)

start("deadtree")
bark = [49, 50, 2, 49]
sprout([(0, 0, 0), (-5, 19, 0), (2, 32, 1), (-3, 45, 0), (1, 58, 0)], 7, bark)
for s in S:
    for z in [-1, 1]:
        limb((0, 9, 0), (s * 12, 1, z * 9), 5, 1, bark)
    y = 29 + s * 5
    sprout([(0, y - 9, 0), (s * 15, y, 1), (s * 19, y + 13, 0), (s * 26, y + 21, 0)], 4.5, bark)
    sprout([(s * 15, y, 1), (s * 25, y + 4, 5), (s * 29, y + 10, 5)], 3, bark)
    limb((s * 19, y + 13, 0), (s * 16, y + 23, -3), 2.8, 1, bark)
sprout([(-3, 44, 0), (-10, 51, -3), (-11, 61, -5)], 3, bark)
limb((0, 55, 0), (9, 64, 0), 3, 1, bark)
sprout([(-3, 17, 1), (3, 23, 9), (6, 34, 14)], 3, bark)
for s in S:
    jewel(18, -4 + s * 2, 20, 5, 1.6, 5)

start("gravestone")
box(44, 0, 3, 0, 24, 6, 13, 6)
at(0, 3, 0, -0.33)
poly(6, [(-9, 0), (-9, 20), (-6, 25), (0, 27), (6, 25), (9, 20), (9, 0)], 0, 7, 45)
box(44, 0, 15, 4, 3, 15, 2)
box(44, 0, 18, 4, 12, 3, 2)
box(7, -2, 16, 4, 1, 12, 1)
box(2, 0, 4, 4, 11, 2, 2)

start("ironfence")
for i in range(-3, 4):
    h = 31 if abs(i) == 3 else 24 - abs(i) * 2
    box(44, i * 7, h / 2, 0, 3, h, 4, 6, 45)
    turn(i*7,h,0,[(-3,2,44),(0,3.3,18 if abs(i)==3 else 6),(9,.3,23 if abs(i)==3 else 7)],5)
for y in [5, 17]:
    box(1, 0, y, 1, 45, 2, 3, 6)
for s in S:
    box(1, 21 * s, 4, 0, 7, 8, 8, 6)

start("bookcase")
at(0, 3, 0, -0.23, 0, -0.12)
box(10, 0, 27, 0, 35, 55, 9)
for s in S:
    box(20, 17 * s, 27, 5, 4, 56, 10, 22, planks)
for j in range(4):
    box(20, 0, 14 * j, 6, 38, 3, 12, 22, grain)
    for i in range(6):
        x = i * 5 - 12.5
        h = 8 + (i * 5 + j) % 4
        box([50, 39, 14, 45, 21, 55][(i + j * 2) % 6], x, 14 * j + 2 + h / 2, 7, 4.6, h, 7, 63)
        box(23, x, 14 * j + 4, 11, 4, 1.5, 1)
box(20, 0, 56, 4, 41, 5, 16, grain)
for s in S: box(18,s*15,59,4,3,2,16,23)
jewel(18, 0, 57, 13, 4, 7)

start("candles")
disc(20, 0, 1, 0, 10, 2, 10, 49)
for x, h, z in [(-5, 12, 1), (1, 19, -3), (5, 9, 4)]:
    disc(63, x, h / 2 + 2, z, 2.5, h, 8, 9)
    box(9, x - 1, h, z + 2, 2, 5, 2)
    jewel(17, x, h + 5, z, 2.6, 8)
    jewel(28, x, h + 6, z + 1, 1.7, 5)
start("rugcorner")
box(49, 0, 0.5, 0, 24, 1, 24, 58)
for s in S:
    box(23, 0, 1, s * 9, 22, 0.5, 2)
    box(23, s * 9, 1, 0, 2, 0.5, 20)
    for i in range(-3, 4):
        box(22, i * 3, 0.5, s * 13, 2, 1, 3)
at(ry=0.785)
box(60, 0, 1, 0, 10, 1, 10, 55)
box(18, 0, 1.6, 0, 5, 0.5, 5, 23)
start("bookpile")
for i, c in enumerate([14, 40, 50]):
    at(0, 2.6 + i * 5, 0, ry=[-0.19, 0.22, -0.38][i])
    box(63, 0, 0, 0, 15, 4, 11)
    for s in S:
        box(c, 0, 2 * s, 0, 16, 1, 12)
    box(c, -7, 0, 0, 3, 5, 12)
    box(23, 2, 2.6, 0, 6, 1, 4)


def looking_glass(gem_color):
    for z, r, c in [(0, 15, 10), (1, 14, 18), (2, 12, 23), (3, 11, 45), (4, 10, 47), (5, 9, 48)]:
        poly(c, [(r * cos(i * tau / 20), 1.28 * r * sin(i * tau / 20)) for i in range(20)], z, 1.3, 20)
    poly(9, [(-8, -2), (-8, 2), (-2, 9), (2, 9)], 6, 1)
    poly(8, [(0, -9), (8, 1), (8, -2), (3, -9)], 6, 1)
    for s in S:
        for x in (-1, 1):
            jewel(23, x * 11, s * 9, 3, 2.5, 5)
        poly(20, [(-6, s * 15), (0, s * 21), (6, s * 15), (0, s * 9)], 4, 3)
        poly(gem_color, [(-5, s * 15), (0, s * 20), (5, s * 15), (0, s * 10)], 6, 3)
        box(9, -1, s * 15 + 1, 8, 2, 2, 1)
        box(gem_color, s * 13, 0, 4, 4, 6, 3)


for k, color in [("mirror_a", 60), ("mirror_b", 42)]:
    start(k)
    at(0, 1, 0, -pi / 2)
    tr = tr @ Matrix.Scale(0.48, 4, (0, 0, 1))
    looking_glass(color)

start("shard")
at(rx=-pi / 2, ry=pi)
poly(47, [(-4, -6), (3, -9), (4, 0), (0, 11)], 0, 3, 46)
poly(43, [(-4, -6), (0, 11), (0, -4)], 2, 1)
box(9, -1, 0, 3, 2, 5, 1)

start("noticeboard")
for s in S:
    box(10, 14 * s, 16, 0, 5, 32, 5, 23, planks)
at(0, 28, 0, -0.8)
box(10, 0, 0, 0, 40, 24, 4, None, grain)
for s in S:
    box(20, 0, 11 * s, 0, 43, 3, 7, 22)
for x, h in [(-13, 13), (13, 15), (0, 20)]:
    box(4, x, 0, 3, 10 if x else 17, h, 1, None, 63 if x else 8)
    if x:
        for y in [-3, 1]:
            box(3, x, y, 4, 6, 2, 1)
    box(14, x, h / 2 - 2, 4, 3, 3, 2)
for s in S:
    poly(1, [(-6 * s, -9), (-7 * s, -7), (6 * s, -3), (7 * s, -5)], 4, 1)
box(1, 0, 3, 5, 11, 7, 2)
box(1, 0, -1, 5, 6, 3, 2)
for s in S:
    box(8, s * 2.5, 3, 6, 3, 3, 1)

start("signpost")
box(20, 0, 12, 0, 4, 24, 4, 23, planks)
at(0, 22, 0, -0.88)
poly(21, [(-12, -5), (4, -5), (4, -8), (14, 0), (4, 8), (4, 5), (-12, 5)], 0, 4, 10)
poly(28, [(-6, -1), (3, -1), (3, -4), (9, 0), (3, 4), (3, 1), (-6, 1)], 3, 1)
box(10, -9, 0, 3, 2, 2, 1)

start("note")
at(rx=-1.4)
for z, c, r in [(0, 50, 5), (1, 53, 4)]:
    poly(c, [(-2 + r * cos(i * tau / 10), -4 + r * 0.8 * sin(i * tau / 10)) for i in range(10)], z, 2)
poly(52, [(0, -4), (0, 10), (8, 7), (8, 2), (3, 5), (3, -4)], 1, 3, 50)
box(9, -4, -3, 3, 3, 2, 1)

start("relic_anchor")
poly(
    7,
    [
        (-10, 0),
        (-5, -2),
        (-7, -3),
        (-2, -6),
        (-2, 7),
        (2, 7),
        (2, -6),
        (7, -3),
        (5, -2),
        (10, 0),
        (9, -6),
        (7, -5),
        (0, -10),
        (-7, -5),
        (-9, -6),
    ],
    0,
    4,
    45,
)
box(18, 0, 3, 0, 13, 3, 5)
box(8, 0, 8, 0, 7, 5, 4)
box(44, 0, 8, 2, 3, 2, 2)
start("relic_lantern")
box(20, 0, 7, 0, 8, 6, 3)
box(44, 0, 7, 2, 4, 3, 1)
box(17, 0, -1, 0, 12, 12, 7, None, 28)
for s in S:
    box(20, s * 5, -1, 0, 2, 12, 8, None, 18)
    box(10, 0, -1 + 6 * s, 0, 15, 3, 9, None, 21)
jewel(9, 0, -2, 4, 3, 7)
start("relic_cookie")
for z, c, r in [(0, 20, 9), (2, 22, 8)]:
    poly(c, [(r * cos(i * tau / 12), r * sin(i * tau / 12)) for i in range(12)], z, 3, 21)
for x, y in [(-4, 3), (2, 5), (4, -2), (-2, -4), (-1, 0)]:
    box(10, x, y, 4, 3, 3, 1)
start("relic_mirror")
box(18, 0, -5, 0, 4, 12, 4)
at(0, 3, 0, size=0.45)
looking_glass(60)
start("relic_whistle")
poly(18, [(-9, 2), (-4, 6), (2, 4), (10, 6), (10, 1), (3, -1), (1, -6), (-6, -6), (-9, -3)], 0, 6, 20)
box(20, -3, 0, 3, 8, 7, 1)
box(23, -3, 0, 4, 5, 5, 2)
box(1, 4, 3, 3, 3, 3, 2)
start("relic_snowglobe")
for z, r, c in [(0, 9, 46), (1, 8, 43), (2, 7, 47)]:
    poly(c, [(r * cos(i * tau / 12), 1 + r * sin(i * tau / 12)) for i in range(12)], z, 2, 45)
poly(29, [(-5, -4), (0, 6), (5, -4)], 4, 1)
box(9, 0, -4, 5, 12, 3, 2)
box(9, -4, 5, 4, 3, 2, 1)
box(9, 4, 2, 4, 2, 2, 1)
box(20, 0, -8, 0, 16, 5, 9, None, 18)

flush()
bpy.ops.export_scene.gltf(
    filepath=str(out / "enamel.glb"),
    export_format="GLB",
    export_cameras=False,
    export_lights=False,
    export_yup=True,
)
