"""Blender mesh workshop. Coordinates in 1/24-tile pixels, Y up and Z forward."""

import bpy, sys, json, math, struct, zlib, re
from mathutils import Vector, Euler, Matrix
from pathlib import Path
from math import pi, sin, cos, radians as rad

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "game/characters"
palette = re.search('HEX := "([^"]+)', (OUT.parent / "pixel/palette.gd").read_text())[1].split()
heroes = ["knight", "ranger", "mage", "reaper"]
foes = ["slime", "skeleton", "archer", "bat", "spitter", "boar", "bombug"]
bosses = ["slimeking", "morel", "titan"]
people = ["builder", "smith", "healer", "monk", "tailor"]
expansion = {
    "penguin": 1.16,
    "snowling": 1.41,
    "cogling": 1.31,
    "kettle": 1.17,
    "yeti": 3.55,
    "tick": 2.98,
    "tock": 2.84,
}
original_kinds = heroes + foes + bosses + people + ["ghost", "skull"]
crossroads = {
    "bard": 1.65,
    "barkeep": 1.51,
    "crab": 1.02,
    "puffer": 1.14,
    "boo": 1.2,
    "candle": 1.45,
    "hermit": 3.59,
    "countess": 3.6,
}
heroes.append("bard")
defaults = dict(bard=60, knight=15, ranger=31, mage=47, reaper=52, ghost=42, skull=15)
S = (-1, 1)
# Paint index 100+ is greyscale fabric, multiplied by the seat colour.
T = 109
D = 107
L = 108
ink = 0
cream = 8
white = 9
gold = 18
sun = 28
wood = 20
tan = 22
skin = 63
iron = 45
steel = 7
mint = 43


def R(x=0, y=0, z=0):
    return Euler(tuple(map(rad, (x, y, z))), "YXZ").to_matrix()


def reset(name):
    global k, parts, scene, atlas, py, tex, active
    k = name
    parts = {}
    scene = {}
    py = 8
    tex = {}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    atlas = [[0] * 64 for _ in range(128)]
    for i in range(64):
        for x in range(4):
            for y in range(2):
                atlas[i // 16 * 2 + y][i % 16 * 4 + x] = i
    joint("body", None)


def joint(name, parent="body", pos=(0, 0, 0), rot=(0, 0, 0)):
    global active
    active = name
    parts[name] = (parent, pos, rot, [], [], [])


def use(n):
    global active
    active = n


def poly(c, pts, uv=None):
    _, _, _, v, f, info = parts[active]
    f.append(list(range(len(v), len(v) + len(pts))))
    v.extend(pts)
    info.append((c, uv))


def stamp(rows, colors, x, y, z, w=None, h=None, rx=0, ry=0, rz=0):
    global py
    n, m = len(rows[0]), len(rows)
    assert all(len(r) == n for r in rows) and py + m <= 128
    key = (tuple(rows), tuple(colors.items()))
    if key not in tex:
        tex[key] = py
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                atlas[py + j][i] = colors[ch]
        py += m + 1
    u = tex[key]
    a = (w or n) / 2
    b = (h or m) / 2
    mat = R(rx, ry, rz)
    poly(
        0,
        [Vector((x, y, z)) + mat @ Vector((i, j, 0)) for i, j in [(-a, -b), (a, -b), (a, b), (-a, b)]],
        [(0.01, u + m - 0.01), (n - 0.01, u + m - 0.01), (n - 0.01, u + 0.01), (0.01, u + 0.01)],
    )


def prism(c, x, y, z, path, d, rx=0, ry=0, rz=0, side=None):
    mat = R(rx, ry, rz)
    p = Vector((x, y, z))
    if sum(a[0] * b[1] - a[1] * b[0] for a, b in zip(path, path[1:] + path[:1])) < 0:
        path = path[::-1]
    a, b = [[p + mat @ Vector((i, j, t * d / 2)) for i, j in path] for t in S]
    poly(c, b)
    poly(c, a[::-1])
    for i in range(len(a)):
        poly(c if side is None else side, [a[i - 1], a[i], b[i], b[i - 1]])


def box(c, x, y, z, w, h, d, rx=0, ry=0, rz=0, cut=0, side=None):
    a, b = w / 2, h / 2
    t = min(cut, a * 0.95, b * 0.95)
    path = (
        [(-a, -b), (a, -b), (a, b), (-a, b)]
        if not t
        else [
            (-a + t, -b),
            (a - t, -b),
            (a, -b + t),
            (a, b - t),
            (a - t, b),
            (-a + t, b),
            (-a, b - t),
            (-a, -b + t),
        ]
    )
    prism(c, x, y, z, path, d, rx, ry, rz, side)


def loft(cs, x, y, z, rings, rx=0, ry=0, rz=0, n=8):
    # Cross sections are height, full width, depth, horizontal offset, depth offset.
    mat = R(rx, ry, rz)
    p = Vector((x, y, z))
    last = []
    if isinstance(cs, int):
        cs = [cs] * (len(rings) + 1)
    for j, ring in enumerate(rings):
        h, w, d, a, b = (list(ring) + [0, 0])[:5]
        pts = []
        for i in range(n):
            t = (i + 0.5) * 2 * pi / n
            pts.append(
                p + mat @ Vector((a + sin(t) * w / (2 * cos(pi / n)), h, b + cos(t) * d / (2 * cos(pi / n))))
            )
        if not last:
            poly(cs[0], pts[::-1])
        else:
            for i in range(n):
                poly(cs[j], [last[i - 1], last[i], pts[i], pts[i - 1]])
        last = pts
    poly(cs[-1], last)


def orb(c, x, y, z, w, h, d, rx=0, ry=0, rz=0):
    loft(
        c,
        x,
        y,
        z,
        [(u * h, v * w, v * d) for u, v in [(-0.5, 0.56), (-0.26, 1), (0.22, 1), (0.5, 0.58)]],
        rx,
        ry,
        rz,
    )


def spike(c, x, y, z, w, h, d, rx=0, ry=0, rz=0):
    loft(c, x, y, z, [(-h * 0.5, w, d), (h * 0.5, 0.3, 0.3)], rx, ry, rz, 6)


def bar(c, a, b, w, d=None):
    vec = Vector(b) - Vector(a)
    mat = vec.to_track_quat("Y", "Z").to_matrix()
    mid = (Vector(a) + Vector(b)) * 0.5
    box(c, *mid, w, vec.length + 0.55, d or w, *map(math.degrees, mat.to_euler("YXZ")))


def diamond(c, x, y, z, w, h, d=2, rx=0):
    prism(c, x, y, z, [(0, h * 0.5), (-w * 0.5, 0), (0, -h * 0.5), (w * 0.5, 0)], d, rx)


def band(c, y, w, d, h=2, z=0):
    loft(c, 0, y, z, [(-h / 2, w, d), (h / 2, w, d)])


def star(x, y, z, r, ry=0):
    prism(
        gold,
        x,
        y,
        z,
        [
            (0, r),
            (0.32 * r, 0.3 * r),
            (r, 0),
            (0.32 * r, -0.3 * r),
            (0, -r),
            (-0.32 * r, -0.3 * r),
            (-r, 0),
            (-0.32 * r, 0.3 * r),
        ],
        1.3,
        0,
        ry,
    )


def eyes(c=0, y=0, z=9, gap=4, w=3, h=5, angry=False):
    for s in S:
        box(c, s * gap, y, z, w, h, 1.45, 0, 0, -s * 13 if angry else 0)


def face(c=skin, eye=ink):
    box(c, 0, -0.6, 2, 18, 15, 13, cut=4, side=62 if c == skin else c)
    eyes(eye, -0.6, 8.8)
    if c == skin:
        for s in S:
            box(61, 6 * s, -3.4, 8.67, 2.5, 1.7, 1)


def boots(c=10, w=4.6, y=3, d=0):
    for s in S:
        joint("foot" + str(s), pos=(w * s, y, d))
        box(0, 0, -y + 1, 1, 7, 2, 9, cut=0.8)
        box(c, 0, 0, 1, 7, 5, 8, cut=1)


def torso(c):
    loft([0, 1, c, c, 1], 0, 0, 0, [(4, 12, 9), (6, 16, 12), (10, 14, 12), (16, 17, 12), (19, 10, 8)])
    band(10, 9, 16, 13, 2.6)
    box(gold, 0, 9, 6.7, 4, 3, 1)
    boots()


def hands(c=wood, x=10, y=12, z=5):
    for s in S:
        joint("right" if s > 0 else "left", pos=(s * x, y, z))
        orb([0, 10, c, c, c], 0, 0, 0, 6, 6, 6)
        orb(c, -s * 1.6, 2, -2.5, 6, 6, 6)


def bow():
    for s in S:
        bar(22, (0, 0, 1), (4, s * 7, 1), 2.7)
        bar(gold, (4, s * 7, 1), (8, s * 10, 1), 2.5)
    box(8, 8, 0, 1, 1.2, 20, 1)
    box(10, 0, 0, 1, 3, 6, 3)


def humanoid():
    hero = k in heroes
    c = T if hero else dict(builder=18, smith=45, monk=16, tailor=60, healer=41)[k]
    torso(c)
    if hero:
        # Draped cape with two contrasting folds. Tilted back to expose its heraldry.
        joint("cape", pos=(0, 17, -5), rot=(42, 0, 0))
        box(D, 0, -7, 0, 18, 15, 3, cut=2)
        box(T, 0, -7, -1, 13, 14, 2, cut=1)
        if k == "knight":
            box(gold, 0, -13, -2, 17, 2, 1)
            stamp(
                ["...ww...", "..wwww..", ".wwggww.", "wwggggww", ".wwggww.", "..wwww..", "...ww..."],
                {".": 44, "w": 8, "g": 18},
                0,
                -9,
                -2.2,
                8,
                7,
                ry=180,
            )
        elif k == "reaper":
            for i in range(-2, 3):
                spike(50, i * 3.7, -14, 0, 4, 6 + (i % 2) * 3, 3, 180)
            diamond(42, 0, -9, -2, 6, 8)
        elif k == "ranger":
            box(10, -4, -7, -7, 8, 20, 7, 0, 0, 52, cut=1)
            box(18, -9, -3, -7, 9, 2, 8, 0, 0, 52)
            stamp(
                [
                    "tttttt",
                    "gggggg",
                    "gggggg",
                    "kkkkkk",
                    "ttkktt",
                    "ttkktt",
                    "ttkktt",
                    "ttkktt",
                    "ttkktt",
                    "kkkkkk",
                    "gggggg",
                    "gggggg",
                ],
                dict(t=20, g=18, k=10),
                -3,
                -8,
                -10.6,
                7,
                15,
                ry=180,
                rz=-52,
            )
            for i in range(3):
                box(8, -13 + i * 3, 1, -7, 2.4, 8, 2, 0, 0, 28)
                box(15, -14 + i * 3, 4, -7, 2.6, 4, 2, 0, 0, 28)
            box(gold, -7, -1, -5, 9, 3, 8, 0, 0, 38)
            for i in range(3):
                box(8, -14 + i * 3, -5, -11, 2, 9, 3, 0, 0, 32)
                box(15, -15 + i * 3, -2, -11, 2.7, 4, 3, 0, 0, 32)
        else:
            box(50, 0, -10, -3, 15, 11, 2, cut=1)
            box(43, 0, -15, -4.3, 13, 2, 1)
            star(0, -10, -4.5, 5, 180)
    hands(steel if k == "knight" else wood if hero else skin, 11 if hero else 10)
    joint("head", pos=(0, 24, 0), rot=(-42 if k == "mage" else -36, 0, 0))
    if k == "knight":
        orb([44, 45, 7, 8, 7], 0, 0, 0, 22, 19, 19)
        box(44, 0, -1, 7, 21, 13, 6, cut=3)
        face(0, 28)
        box(0, 0, -1, 9, 18, 9, 3, cut=2)
        eyes(28, -1, 10.6)
        for s in S:
            box(7, 9 * s, -2, 7.7, 4, 11, 6, 0, s * 18, s * 8, 1)
            box(8, 10 * s, -2, 8, 2, 7, 4, 0, s * 18)
            orb(gold, 11 * s, 1, 1, 3, 5, 5)
        band(T, 4.9, 23, 21, 4)
        band(45, 2.7, 23, 21, 1.8)
        box(8, 0, 3.3, 10.8, 3, 6, 2)
        # A high, swept brush crest with a deep fabric underside.
        orb(18, 0, 9, 0, 8, 5, 8)
        loft([D, D, T, T, L], 0, 0, 0, [(8, 5, 5), (11, 7, 13, 0, -4), (14, 7, 15, 0, -5), (16, 5, 9, 0, -5)])
        box(T, 0, 10, -10, 6, 8, 6, -22, cut=1)
        box(D, 0, 7, -11, 6, 3, 4, -22)
        box(28, 0, 16, -5, 2, 1, 8)
        for s in S:
            box(8, 7 * s, 5, 10, 3, 2, 2)
        use("right")
        box(10, 0, 0, 0, 2.7, 12, 3)
        box(gold, 0, 4, 0, 11, 3, 3, cut=1)
        prism(8, 0, 5, 0, [(-3, 0), (3, 0), (3, 14), (0, 19), (-3, 14)], 2, side=45)
        box(7, -1.5, 12, 1.1, 2.5, 14, 0.5)
        diamond(47, 0, 4, 2, 4, 5)
        use("left")
        for col, w, z in [(18, 8, 2), (T, 6, 3)]:
            prism(col, 0, 0, z, [(-w, 6), (w, 6), (w, -2), (0, -9), (-w, -2)], 2)
        diamond(28, 0, 0, 4, 6, 9)
    elif k == "ranger":
        orb([D, D, T, T, L], 0, 0, -2, 23, 21, 20)
        face()
        for s in S:
            box(10, s * 8, 1, 7, 3, 9, 4, 0, 0, s * 13)
            spike(62, s * 11, -0.5, 3, 5, 7, 4, 0, 0, -s * 64)
        box(10, 0, 4, 7.7, 16, 3, 3, cut=1)
        box(T, 0, 7, 4, 20, 7, 12, cut=3, side=L)
        loft(
            [D, L, T, D],
            0,
            0,
            0,
            [(6, 19, 15, 0, -4), (10, 16, 11, 0, -6), (13, 10, 7, 1, -9), (14, 2, 2, 2, -15)],
        )
        box(D, 0, 10, -2, 15, 2, 3)
        box(T, 0, 10, -6, 15, 1.8, 5)
        box(20, 0, 10.8, 2, 3, 1.1, 17)
        box(D, 4, 8.5, 10.15, 7, 2, 1)
        box(18, 0, 10.9, 6, 5, 1.2, 3)
        box(8, -6, 9.3, 9.7, 5, 1.8, 1.6)
        box(10, 0, 7, -1, 22, 3, 19, cut=1)
        box(18, 7, 7, 7, 4, 4, 4)
        for col, w, x in [(8, 5, 10), (15, 4, 12)]:
            box(col, x, 11 + (x - 10), -1, w, 12, 3, -27, 0, -32, 1)
        box(D, 0, -6, 6, 16, 5, 7, cut=2)
        box(T, 0, -5, 8, 15, 3, 5, cut=1)
        use("right")
        bow()
        use("left")
        box(22, 0, 0, 5, 2, 2, 19)
        spike(8, 0, 0, 15, 5, 7, 5, 90)
    elif k == "mage":
        face(0, 28)
        eyes(28, -1, 9, 4, 3, 5)
        for s in S:
            box(8, s * 8, -3, 3, 4, 10, 8, 0, 0, s * 11, 1)
        band(44, 3, 31, 26, 3.5)
        band(T, 4.7, 30, 25, 2)
        # The crown bends sideways beyond the brim, with a broad aubergine hatband.
        loft(
            [44, 50, 50, 44, T, L, T],
            0,
            0,
            0,
            [
                (5, 24, 22),
                (7, 23, 21),
                (10, 19, 17, -1, -1),
                (11, 18, 16, -2, -2),
                (14, 13, 12, -5, -4),
                (17, 8, 8, -9, -6),
                (18, 3, 4, -15, -6),
            ],
        )
        box(T, -14, 15, -6, 10, 6, 6, 0, 0, 26, 2)
        orb(43, -18, 12, -6, 5, 5, 5)
        box(50, -13, 15, -6, 2.5, 6.5, 6.5, 0, 0, 26)
        star(0, 8, 11, 5)
        diamond(43, 0, 8, 12, 4, 5)
        stamp(
            [
                "....ss....",
                "....ss....",
                "...sggs...",
                "..sggggs..",
                "ssggwwggss",
                "ssggwwggss",
                "..sggggs..",
                "...sggs...",
                "....ss....",
                "....ss....",
            ],
            {"s": 28, "w": 9, "g": 18, ".": 50},
            5,
            13.4,
            -3,
            9,
            9,
            -90,
        )

        use("right")
        box(20, 0, 3, 0, 3, 31, 3)
        diamond(18, 0, 18, 0, 13, 15, 4)
        diamond(40, 0, 18, 0, 9, 12, 5)
        diamond(43, 0, 19, 0, 6, 9, 6)
    elif k == "reaper":
        orb([49, D, T, T, D], 0, 0, -1, 24, 22, 21)
        stamp(
            [
                "..llllll..",
                ".llllllll.",
                "llwwwwwwll",
                "llwwwwwwll",
                "llkkwwkkll",
                "llkkwwkkll",
                ".llwwwwll.",
                "..lwllwl..",
            ],
            {".": 49, "l": 50, "w": 8, "k": 0},
            0,
            11.3,
            -1,
            11,
            9,
            -90,
        )
        box(50, 0, -1, 5, 21, 19, 10, cut=5)
        box(0, 0, -1, 7, 18, 16, 8, cut=5)
        eyes(42, 0, 11.2, 4, 3, 5, True)
        for s in S:
            spike(8, s * 10, 9, 0, 6, 11, 6, 0, 0, -s * 38)
            box(50, s * 9, 6, 0, 6, 3, 7, 0, 0, -s * 38)
        diamond(gold, 0, 8, 10, 5, 7)
        band(49, -7, 21, 19, 3)
        for s in S:
            box(50, s * 4, 3, -11, 3, 9, 2, 0, 0, s * 35)
        use("right")
        box(10, 0, 4, 0, 3, 35, 3)
        prism(
            8, 0, 17, 0, [(-2, 4), (6, 4), (13, 1), (17, -4), (18, -13), (13, -6), (7, -3), (-2, -2)], 3, side=40
        )
        diamond(42, 0, 18, 2, 6, 8)
    else:
        npc()


def skull(mask=False):
    box(7, 0, 1, 0, 18, 14, 13, cut=3)
    box(8, 0, 2, 1, 18, 13, 13, cut=3)
    box(8, 0, -5, 3, 12, 5, 8, cut=1)
    stamp(
        [
            "aaaaaaaaaaaaaa",
            "awwwwwwwwwwwaa",
            "aaaaaaaaaaaaaa",
            "aakkkaaakkkaaa",
            "akkkkkaakkkkka",
            "akkrkkaakkrkka",
            "akkrkkaakkrkka",
            "aakkkaaakkkaaa",
            "aaaaakkkaaaaaa",
            "aabbbaaaabbbaa",
            "aaaaakaakaaaaa",
        ],
        dict(a=8, b=7, k=0, w=9, r=15),
        0,
        1,
        7.65,
        15,
        12,
    )
    for s in S:
        box(1, s * 2, -6, 7.1, 1.5, 3, 2)
        box(45, s * 8.3, 1, 4, 2, 5, 5, 0, 0, 12 * s)
    if mask:
        band(T, 6, 20, 15, 3)
        box(T, 9, 6, -4, 9, 3, 4, 0, 18, 14)
    else:
        stamp(
            ["wwwwwaaaaa", "wwwwaaaaaa", "aaaaaakkka", "aaaaaakaaa", "aaaakkaaaa", "aaaakaaaaa", "aaaaaaaaaa"],
            dict(w=9, a=8, k=6),
            0,
            8.6,
            1,
            10,
            8,
            -90,
        )


def monster():
    if k in bosses:
        boss()
        return
    if k == "skull":
        joint("head", pos=(0, 8, 0), rot=(-47, 0, 0))
        skull(True)
    elif k == "ghost":
        loft([D, T, L, T], 0, 0, 0, [(3, 3, 3, 0, -6), (11, 14, 13), (17, 17, 15)])
        joint("head", pos=(0, 18, 0), rot=(-42, 0, 0))
        orb([D, T, T, L, T], 0, 0, 0, 22, 19, 19)
        box(43, 0, 0, 3, 18, 15, 14, cut=5)
        eyes(44, 1, 10)
        box(44, 0, -4, 10, 4, 3, 2, cut=1)
        for s in S:
            orb(43, 11 * s, -6, 0, 5, 6, 6)
        for i in range(8):
            a = i * pi / 4
            b = a + pi / 4
            bar(18, (7 * sin(a), 12, 7 * cos(a)), (7 * sin(b), 12, 7 * cos(b)), 2.2)
    elif k in ["skeleton", "archer"]:
        boots(7, 4, 3)
        box(0, 0, 10, 0, 11, 13, 8, cut=2)
        for i in range(3):
            box(8, 0, 7 + i * 3, 0, 11 + i, 1.6, 10)
        band(10, 6, 13, 12, 3)
        box(44, 0, 10, -6, 10, 10, 3, cut=1)
        for i in range(2):
            box(7, 0, 9 + i * 4, -8, 8, 2, 2)
        hands(8, 9, 11, 4)
        joint("head", pos=(0, 21, 0), rot=(-38, 0, 0))
        skull()
        if k == "archer":
            loft(
                [49, 50, 50, 51, 49],
                0,
                0,
                -4,
                [(-7, 16, 12), (0, 22, 17), (7, 20, 18), (11, 12, 12, -3, -2), (12, 2, 2, -11, -5)],
            )
            band(14, 6, 22, 20, 3)
            box(15, 0, 7, 8, 18, 3, 3)
            for s in S:
                box(50, 9 * s, -1, 3, 3, 13, 8, 0, 0, s * 16)
            use("right")
            bow()
            use("body")
            box(10, -3, 12, -6, 7, 14, 6, 0, 0, 38)
            for i in range(2):
                box(15, -10 + i * 4, 17, -8, 3, 9, 3, 0, 0, 37)
        else:
            use("right")
            box(10, 0, 3, 0, 3, 22, 3)
            prism(7, 1, 10, 0, [(-3, -4), (7, -6), (9, 5), (-3, 4)], 4, side=45)
            box(8, 8, 10, 0, 3, 12, 5, 0, 0, -10)
            use("body")
            band(14, 14, 15, 13, 3)
    elif k == "slime":
        joint("head", pos=(0, 9, 0), rot=(-34, 0, 0))
        orb([29, 30, 31, 32, 33], 0, 0, 0, 23, 17, 20)
        box(32, 0, -1, 5.55, 18, 12, 10, cut=4)
        box(33, -4, 4, 10, 5, 2, 2)
        eyes(0, 0, 11, 4, 3, 4)
        box(29, 0, -3, 11, 4, 2, 1)
        for s in S:
            box(61, 7 * s, -2, 10, 3, 2, 1)
            box(30, 3 * s, 10, 0, 4, 8, 4, 0, 0, -s * 59, 1)
        box(33, -5, 5, 8, 5, 2, 3)
    elif k == "bat":
        joint("head", pos=(0, 18, 0), rot=(-39, 0, 0))
        orb([44, 49, 50, 51, 52], 0, 0, 0, 16, 14, 13)
        for s in S:
            spike(50, 6 * s, 6, 0, 7, 12, 6, 0, 0, -s * 21)
            spike(60, 6 * s, 6, 2, 4, 8, 3, 0, 0, -s * 21)
            spike(9, 2 * s, -5, 6, 3, 4, 3, 180)
        eyes(28, 1, 6.7, 3.6, 3, 4, True)
        for s in S:
            joint("right" if s > 0 else "left", pos=(6 * s, 18, 0), rot=(-39, 0, 0))
            path = [(0, 0), (6, 8), (17, 9), (13, 4), (13, -2), (9, 0), (7, -5), (4, -3), (1, -7)]
            prism(51, 0, 0, 0, [(a * s, b) for a, b in path], 3, side=49)
            for j in range(2):
                a, b = path[j : j + 2]
                bar(52, (a[0] * s, a[1], 1), (b[0] * s, b[1], 1), 2.5)
            box(50, 7 * s, 3, 0, 2, 11, 4, 0, 0, 8 * s)
    elif k == "spitter":
        orb([29, 30, 31, 32, 29], 0, 6, 0, 11, 12, 10)
        for s in S:
            orb(32, 8 * s, 4, 0, 12, 5, 8, 0, 25 * s, 25 * s)
        joint("head", pos=(0, 16, 0), rot=(-39, 0, 0))
        for i in range(7):
            a = 2 * pi * i / 7
            box(17, 9 * sin(a), 9 * cos(a), -3, 8, 10, 8, 0, 0, -i * 360 / 7, 3, 16)
        orb([14, 14, 15, 12, 13], 0, 0, 0, 20, 18, 18)
        eyes(0, 3, 10, 4, 3, 5, True)
        for c, r, d in [(10, 11, 9), (13, 12, 12), (0, 8, 14)]:
            box(c, 0, -4, d, r, r, 4, cut=r * 0.26)
        for i in range(3):
            diamond(18, (i - 1) * 5, 7, -3, 4, 6, 4)
    elif k == "boar":
        boots(0, 6, 3, 5)
        orb([10, 10, 20, 21, 20], 0, 11, -4, 21, 18, 23)
        joint("head", pos=(0, 13, 7), rot=(-32, 0, 0))
        orb([10, 20, 21, 22, 20], 0, 0, 0, 23, 18, 18)
        for s in S:
            spike(10, 9 * s, 6, 0, 8, 11, 6, 0, 0, -s * 37)
            spike(8, s * 8, -3, 9, 5, 10, 5, 18, 0, -s * 16)
            box(0, 5 * s, 3, 8, 6, 3, 3, 0, 0, s * 23)
            box(28, 5 * s, 1, 9, 2, 2, 2)
        box(61, 0, -3, 10, 12, 8, 6, cut=2, side=56)
        eyes(19, -3, 13, 3, 2.5, 3)
        for i in range(4):
            spike(10, 0, 9 - i * 1.1, 1 - i * 4, 7, 8, 6, -47)
        use("body")
        for i in range(3):
            box(10, 0, 19, -11 + i * 5, 6, 4, 3, -23)
    elif k == "bombug":
        orb([0, 44, 1, 45, 44], 0, 9, -1, 23, 18, 21)
        for s in S:
            orb([10, 14, 15, 12, 15], s * 6, 12, -2, 12, 14, 19, 0, 0, -s * 15)
            for i in range(2):
                box(0, 7 * s, 18, -6 + 8 * i, 4, 3, 4, cut=1)
            for i in range(3):
                orb(1, 10 * s, 3, i * 6 - 6, 6, 5, 5)
        band(7, 19, 7, 7, 4, -2)
        box(20, 1, 23, -2, 2, 7, 2, 0, 0, -24)
        diamond(18, 3, 26, -2, 6, 8, 6)
        joint("head", pos=(0, 8, 9), rot=(-47, 0, 0))
        box(44, 0, 0, 0, 17, 11, 10, cut=4)
        eyes(18, 1, 5, 4, 3, 4, True)


def npc():
    face(21 if k in ["smith", "monk"] else 63)
    for s in S:
        orb(62, s * 9, -1, 1, 4, 5, 4)
    if k == "builder":
        orb([20, 21, 18, 18, 23], 0, 4, -2, 22, 14, 19)
        band(17, 4, 24, 23, 3, 1)
        box(23, 0, 8, -1, 4, 8, 18, cut=1)
        for s in S:
            box(17, s * 6, 10, 0, 2, 2, 10)
        box(10, 0, 6, 10, 7, 5, 2)
        box(18, 0, 6, 11, 4, 2, 1)
        use("right")
        box(20, 0, 3, 0, 3, 18, 3)
        box(7, 0, 12, 0, 13, 7, 6, cut=1, side=45)
    elif k == "smith":
        orb([10, 0, 1, 2, 1], 0, 5, -3, 21, 13, 18)
        band(14, 4, 23, 19, 4)
        box(10, 0, -7, 6, 18, 11, 8, cut=4)
        for s in S:
            box(20, 3 * s, -4, 11, 9, 4, 3, 0, 0, -s * 14, 1)
            box(0, 5 * s, 8, 7, 10, 9, 6, cut=2)
            box(42, 5 * s, 8, 9, 7, 6, 4, cut=2)
            box(43, 5 * s - 1, 9, 11, 3, 2, 1)
        use("right")
        box(20, 0, 3, 0, 3, 19, 3)
        box(44, 0, 12, 0, 17, 9, 8, cut=2)
        box(7, 0, 12, 0, 5, 10, 9)
    elif k == "healer":
        orb([3, 7, 8, 9, 8], 0, 1, -3, 21, 19, 18)
        for s in S:
            box(8, 9 * s, -3, 3, 4, 12, 8, cut=1)
        box(9, 0, 7, 4, 19, 11, 12, -14, cut=3, side=8)
        for x, y in [(9, 3), (3, 9)]:
            box(15, 0, 8, 10, x, y, 2, -14)
        box(41, 0, 13, 2, 14, 2, 3)
        box(15, 0, 13.7, 3, 7, 1, 2)
        box(15, 0, 13.8, 3, 2, 1, 7)
        use("right")
        orb([14, 59, 60, 57, 61], 0, 5, 0, 9, 10, 9)
        box(18, 0, 11, 0, 5, 4, 5)
    elif k == "monk":
        orb([20, 20, 21, 22, 22], 0, 0, -1, 20, 19, 18)
        for s in S:
            box(8, 4 * s, 2, 9, 6, 2.4, 2, 0, 0, s * 11)
            box(8, 3 * s, -4, 9, 7, 3, 3, 0, 0, -s * 18)
        spike(8, 0, -8, 7, 8, 12, 5, 180)
        diamond(14, 0, 5, 8, 3, 4)
        for i in range(3):
            box(20, (i - 1) * 4, 9, 0, 2, 2, 2)
        use("body")
        for i in range(5):
            orb(10, (i - 2) * 4, 11 + abs(i - 2) * 2, 6, 4, 4, 4)
    elif k == "tailor":
        orb([49, 50, 49, 50, 51], 0, 3, -2, 22, 16, 17)
        orb([54, 55, 60, 57, 60], -2, 8, 0, 25, 10, 22, 0, 0, 13)
        orb(18, -3, 13, 0, 5, 4, 5)
        for s in S:
            box(10, s * 4, -1, 9, 8, 8, 2, cut=2)
            box(63, s * 4, -1, 10, 5, 5, 2, cut=1)
            box(0, s * 4, -1, 11, 2, 4, 1)
        use("right")
        for s in S:
            orb(18, s * 2, 3, 0, 5, 6, 4)
            spike(8, s * 2, 11, 0, 4, 13, 3, 0, 0, -s * 21)


def boss():
    if k == "slimeking":
        loft([49, 55, 59, 14], 0, 0, 0, [(0, 58, 54), (5, 75, 59), (16, 68, 51), (25, 49, 41)], n=12)
        for i in range(12):
            a = i * pi / 6
            orb(8, 32 * sin(a), 14, 25 * cos(a), 11, 9, 10)
        diamond(18, 0, 12, 31, 12, 14, 5)
        diamond(15, 0, 12, 34, 6, 8, 3)
        for s in S:
            joint("right" if s > 0 else "left", pos=(33 * s, 16, 8))
            orb([39, 40, 41, 42, 43], 0, 0, 0, 19, 21, 23)
            box(43, -2, 6, 7, 6, 4, 4)
        joint("head", pos=(0, 34, 0), rot=(-37, 0, 0))
        loft(
            [39, 40, 41, 42, 42, 43],
            0,
            0,
            0,
            [(-24, 48, 39), (-15, 68, 53), (-2, 71, 58), (15, 62, 53), (24, 41, 42)],
            n=12,
        )
        box(42, 0, -3, 17, 49, 32, 23, cut=9, side=41)
        for s in S:
            box(0, s * 11, 0, 29, 8, 12, 4, 0, 0, -s * 14, 2)
            box(9, s * 11 - 1, 3, 31, 3, 4, 2)
            box(44, s * 12, 6, 30, 17, 5, 4, 0, 0, s * 24, 1)
            box(61, 20 * s, -7, 29, 7, 4, 3, cut=1)
            # Sunken coins and trapped bubbles painted into the flanks.
            for i in range(3):
                orb([40, 41, 40][i], s * (30 - i * 2), i * 8 - 5, 10 + i * 2, 7, 8, 7)
                if i != 1:
                    orb(43, s * (31 - i * 2), i * 8 - 3, 12 + i * 2, 3, 3, 4)
            orb(40, s * 21, 14, 17, 12, 11, 9)
            diamond(18, s * 21, 15, 22, 6, 8, 3)
        # Bubbles caught under the king's shiny skin.
        for s in S:
            orb(40, s * 23, 17, -10, 12, 10, 13)
            orb(42, s * 23, 19, -10, 9, 8, 11)
            orb(43, s * 21, 22, -8, 4, 3, 5)
        stamp(
            ["jjjwwwwwwjjj", "jjwwwwwwjjjj", "jwwwwwjjjjjj", "jwwwjjjjjjjj", "jjjjjjjjjjjj"],
            dict(j=42, w=43),
            -9,
            12,
            27,
            12,
            5,
            -18,
        )
        box(0, 0, -10, 29, 14, 9, 3, cut=3)
        box(60, 0, -12, 31, 8, 4, 2, cut=1)
        # The crown is a hollow coronet, individual prongs and inset garnets.
        band(20, 24, 36, 36, 6)
        band(18, 27, 39, 39, 5)
        band(17, 31, 37, 37, 5)
        band(10, 34, 30, 30, 2)
        band(19, 35, 24, 24, 1)
        diamond(14, 0, 36, 0, 14, 17, 3, -90)
        for i in range(8):
            a = pi * i / 4
            spike(18, 16 * sin(a), 38, 16 * cos(a), 13, 19, 10, 9, 45 * i)
            orb(28, 18 * sin(a), 47, 18 * cos(a), 5, 5, 5)
            diamond(15, 18 * sin(a), 31, 18 * cos(a), 6, 8, 6)
        diamond(59, 0, 34, 20, 9, 13, 4)
        box(9, -3, 35, 23, 3, 4, 2)
        joint("fx", "head", pos=(0, -9, 31))
        for i in [-1, 0, 1]:
            orb([39, 40, 41, 42, 43], i * 11, 0, 7 - 3 * abs(i), 10, 10, 11)
    elif k == "morel":
        boots(50, 11, 3)
        loft([49, 50, 55, 57, 63], 0, 0, 0, [(0, 33, 29), (6, 44, 38), (12, 38, 33), (22, 30, 27), (38, 29, 27)])
        for i in range(8):
            a = i * pi / 4
            box(63, 16 * sin(a), 26, 16 * cos(a), 13, 9, 13, 0, 45 * i, 0, 4, 62)
        diamond(58, 0, 25, 23, 10, 11, 3)
        diamond(18, 0, 25, 25, 5, 6, 2)
        for s in S:
            joint("right" if s > 0 else "left", pos=(30 * s, 26, 12))
            bar(62, (-14 * s, 3, -9), (0, -4, -1), 9)
            orb([54, 55, 60, 57, 61], 0, 0, 0, 16, 19, 15)
            for j in range(3):
                orb(63, (j - 1) * 5, 7, 4, 5, 8, 6)
        joint("head", pos=(0, 43, 6), rot=(-54, 0, 0))
        orb([22, 62, 63, 63, 8], 0, -1, 0, 42, 37, 36)
        box(63, 0, -1, 10, 34, 23, 17, cut=7)
        for s in S:
            box(49, 8 * s, 0, 19, 6, 10, 3, 0, 0, -s * 16, 2)
            box(9, 8 * s, 2, 21, 2.5, 3, 1)
            box(54, 10 * s, 5, 19, 13, 4, 3, 0, 0, s * 22)
            box(60, 13 * s, -6, 19, 7, 3, 2, cut=1)
            spike(56, s * 18, 1, 6, 8, 22, 10, 180)
        box(54, 0, -7, 19, 6, 3, 2, cut=1)
        for s in S:
            box(54, 15 * s, 6, 18, 4, 3, 3, 0, 0, s * 29)
            diamond(28, 16 * s, 0, 19, 3, 5, 2)
        # Saucer cap swept back from the eyes. Gills project below a stepped rim.
        joint("cap", "head", pos=(0, 14, -6), rot=(-15, 0, 0))
        loft(
            [62, 56, 14, 59, 15, 12, 13],
            0,
            0,
            0,
            [(-4, 64, 57), (0, 84, 69), (5, 87, 70), (13, 74, 62), (20, 52, 48), (28, 30, 30)],
            n=14,
        )
        for i in range(18):
            a = i * 2 * pi / 18
            box(63 if i % 2 else 23, 30 * sin(a), -3, 24 * cos(a), 5, 6, 18, 0, math.degrees(a), 0, 2)
        for i in range(10):
            a = i * pi / 5
            orb(8 if i % 2 else 28, 31 * sin(a), 13, 26 * cos(a), 11, 8, 10)
        for i in range(6):
            a = i * pi / 3
            orb([14, 60, 62, 63, 8], 19 * sin(a), 23, 19 * cos(a), 10, 7, 11)
        for i in range(5):
            a = i * 2 * pi / 5
            orb([54, 55, 57, 61, 63], 10 * sin(a), 29, 10 * cos(a), 13, 8, 13)
        orb(18, 0, 32, 0, 11, 9, 11)
        joint("fx", pos=(0, 47, 0))
        for i in range(18):
            a = i * 2 * pi / 18
            diamond(28, 40 * sin(a), 0, 40 * cos(a), 7, 11, 7)
    else:
        # Basalt guardian. Furnace opening centred at y=60 (2.5 tiles).
        for s in S:
            box(0, s * 15, 7, 0, 24, 14, 35, cut=5)
            box(5, s * 15, 11, 2, 23, 11, 35, cut=4)
            for i in range(3):
                box(2, s * 15 + (i - 1) * 7, 7, 19, 6, 10, 6, cut=2)
        box(44, 0, 27, 0, 58, 41, 42, cut=10)
        band(17, 21, 62, 48, 5)
        box(1, 0, 32, 13, 48, 27, 27, cut=6)
        joint("core", pos=(0, 32, 28))
        diamond(16, 0, 0, 0, 27, 29, 10, -28)
        diamond(28, 0, 2, 5, 16, 18, 8, -28)
        for s in S:
            joint("right" if s > 0 else "left", pos=(38 * s, 28, 9))
            box(0, 0, 0, 0, 26, 32, 33, cut=5)
            box(17, 0, 6, 0, 29, 7, 35, cut=3)
            box(5, 0, 13, 0, 26, 11, 32, cut=4)
            box(2, 0, 18, 0, 21, 4, 26, cut=2)
            for a in S:
                for b in S:
                    box(7, 8 * a, 20, 10 * b, 3, 2, 3)
            diamond(18, 0, 21, 0, 13, 18, 3, -90)
            for i in range(3):
                box(5, (i - 1) * 8, -6, 16, 7, 17, 9, cut=2)
                box(3, (i - 1) * 8, -3, 20, 7, 8, 4, cut=1)
        joint("head", pos=(0, 57, 0), rot=(-26, 0, 0))
        box(1, 0, 0, 0, 56, 41, 42, cut=8)
        box(5, 0, 12, -1, 58, 22, 42, cut=6, side=2)
        box(2, 0, 21, -1, 44, 8, 34, cut=4)
        for s in S:
            spike(17, s * 26, 17, 0, 13, 26, 14, 0, 0, -s * 33)
            box(18, 12 * s, 6, 21, 18, 7, 4, 0, 0, s * 16, 2)
            box(0, 12 * s, 10, 21, 24, 6, 6, 0, 0, s * 16, 2)
            box(3, 12 * s, 14, 22, 23, 7, 6, 0, 0, s * 16, 2)
            for j in range(3):
                box(10, s * 16, 25, -12 + j * 10, 9, 3, 5)
            for j in range(3):
                box(16, s * 16, 26, -11 + j * 10, 5, 2.5, 2)
        diamond(16, 0, 18, 19, 10, 14, 7, -34)
        diamond(18, 0, 25, 0, 15, 21, 4, -90)
        box(20, 0, -9, 19, 46, 21, 8, cut=4)
        box(0, 0, -10, 22, 43, 24, 7, cut=4)
        box(14, 0, -12, 25, 38, 17, 3, cut=4)
        box(16, 0, -13, 27, 30, 13, 2, cut=4)
        box(28, 0, -12, 28, 22, 7, 2, cut=2)
        joint("jaw", "head", pos=(0, -9, 27))
        box(1, 0, 0, 0, 47, 17, 12, cut=4)
        box(5, 0, -2, 3, 44, 12, 11, cut=3)
        stamp(
            ["bbaaaaaabb", "bbaaaaaabb", "bbabbabbab", "bbabbabbab", "bbabbabbab", "bbaaaaaabb"],
            dict(b=1, a=5),
            0,
            -2,
            8.6,
            19,
            9,
        )
        for s in S:
            spike(23, s * 16, 9, 2, 6, 12, 7)
            box(17, s * 16, -2, 9, 5, 8, 2)
        box(16, 0, 6, 7, 26, 2, 2)
        for i in range(3):
            box(1, (i - 1) * 7, -3, 9, 3, 7, 2)
        joint("fx", "head", pos=(0, -9, 29))
        for s in [-1, 0, 1]:
            spike(16, s * 7, 0, 8, 9, 23, 8, 90, 0, -s * 14)
            spike(28, s * 7, 2, 6, 5, 18, 6, 90, 0, -s * 14)


def penguin():
    orb(44, 0, 11, 0, 21, 20, 18)
    orb(9, 0, 10, 4, 16, 16, 13)
    loft([10, 14, 15, 12], 0, 16, 0, [(-2, 20, 18), (1, 22, 19), (3, 19, 17)])
    bar(15, (-6, 16, -6), (-15, 12, -13), 4)
    bar(18, (-14, 12, -12), (-16, 11, -14), 4)
    boots(17, 5, 2, 3)
    for s in S:
        joint("arm" + str(s), pos=(9 * s, 14, 0))
        orb(45, 2 * s, -4, 0, 6, 14, 7, rz=18 * s)
    joint("mask", pos=(0, 22, 1), rot=(-39, 0, 0))
    orb(44, 0, 0, 0, 22, 17, 18)
    for s in S:
        orb(9, s * 4, -1, 6, 11, 12, 7)
        box(0, s * 4, 0, 10, 3, 3, 1)
        box(0, s * 4, 2, 10, 6, 2, 1, rz=s * 12)
    loft([16, 16, 18, 18], 0, -2, 11, [(-3, 3, 4), (0, 9, 7), (2, 6, 5)], rz=7)
    spike(45, 1, 9, -2, 5, 7, 4, rz=-38)


def snowling():
    orb(8, 0, 9, 0, 23, 18, 21)
    for y in [6, 12]:
        box(44, 0, y, 10.4, 3, 3, 2)
    orb(40, 0, 17, 0, 22, 6, 20)
    box(42, 6, 13, 9, 5, 11, 3, rz=15)
    joint("mask", pos=(-1, 23, 0), rot=(-37, 0, 8))
    orb(9, 0, 0, 0, 22, 18, 19)
    stamp(
        [".##.....##.", ".##.....##.", "...........", "#.........#", "..#.....#..", "....###...."],
        {".": 9, "#": 0},
        0,
        -1,
        9.7,
        16,
        10,
    )
    spike(16, 1, 0, 14, 5, 11, 5, 90, 12)
    loft(
        [44, 45, 7, 44, 46, 45], 0, 6, 0, [(0, 20, 17), (2, 20, 17), (3, 16, 14), (7, 14, 13), (9, 14, 13)], rz=10
    )
    box(7, 8, 12, 0, 9, 2, 3, rz=10)
    box(42, 0, 10, 7, 4, 4, 2, rz=10)
    for s in S:
        joint("arm" + str(s), pos=(9 * s, 14, 0))
        bar(20, (0, 0, 0), (9 * s, 7, 2), 3)
        bar(20, (5 * s, 4, 1), (5 * s, 9, 2), 2)
        orb(14, 9 * s, 7, 2, 6, 6, 6)
    joint("snow")
    orb(48, 0, 0, 0, 12, 12, 12)
    orb(9, 0, 2, 0, 11, 10, 11)


def yeti():
    joint("chef")
    orb(48, 0, 29, 0, 61, 51, 50)
    orb(9, 0, 31, 0, 57, 51, 53)
    # Tomato-splashed apron with striped ties and a steel ladle.
    box(39, 0, 22, 24, 39, 34, 7, -13, cut=5)
    stamp(
        ["..r........", "rrRr.......", ".rr...r....", ".....rrRr..", ".......r...", "...r......."],
        {".": 40, "r": 11, "R": 15},
        0,
        20,
        29,
        32,
        19,
        -13,
    )
    box(14, 0, 22, -1, 60, 7, 52, cut=3)
    for s in S:
        bar(39, (s * 17, 30, 22), (s * 19, 48, 9), 6)
        joint("boot" + str(s), "chef", (s * 19, 8, 7))
        orb(47, 0, 0, 0, 24, 16, 29)
        for i in [-1, 0, 1]:
            orb(48, i * 6, -1, 12, 6, 9, 8)
        use("chef")
        orb(14, s * 8, 23, -26, 16, 12, 10, rz=s * 27)
    bar(44, (-20, 30, 28), (-27, 13, 28), 4)
    orb(7, -27, 12, 28, 13, 14, 8)
    orb(45, -27, 12, 31, 9, 10, 4)
    for s in S:
        joint("arm" + str(s), "chef", (30 * s, 38, 0))
        orb(9, 6 * s, -6, 1, 24, 37, 28, rz=20 * s)
        for i in [-1, 0, 1]:
            spike(8, 6 * s + i * 7, -14, 11, 10, 17, 9, 180)
        orb(46, 10 * s, -22, 7, 26, 23, 26)
        for i in [-1, 0, 1]:
            orb(47, 10 * s + i * 7, -21, 17, 8, 15, 9)
        orb(48, s * 1, -19, 14, 10, 11, 11)
    joint("mask", "chef", (0, 50, 6), (-38, 0, 0))
    orb(48, 0, 0, 0, 62, 45, 52)
    box(46, 0, -2, 23, 49, 33, 11, cut=10)
    for s in S:
        orb(48, s * 30, 2, 0, 11, 15, 12)
        spike(9, s * 24, -8, 22, 13, 29, 12, 180, 0, s * 12)
        box(0, s * 11, 1, 29, 7, 10, 2, cut=1)
        box(28, s * 11, 2, 30, 4, 5, 2)
        box(9, s * 11, 8, 31, 22, 6, 6, rz=s * 18, cut=2)
        spike(9, s * 10, -9, 31, 6, 10, 6)
    box(44, 0, -11, 29, 24, 8, 3, cut=3)
    orb(47, 0, -4, 30, 13, 8, 9)
    for i in range(-2, 3):
        spike(9, i * 7, -17 + abs(i) * 2, 22, 11, 18, 11, 180)
    joint("hat", "mask", (0, 19, -1), (0, 0, -7))
    loft([8, 14, 9, 8], 0, 0, 0, [(0, 39, 38), (8, 39, 38), (17, 37, 35)])
    for i in [-1, 0, 1]:
        orb(9, i * 14, 22 - abs(i) * 3, 0, 24, 23, 39)
    diamond(18, 0, 6, 20, 9, 10, 3)
    joint("ball", pos=(0, 35, 0))
    loft(
        [47, 48, 8, 9, 9, 9, 9, 8],
        0,
        0,
        0,
        [(y, 2 * r, 2 * r) for y, r in [(-35, 10), (-26, 24), (-14, 32), (0, 35), (14, 32), (26, 24), (35, 10)]],
        n=12,
    )
    for i in range(8):
        a = i * pi / 4
        orb(48 if i % 2 else 8, (-1) ** i * 9, 32 * cos(a), 32 * sin(a), 19, 10, 13, i * 45)
    for s in S:
        orb(47, s * 32, 2, 3, 11, 20, 19)
    joint("spray", pos=(0, 10, 0))
    for i in range(8):
        a = i * pi / 4
        orb(9, 53 * sin(a), 0, 53 * cos(a), 11, 11, 11)


def key(y, z, size):
    b = size
    bar(20, (0, y, z), (0, y - 6 * b, z + 13 * b), 4 * b)
    joint("key", pos=(0, y, z), rot=(-64, 0, 0))
    box(18, 0, 0, 0, 7 * b, 5 * b, 4 * b)
    for s in S:
        box(18, s * 5 * b, 0, 0, 9 * b, 10 * b, 3 * b, cut=2 * b, side=21)
        box(10, s * 5 * b, 0, 0, 4 * b, 5 * b, 4 * b, cut=b)


def cogling():
    orb(39, 0, 11, 0, 16, 15, 13)
    box(18, 0, 11, 7, 3, 12, 2)
    boots(20)
    key(26, -21, 1.08)
    joint("mask", pos=(0, 21, 1), rot=(-39, 0, 0))
    box(21, 0, 0, 0, 19, 15, 15, cut=4)
    box(0, 0, 0, 8, 17, 9, 2, cut=2)
    for s in S:
        box(28, s * 4, 0, 9, 3, 5, 1)
    loft([20, 18, 14, 12, 14], 0, 4, 0, [(0, 24, 21), (3, 24, 21), (9, 20, 18), (11, 21, 19)])
    diamond(18, 0, 8, 10, 6, 7, 2)
    for s in S:
        joint("arm" + str(s), pos=(9 * s, 14, 0))
        orb(18, s * 2, 0, 0, 7, 7, 7)
        bar(20, (0, 0, 0), (s * 4, -7, 3), 4)
        orb(0, s * 4, -7, 3, 6, 6, 6)
        box(18, s * 4, -7, 6, 8, 3, 2)
        box(8, s * 4, -7, 12, 5, 2, 11)
        spike(9, s * 4, -7, 19, 5, 5, 2, 90)


def kettle():
    orb(39, 0, 13, 0, 25, 21, 22)
    loft([20, 21, 18, 20], 0, 6, 0, [(-1, 22, 20), (1, 26, 23), (3, 26, 23)])
    for side in S:
        bar(21, (side * 10, 13, -3), (side * 16, 19, -4), 4)
        bar(18, (side * 16, 19, -4), (side * 9, 19, -4), 4)
    joint("burner", pos=(0, 15, 10), rot=(-45, 0, 0))
    box(39, 0, 0, 0, 23, 18, 9, cut=5)
    box(10, 0, -6, 5, 14, 7, 3, cut=2)
    for i in [-1, 0, 1]:
        box(17, i * 4, -6, 7, 2, 5, 2)
    for side in S:
        box(28, side * 6, 3, 5, 4, 5, 3)
        box(0, side * 6, 6, 6, 7, 2, 3, rz=side * 17)
    loft([20, 21, 22, 18, 0], 0, 0, 4, [(0, 7, 7), (6, 4, 4), (10, 7, 7), (12, 8, 8)], 116)
    boots(21, 6)
    joint("lid", pos=(0, 21, -4), rot=(-18, 0, 0))
    loft([20, 18, 40, 41], 0, 0, 0, [(0, 26, 23), (2, 26, 23), (5, 14, 13)])
    orb(18, 0, 6, 0, 7, 7, 7)
    joint("steam", pos=(0, 20, 0))
    for i in range(4):
        for j in range(3):
            r = 13 + j * 7
            orb(
                9 if j < 2 else 8, r * sin(i * pi / 2), j * 2, r * cos(i * pi / 2), 6 + j * 3, 6 + j * 3, 6 + j * 3
            )


def owl():
    slim = k == "tick"
    color, edge, shade = (12, 22, 10) if slim else (40, 42, 39)
    w = 39 if slim else 56
    orb(shade, 0, 24, 0, w, 42, 38)
    for s in S:
        orb(21, s * 11, 6, 5, 17, 12, 21)
        for i in [-1, 0, 1]:
            spike(18, s * 11 + i * 4, 5, 15, 5, 8, 5, 90)
        for i in range(3):
            box(color, s * (12 + i * 3), 23 - i * 3, -15 + i * 3, 15, 31, 9, rz=s * 18, cut=5, side=shade)
    loft([20, 18, 0, 8], 0, 22, 16, [(0, 35, 35), (6, 35, 35), (7, 30, 30)], 62, n=12)
    joint("dial", pos=(0, 26, 23), rot=(-28, 0, 0))
    for i in range(12):
        a = i * pi / 6
        box(10, 12 * sin(a), 12 * cos(a), 1, 2, 4 if i % 3 == 0 else 2, 2, rz=-30 * i)
    bar(0, (0, 0, 2), (-6, 6, 2), 3)
    bar(0, (0, 0, 2), (7, 4, 2), 3)
    diamond(15, 0, 0, 4, 6, 6)
    key(44, -29, 1.75)
    joint("mask", pos=(0, 47, 1), rot=(-33, 0, 0))
    width = 44 if slim else 55
    orb(color, 0, 0, 0, width, 33, 39)
    for s in S:
        spike(shade, s * (width / 2 - 4), 13, 0, 14, 25 if slim else 16, 16, rz=-s * 23)
        spike(18, s * (width / 2 - 3), 15, 4, 8, 20 if slim else 13, 9, rz=-s * 23)
        orb(18, s * 11, -1, 16, 23, 24, 12)
        orb(0, s * 11, -1, 20, 17, 18, 9)
        box(edge, s * 12, 8, 23, 27, 6, 6, rz=s * (24 if slim else 12), cut=2)
        for i in range(2):
            spike(edge, s * (width / 2 - 2 + i * 2), -6 + i * 6, 11, 10, 15, 9, 180, 0, s * 32)
    spike(18, 0, -6, 25, 11, 14, 10, 155)
    diamond(18, 0, 10, 20, 10, 13, 6)
    if slim:
        loft([10, 14, 15, 12], 0, 14, 0, [(0, 10, 24), (11, 9, 20, 0, -4), (18, 6, 12, 0, -16)])
    else:
        loft([20, 18, 40, 18], 0, 12, 0, [(0, 43, 30), (4, 40, 29), (9, 17, 18)])
        orb(18, 0, 22, 0, 10, 9, 10)
    joint("lights", "mask")
    for s in S:
        box(28 if slim else 43, s * 11, -1, 25, 6 if slim else 9, 10, 2, cut=2)
        box(9, s * 11 - 1, 2, 26, 3, 3, 1)
    for s in S:
        joint("arm" + str(s), pos=(s * (w / 2 + 2), 32, 1))
        orb(18, 0, 0, 0, 17, 16, 19)
        for i in range(3):
            spike(color, s * (3 + i * 2), -9 - i * 2, -i * 5, 15, 26, 13, 180, 0, s * 15)
        orb(shade, s * 3, -12, 9, 15, 14, 16)
        if s < 0:
            continue
        joint("weapon", "arm1", (5, -12, 12), (-18, 0, -24))
        box(21, 0, 5, 0, 5, 41, 5)
        orb(18, 0, -14, 0, 9, 9, 9)
        if slim:
            box(18, 0, 10, 0, 21, 5, 6, cut=2)
            prism(18, 0, 11, 0, [(-4, 0), (-4, 17), (-10, 17), (0, 46), (10, 17), (4, 17), (4, 0)], 6, side=20)
            diamond(10, 0, 33, 4, 10, 20, 3)
        else:
            loft([20, 18, 21, 18, 23], 0, 21, 0, [(-14, 31, 31), (-9, 31, 31), (-4, 23, 23), (10, 19, 19)], 90)
            box(10, 0, 21, 11, 14, 14, 3, cut=4)
            diamond(42, 0, 21, 13, 9, 10, 3)


def expansion_pose(n, state, t):
    x, y, z = parts[n][1]
    rx, ry, rz = parts[n][2]
    sx = sy = sz = 1
    s = -1 if n.endswith("-1") else 1
    wave = sin(t * 2 * pi)
    step = wave if state.endswith("move") else 0
    bob = wave if state.endswith("idle") else 0
    wind = (0.32 + 0.68 * sin(t * pi / 2)) if state == "windup" else 0
    curl = (0.32 + 0.68 * sin(t * pi / 2)) if state == "windup2" else 0
    fire = state == "attack"
    rush = state == "attack2"
    stun = state == "stun"
    slam = min(1, t * 5) * max(0, min(1, (1 - t) * 2)) if fire else 0
    lift = wind + max(0, 1 - t * 5) * fire
    spin = k == "cogling" and fire or k == "tock" and rush
    if n == "body":
        y = abs(step) * 2
        sy = 1 + 0.028 * bob - 0.08 * wind
        rz = -5 * step
        if k == "penguin":
            rx = -16 * wind - 14 * stun
            if fire:
                rx = 88 + 3 * wave
                y = 10
                z = -14
                sz = 0.84
            if stun:
                sy = 0.69
                rz = 9 * wave
        if k == "snowling":
            rx = -18 * lift + 25 * slam
        if k == "kettle":
            sx = sz = 1 + 0.22 * wind
            sy += 0.22 * wind - 0.16 * slam
        if k == "yeti":
            rx = -9 * lift + 10 * slam
            sy = 1 + 0.12 * lift - 0.21 * slam - 0.34 * curl - 0.27 * stun + 0.018 * bob
            sx = sz = 1 + 0.1 * curl
        if k in ["tick", "tock", "cogling"]:
            ry = 1080 * t if spin else -35 * wind
            rx = 13 * stun + 14 * (curl + rush) * (k == "tick")
            sy -= 0.29 * stun
    if n == "mask":
        rz += bob * 3 - step * 4
        if k == "penguin" and fire:
            rx = -105
        if k == "penguin" and stun:
            rz += 16 * wave
        if k in ["tick", "tock", "cogling"]:
            rx += 55 * stun
        if k == "yeti":
            rx += 34 * curl + 16 * stun
    if n == "key":
        rz = 0 if stun else 720 * t if wind or curl else 30 * wave
    if n == "lights" and stun:
        sx = sy = sz = 0.001
    if n == "chef" and rush:
        sx = sy = sz = 0.001
    if n.startswith("boot"):
        z += 21 * stun + 6 * step * s
        y += 4 * max(0, step * s)
        rx -= 25 * stun
    if n == "hat":
        rz += 58 * stun + 6 * step
    if n == "ball":
        sx = sy = sz = 1 if rush else 0.001
        rx = 1440 * t
    if n == "spray":
        sx = sz = 0.8 + t if fire and 0.17 < t < 0.68 else 0.001
        sy = 1 if sx > 0.01 else 0.001
        y += 18 * sin((t - 0.17) * 2 * pi)
    if n == "lid":
        y += wind * (2 + 2 * sin(12 * pi * t)) + fire * (13 + 2 * wave)
        rz = wind * 14 * sin(14 * pi * t) + fire * 15 * wave
    if n == "steam":
        sx = sz = 1 + 0.15 * sin(6 * pi * t) if fire else 0.001
        sy = 1 if fire else 0.001
    if n == "snow":
        sx = sy = sz = lift if wind else 1 if fire and t < 0.21 else 0.001
        y = 38 + 5 * wind - 10 * slam
        z = 6 + 25 * slam
    if n.startswith("arm"):
        z -= step * 4 * s
        if k == "penguin":
            rz = s * (66 * wind + 83 * fire + 9 * step - 16 * stun)
            x += s * 4 * fire
        if k == "snowling":
            y += 15 * lift + 6 * slam
            x -= s * 2 * lift
            rz = s * 64 * lift
            rx = 79 * slam
            z += 5 * lift + 12 * slam
        if k == "yeti":
            rz = s * (157 * lift - 66 * curl - 20 * stun)
            rx = -32 * slam
            y += 15 * lift - 10 * slam
            x += s * (12 * lift - 8 * curl)
            z += 20 * (slam + curl)
        if k == "cogling":
            rx = 64 * wind - 35 * spin
            rz = s * (52 * spin + 22 * wind)
            ry = s * 78 * spin
        if k in ["tick", "tock"]:
            rz = s * (65 * spin + 48 * curl * (k == "tock"))
            rx = -22 * stun
            if s > 0:
                y += 16 * slam - 8 * lift if k == "tick" else 27 * lift + 3 * slam
                x += 8 * (slam + lift) + 8 * spin
                z += 13 * slam
    if n == "weapon":
        if k == "tick":
            rx += 88 * (curl + rush) + 38 * lift - 18 * slam
            rz += 24 * (curl + rush) + 11 * slam
        else:
            rx += 114 * slam - 31 * lift
            rz -= 118 * spin + 78 * curl
        rx += 47 * stun
    if n == "dizzy":
        sx = sy = sz = 1 if stun and k not in ["tick", "tock"] else 0.001
        ry = t * 360
        y *= 0.8
        if k == "penguin":
            y = 30
            z = 5
            sx *= 1.4
            sy *= 1.4
            sz *= 1.4
        if k == "yeti":
            sx *= 2.6
            sy *= 2.6
            sz *= 2.6
            y = 84
            z = 6
    # The free wing cranks a stopped twin's key while its own clock races.
    if k in ["tick", "tock"] and state == "skill":
        if n == "arm-1":
            rx = -64
            z += 19
            x += 10 + 6 * cos(6 * pi * t)
            y += 6 * sin(6 * pi * t)
        if n == "dial":
            rz = -1080 * t
        if n == "key":
            rz = 1080 * t
        if n == "body":
            rx = 7 + 3 * sin(6 * pi * t)
    return x, y, z, rx, ry, rz, sx, sy, sz


def bard():
    torso(T)
    hands(skin, 10, 11, 9)
    joint("cape", pos=(0, 17, -5), rot=(40, 0, 0))
    box(T, 0, -8, -2, 17, 17, 4, cut=4)
    box(18, 0, -14, -4, 15, 2, 2)
    stamp(
        ["...###", "...#.#", "...#..", "..##..", ".###..", ".##..."], {".": 19, "#": 28}, 0, -8, -4.2, 9, 9, ry=180
    )
    joint("head", pos=(0, 23, 1), rot=(-40, 0, 0))
    orb(20, 0, 0, -1, 22, 20, 18)
    face()
    box(10, 0, -4, 9, 4, 2, 1, cut=0.5)
    for s in S:
        orb(21, s * 9, 1, 5, 5, 10, 7)
        orb(18, s * 10, -4, 6, 3, 4, 3)
    loft(
        [D, D, T, T, L, T],
        0,
        4,
        0,
        [(0, 22, 19), (3, 24, 21), (5, 32, 24, -2), (10, 32, 24, -4), (14, 20, 17, -5)],
        rz=8,
    )
    orb(18, -6, 17, 0, 5, 4, 5)
    joint("plume", "head", (10, 7, 6), (0, 0, -53))
    prism(
        9,
        0,
        0,
        0,
        [(0, 0), (-4, 8), (-4, 16), (-1, 14), (-3, 18), (1, 24), (5, 16), (4, 10), (2, 9), (4, 8)],
        3,
        side=8,
    )
    bar(18, (0, 0, 2), (0, 17, 2), 1.7)
    orb(18, 0, 0, 2, 6, 6, 4)
    joint("lute", pos=(-8, 11, 14), rot=(-28, 0, -79))
    orb(10, 0, 0, 0, 16, 19, 8)
    orb(18, 0, 0, 2, 16, 18, 6)
    box(22, 0, 0, 5, 13, 15, 2, cut=4)
    box(10, 0, 16, 2, 5, 22, 5)
    box(20, 0, 25, 2, 7, 8, 5, cut=2)
    for s in S:
        for i in (23, 27):
            orb(18, s * 4, i, 2, 3, 3, 3)
    orb(0, 0, 2, 6, 9, 9, 2)
    for s in S:
        bar(28, (s, -4, 7), (s, 23, 5), 1)
    box(10, 0, -4, 7, 8, 2, 2)
    joint("grip", "lute", (2, 15, 3))
    orb(skin, 0, 0, 0, 6, 6, 6)
    joint("pick", "lute", (0, 2, 8))
    orb(skin, 0, 0, 0, 6, 5, 5)
    joint("notes")
    for s in S:
        orb(209, 16 * s, 0, 0, 6, 5, 4)
        box(209, 16 * s + 2, 4, 0, 2, 9, 2)
        box(209, 16 * s + 4, 8, 0, 5, 3, 2)


def barkeep():
    orb(14, 0, 13, 0, 25, 20, 20)
    box(9, 0, 11, 10, 17, 16, 4, -18, cut=3)
    box(20, 0, 10, 13, 16, 3, 2, -18)
    boots(20, 6)
    joint("head", pos=(0, 24, 0), rot=(-38, 0, 0))
    orb(21, 0, 0, -1, 25, 21, 21)
    face()
    orb(62, 0, -2, 10, 6, 5, 4)
    for s in S:
        orb(10, s * 5, -5, 10, 12, 5, 5, rz=-s * 16)
        orb(20, s * 10, 3, 5, 6, 12, 8)
    orb(20, 0, 9, -4, 13, 10, 12)
    hands(skin, 13, 14, 6)
    joint("mug", pos=(16, 18, 9))
    loft([20, 18, 21, 18, 9], 0, 0, 0, [(-6, 11, 10), (-4, 11, 10), (4, 11, 10), (6, 11, 10)])
    for i in [-1, 0, 1]:
        orb(9, i * 3, 6, 0, 5, 5, 8)
    box(9, 3, 3, 5, 3, 7, 2)
    for a, b in [((4, -3, 0), (9, -3, 0)), ((9, -3, 0), (9, 4, 0)), ((9, 4, 0), (4, 4, 0))]:
        bar(18, a, b, 2)


def crustacean():
    big = k == "hermit"
    b = 2.55 if big else 1
    joint("pinch", pos=(0, 0, 0))
    orb(15, 0, 8, 2, 23, 13, 16)
    orb(13, 0, 6, 7, 18, 8, 10)
    for s in S:
        for i in range(3):
            joint("leg" + str(i) + "_" + str(s), "pinch", (s * 8, 6, 6 - i * 7))
            bar(11, (0, 0, 0), (s * 7, 0, 1 - i), 3)
            bar(12, (s * 7, 0, 1 - i), (s * 9, -5, 3 - i * 2), 3)
        joint("elbow" + str(s), "pinch", (s * 8, 9, 4))
        box(11, 0, 0, 0, 5, 1, 5, cut=0.4)
        size = 1.13 if s > 0 else 0.55
        joint("pincer" + str(s), "pinch", (s * 17, 10, 12), (-40, 0, -s * 20))
        orb(14, 0, 0, 0, 13 * size, 12 * size, 9 * size)
        for j in S:
            joint("jaw" + str(s) + "_" + str(j), "pincer" + str(s), (j * 3 * size, 2, 0))
            prism(
                12,
                0,
                0,
                0,
                [
                    (j * x * size, y * size)
                    for x, y in [(-2, -2), (4, -1), (5, 5), (3, 10), (-1, 13), (-1, 6), (-3, 5), (-1, 3)]
                ],
                7 * size,
                side=11,
            )
            spike(63, 0, 11 * size, 0, 5 * size, 6 * size, 6 * size, rz=j * 26)
    joint("peepers", pos=(0, 15 * b, 10 * b), rot=(-39, 0, 0))
    for s in S:
        box(11, s * 5 * b, 0, 0, 7 * b, 12 * b, 6 * b, cut=2 * b)
        box(9, s * 5 * b, 1 * b, 3 * b, 6 * b, 8 * b, 3 * b, cut=2 * b)
        box(0, s * 4.5 * b, 1 * b, 5 * b, 3 * b, 5 * b, 2 * b)
        if big:
            box(10, s * 6 * b, 5 * b, 5 * b, 10 * b, 3 * b, 3 * b, rz=s * 16)
    if not big:
        return
    joint("wreck", pos=(0, 0, -12))
    loft(
        [10, 20, 21, 10, 20, 18, 20],
        0,
        0,
        0,
        [(8, 45, 43), (22, 60, 55), (27, 66, 58), (33, 70, 61), (51, 71, 63), (55, 74, 65)],
        rz=-6,
    )
    for s in S:
        for i in [-1, 0, 1]:
            box(18, s * 35, 39, 14 * i, 6, 13, 11, cut=2)
            box(44, s * 38, 39, 14 * i, 3, 8, 7)
        bar(21, (s * 10, 55, -18), (s * 35, 68, -23), 5)
        spike(18, s * 35, 69, -23, 7, 9, 7)
    box(20, 0, 44, -32, 60, 21, 13, rz=-5, cut=3)
    for i in range(-2, 3):
        box(10, i * 11, 44 - i, -38, 11, 18, 6, cut=2)
        box(18, i * 11, 44 - i, -42, 9, 14, 4, cut=2)
        box(47, i * 11, 44 - i, -45, 6, 10, 3)
    box(10, 0, 55, -18, 63, 11, 6, rz=-6)
    box(18, 0, 61, -18, 66, 3, 8, rz=-6)
    box(20, 0, 70, -29, 6, 39, 6)
    orb(18, 0, 90, -29, 8, 8, 8)
    joint("flag", "wreck", (0, 79, -29), (-38, 0, 0))
    prism(14, 0, 0, 0, [(1, -10), (30, -10), (24, 0), (32, 10), (1, 10)], 3)
    for s in S:
        stamp(
            ["..###..", ".#####.", ".#.#.#.", ".#####.", "..#.#.."],
            {".": 14, "#": 9},
            13,
            0,
            s * 2,
            16,
            13,
            ry=90 - 90 * s,
        )
    use("wreck")
    for i in range(4):
        box(21 if i % 2 else 22, 0, 55, 3 + i * 5, 67, 2, 4, rz=-6)
    for s in S:
        orb(10, s * 20, 60, 0, 13, 11, 12)
        box(18, s * 20, 64, 0, 12, 4, 10)
        orb(0, s * 20, 66, 0, 7, 3, 7)
    bar(18, (-23, 65, -17), (-3, 78, -29), 2)


def puffer():
    boots(16)
    joint("fish", pos=(0, 14, 0), rot=(-38, 0, 0))
    orb(18, 0, 0, 0, 24, 23, 22)
    orb(63, 0, -4, 5, 21, 15, 14)
    for s in S:
        orb(16, s * 12, 0, 0, 9, 5, 10, rz=s * 26)
        orb(9, s * 5, 3, 10, 7, 9, 5)
        box(0, s * 5, 3, 13, 3, 5, 2)
        orb(16, s * 3, 0, -12, 7, 12, 7, rz=s * 23)
        for i in [0, 1]:
            orb(20, s * (5 + 4 * i), 8, 4, 3, 4, 4)
    orb(60, 0, -3, 13, 8, 6, 4)
    orb(10, 0, -3, 15, 4, 3, 2)
    joint("spines", "fish")
    for i in range(10):
        a = i * pi / 5
        spike(11, 13 * sin(a), 13 * cos(a), 0, 5, 10, 5, rz=-36 * i)
    for i in range(6):
        a = i * pi / 3
        spike(16, 10 * sin(a), 10 * cos(a), 7, 4, 7, 4, 38, 0, -60 * i)


def boo():
    joint("sheet", pos=(0, 16, 0), rot=(-46, 0, 0))
    loft([52, 48, 9, 9, 9], 0, 0, 0, [(-10, 26, 19), (-6, 21, 18), (4, 21, 18), (10, 13, 12)])
    for i in range(-2, 3):
        spike(48, i * 5, -10, 5, 7, 8, 7, 180)
    for s in S:
        use("sheet")
        box(44, 4 * s, 1, 9, 4, 7, 2, cut=1)
        box(57, 7 * s, -3, 9, 3, 2, 2)
        joint("mitten" + str(s), "sheet", (14 * s, -3, 7))
        orb(46, 0, 0, 0, 9, 11, 8)
        orb(9, 0, 1, 2, 7, 9, 7)
    use("sheet")
    box(45, 0, -4, 9, 3, 3, 2)
    spike(9, 3, 10, -1, 9, 8, 8, rz=-34)


def candle():
    boots(20)
    loft([10, 18, 21, 18, 21, 18], 0, 0, 0, [(4, 17, 15), (7, 17, 15), (11, 9, 9), (17, 10, 10), (19, 15, 15)])
    for i in [-1, 0, 1]:
        x = i * 15
        y = 24 - 10 * abs(i)
        if i:
            bar(18, (0, 10, 0), (x, 14, 0), 4)
        orb(21, x, y - 3, 0, 11, 5, 11)
        box(63, x, y + 1, 0, 8, 10, 8, cut=1)
        box(9, x, y + 4, 0, 9, 4, 9, cut=1)
        box(9, x + 2, y + 1, 4, 3, 8, 2)
        joint("flame" + str(i), pos=(x, y + 8, 0))
        orb(16, 0, 0, 0, 8, 9, 8)
        spike(15, 1, 5, 0, 7, 11, 7, rz=-17)
        orb(28, 0, 1, 3, 5, 7, 5)
        use("body")
    box(10, 0, 15, 8, 16, 12, 7, -43, cut=4)
    for s in S:
        box(28, 4 * s, 16, 12, 3, 5, 3, -43, 0, s * 14)
    joint("fire", pos=(0, 12, 10))
    for i in range(4):
        orb(16, 0, 0, 5 + i * 6, 8 + i * 2, 9 + i, 10)
        spike(18, 0, 4, 7 + i * 6, 7 + i, 12, 9, 60)


def countess():
    joint("gown")
    loft(
        [44, 52, 53, 50, 52, 50, 18],
        0,
        0,
        0,
        [(3, 68, 58), (8, 74, 65), (13, 71, 62), (21, 55, 47), (32, 31, 30), (44, 25, 24)],
    )
    for i in range(12):
        a = i * pi / 6
        spike(53 if i % 2 else 52, 25 * sin(a), 19, 22 * cos(a), 16, 34, 15, -28, 30 * i)
        diamond(18, 33 * sin(a), 12, 29 * cos(a), 6, 9, 6)
    prism(60, 0, 24, 19, [(-18, -17), (0, 14), (18, -17), (0, -11)], 5, -40)
    diamond(18, 0, 20, 28, 9, 12, 5, -40)
    orb(58, 0, 44, 0, 35, 22, 30)
    diamond(18, 0, 43, 16, 12, 17, 6, -24)
    diamond(42, 0, 44, 19, 7, 10, 5, -24)
    joint("head", pos=(0, 62, 1), rot=(-39, 0, 0))
    orb(53, 0, 1, -5, 50, 41, 44)
    box(43, 0, -1, 9, 36, 32, 22, cut=10)
    for s in S:
        for i in range(3):
            orb(52, s * (21 + i), 7 - 9 * i, 6 + i * 2, 16, 18, 18)
        box(44, s * 8, 0, 21, 5, 9, 3, cut=2)
        box(44, s * 9, 4, 21, 10, 3, 3, rz=s * 15)
        box(57, s * 12, -6, 20, 6, 3, 3)
        diamond(18, s * 21, -16, 17, 7, 12, 7)
        orb(53, s * 11, 13, 16, 25, 13, 12, rz=s * 18)
        spike(18, s * 12, 20, 10, 10, 17, 8, rz=-s * 20)
    box(58, 0, -8, 21, 6, 3, 2)
    box(18, 0, 15, 16, 31, 5, 7, cut=2)
    diamond(18, 0, 21, 16, 15, 22, 8)
    diamond(60, 0, 21, 21, 8, 13, 4)
    for s in S:
        joint("sleeve" + str(s), pos=(s * 20, 44, 1))
        orb(60, 0, 0, 0, 19, 20, 22)
        orb(52, s * 6, -8, 6, 14, 21, 15, rz=s * 26)
        orb(43, s * 10, -15, 13, 12, 12, 12)
    joint("mirror", "sleeve1", (12, -15, 15), (-34, 0, -21))
    box(18, 0, 9, 0, 5, 32, 5)
    diamond(60, 0, -8, 0, 9, 12, 8)
    orb(18, 0, 26, 0, 26, 32, 9)
    box(44, 0, 26, 5, 21, 26, 4, cut=7)
    box(48, 0, 26, 7, 17, 22, 3, cut=6)
    bar(9, (-6, 24, 9), (3, 33, 9), 3)
    bar(9, (-2, 20, 9), (5, 27, 9), 2)
    diamond(60, 0, 26, -5, 13, 20, 5)
    diamond(18, 0, 42, 0, 9, 12, 6)
    joint("rays", pos=(0, 28, 6))
    for i in range(-3, 4):
        a = i * pi / 7
        diamond(253, 54 * sin(a), 0, 54 * cos(a), 8, 14, 6, -40)


def crossroads_pose(n, state, t, base):
    x, y, z, rx, ry, rz, sx, sy, sz = base
    s = -1 if n.endswith("-1") else 1
    wave = sin(t * 2 * pi)
    step = wave if state.endswith("move") else 0
    bob = wave if state.endswith("idle") else 0
    wind = (0.38 + 0.62 * sin(pi * t / 2)) if state == "windup" else 0
    brace = (0.38 + 0.62 * sin(pi * t / 2)) if state == "windup2" else 0
    fire = state == "attack"
    rush = state == "attack2"
    skill = state == "skill"
    snap = min(1, t * 6) * min(1, 2 * (1 - t)) if fire else 0
    lift = wind + max(0, 1 - 6 * t) * fire
    if n == "body" and state not in ["dead", "held", "thrown", "dodge"]:
        if k in ["crab", "hermit"]:
            rx = 0
            rz = 3 * step - 7 * brace + 5 * rush
            x = 2 * step
            sy = 1 + 0.025 * bob - 0.09 * wind - 0.13 * brace
            sx = sz = 1
            z = 4 * snap
        if k == "countess":
            rx = 14 * rush - 8 * brace
            y = 4 + 3 * bob + 5 * skill
            ry = -42 * wind + (120 * min(t * 1.5, 1) - 48) * fire
            sy = 1 - 0.08 * brace
        if k == "boo":
            y = 3 + 2 * bob + abs(step) * 2
            rx = 7 * step
        if k == "puffer" and skill:
            sx = sy = sz = 1
            rx = 0
        if k == "bard" and skill:
            y += 6 * sin(pi * t)
            rx = -13
            rz = 8
    if k == "bard":
        strum = state.startswith("attack")
        combo = int(state[-1]) if strum else 0
        beat = sin(pi * min(1, t * 1.6))
        carrying = state.startswith("carry") or state in ["held", "thrown"]
        if n in ["left", "right"] and not carrying:
            sx = sy = sz = 0.001
        if n in ["grip", "pick"] and carrying:
            sx = sy = sz = 0.001
        if n == "plume":
            rz += 9 * bob + 14 * step + 20 * strum * beat
        if n == "lute":
            rz += strum * (11 + combo * 6) * beat + skill * 58
            y += step * 2 + skill * 12 + strum * beat * 3
            x += skill * 22
            z += 4 * strum * beat
            if state.startswith("carry") or state in ["held", "thrown"]:
                x, y, z, rx, rz = 8, 12, -12, 35, 55
        if n == "pick":
            x -= 6
            y += (1 - 2 * beat) * 6 * (-1) ** combo if strum else 7 * sin(t * 6 * pi) * skill
        if n == "notes":
            sx = sy = sz = (1 if skill else 0.7) if (strum or skill) and 0.1 < t < 0.85 else 0.001
            y = 17 + 16 * t
            z = 12 + 13 * t
            rx = -43
            rz = wave * 19
    if n == "mug":
        rx = -6
        rz = -9
        y += 2 * bob
    if k in ["crab", "hermit"]:
        big = k == "hermit"
        if n == "pinch":
            sx = sy = sz = 0.001 if big and skill else 2.55 if big else 1
        if n.startswith("leg"):
            stride = sin(t * pi * 4 + int(n[3]) * pi) * s if step or rush else 0
            x += stride * 2
            y += max(0, stride) * 3
        if n.startswith(("pincer", "elbow")):
            # A telescoping arm keeps the claw attached through snaps and lifts.
            end = Vector((s * (17 + 4 * (brace + rush)), 10, 12))
            if s == 1:
                end += Vector((4 * lift - 14 * skill, 12 * lift - 4 * snap + 22 * skill, 9 * snap - 9 * skill))
            if n.startswith("elbow"):
                start = Vector((x, y, z))
                x, y, z = (start + end) * 0.5
                axis = end - start
                sy = axis.length
                rx = math.degrees(math.acos(axis.y / sy))
                ry = math.degrees(math.atan2(axis.x, axis.z))
            else:
                x, y, z = end
                rz -= s * 44 * rush
                if s == 1:
                    rx += 5 * snap - 12 * skill
                    rz += 24 * lift + 21 * skill
        if n.startswith("jaw1"):
            rz -= s * (15 + 36 * lift - 25 * snap + 10 * skill)
        if n == "flag":
            ry += 13 * wave
            rz += 9 * step
        if big and skill and n == "wreck":
            y -= 8
        if big and skill and n == "peepers":
            y = 12
            z = 22
    if n == "fish":
        sx = sy = sz = 1.45 if skill else 1 + 0.04 * bob
        y += 6 * skill
        rz = 7 * step
    if n == "spines":
        sx = sy = sz = 1 if skill else 0.001
    if n == "sheet":
        rz += 5 * bob + 7 * step
    if n.startswith("mitten"):
        if skill:
            x = s * 4
            y = 1
            z = 13
            rz = s * 12
        else:
            z += 4 + 3 * s * step
            y += 3 * bob
    if n.startswith("flame"):
        rz = 14 * sin(t * 4 * pi + x)
        sy = 1 + 0.16 * sin(t * 6 * pi + x) + wind * 0.6
    if n == "fire":
        sx = sy = sz = 0.7 + 0.25 * sin(pi * t) if fire else 0.001
    if n == "head" and k == "countess":
        ry = -0.6 * (-42 * wind + (120 * min(t * 1.5, 1) - 48) * fire)
    if n == "gown":
        sx = 1 + 0.24 * rush + 0.09 * skill - 0.2 * brace
        sz = 1 + 0.42 * rush
        z -= 12 * rush
        ry = 10 * bob + 20 * step + 38 * snap
    if n.startswith("sleeve"):
        rz = s * (74 * skill + 36 * wind + 42 * snap)
        z += 17 * rush + 15 * snap
        x += s * 9 * skill
    if n == "mirror":
        rz -= 68 * snap + 64 * skill + 52 * wind
        rx += 104 * rush - 15 * snap
    if n == "rays":
        sx = sz = (0.8 + t * 0.35) if fire or skill else 0.001
        sy = 1 if fire or skill else 0.001
        ry = -50 + 100 * t
    return x, y, z, rx, ry, rz, sx, sy, sz


def setup():
    if k in crossroads:
        {
            "bard": bard,
            "barkeep": barkeep,
            "crab": crustacean,
            "hermit": crustacean,
            "puffer": puffer,
            "boo": boo,
            "candle": candle,
            "countess": countess,
        }[k]()
    elif k in expansion:
        {
            "penguin": penguin,
            "snowling": snowling,
            "cogling": cogling,
            "kettle": kettle,
            "yeti": yeti,
            "tick": owl,
            "tock": owl,
        }[k]()
    elif k in heroes + people:
        humanoid()
    else:
        monster()
    joint("dizzy", pos=(0, heights[k] * 24, 0))
    for i in range(3):
        a = 2 * pi * i / 3
        diamond(18, 12 * sin(a), 0, 12 * cos(a), 4, 6, 3)
    if k in ["knight", "reaper", "skeleton"]:
        joint("trail", pos=(0, 15, 0))
        for i in range(16):
            a, b = i * 0.12, (i + 1) * 0.12
            poly(209, [(r * sin(t), 0, r * cos(t)) for t, r in [(a, 26), (a, 30), (b, 30), (b, 26)]])
    if k == "mage":
        joint("fx")
        for i in range(8):
            a = pi * i / 4
            diamond(43, 20 * sin(a), 6, 20 * cos(a), 5, 13, 5)
    if k == "ranger":
        joint("fx", pos=(0, 12, 4))
        for s in S:
            box(18, 5 * s, 0, 9, 2, 2, 16, 0, 19 * s)
            spike(28, 8 * s, 0, 18, 4, 6, 4, 90, 19 * s)


def pose(n, state, t, time):
    _, p, r, *_ = parts[n]
    x, y, z = p
    rx, ry, rz = r
    sx = sy = sz = 1
    move = state.endswith("move")
    hit = state.startswith("attack") or state in ["skill", "secondary"]
    alt = state == "secondary" or (k not in heroes and state == "attack2")
    wind = state.startswith("windup")
    prep = (0.42 + 0.58 * sin(t * pi / 2)) if wind else 0
    punch = sin(pi * (0.2 + 0.8 * t)) ** 2 if hit else 0
    step = sin(2 * pi * t) if move else 0
    bob = sin(2 * pi * t) if state.endswith("idle") else 0
    carry = state.startswith("carry")
    held = state == "held"
    stun = state == "stun"
    flap = sin(2 * pi * t)
    slash = k in ["knight", "reaper", "skeleton"] and hit and not alt and state != "skill"
    direction = -1 if state == "attack1" else 1
    sweep = min(1, max(0, (t - 0.09) / 0.51))
    ang = (
        direction * (80 - 177 * (1 - (1 - sweep) ** 2)) * (1.28 if k in heroes and state == "attack2" else 1)
        if slash
        else 0
    )
    if n == "body":
        sy = 1 + 0.028 * bob + 0.062 * abs(step) - 0.19 * prep + 0.105 * punch
        sx = sz = 1 + 0.53 * (1 - sy)
        y = 2.75 * abs(step)
        rz = -6 * step
        rx = 9 * move - 17 * prep + 15 * punch
        ry = ang * 0.4
        if held:
            rz = 18 * flap
        if stun:
            rx = 20
            rz = 12 * flap
        if state == "dead":
            sy = max(0.045, 1 - t * 1.22)
            sx = sz = 1 + t * 0.34
        if state in ["thrown", "dodge"]:
            rx = 360 * t
            y += 14 * (1 - cos(t * 2 * pi))
            z = -14 * sin(t * 2 * pi)
        if state == "skill":
            if k == "reaper":
                ry = -360 * t
            if k == "knight":
                rx = -37 + 76 * sweep
        if k == "boar":
            rx += 26 * prep
        if k in ["slime", "slimeking"]:
            sy += -0.25 * prep if not alt and state != "windup2" else 0.06 * sin(t * 8 * pi)
            if state == "attack":
                sy += 0.34 * cos(t * 2 * pi)
            sx = sz = 1 + 0.56 * (1 - sy)
            rx *= 0.45
        if k in bosses:
            if k == "titan":
                rx = -12 if stun else rx * 0.3
                sy = 1 + 0.009 * bob - 0.09 * prep
                sx = sz = 1
            if k == "morel":
                rx = 23 * prep if state == "windup2" else 27 * punch if alt else rx * 0.44
        if k in ["ghost", "bat"]:
            y += 2 * bob + 6 * prep - 4 * punch
    elif n == "head":
        rz += -4 * step + 4 * bob + (7 * sin(t * 8 * pi) if state == "windup2" else 0)
        rx += -6 * prep + 9 * stun
        sx = sy = sz = 1 + (0.038 if k in bosses else 0.113) * prep
        if k == "titan" and stun:
            z -= 9
            y += 3
        if k == "titan" and (alt or state == "windup2"):
            rx = -40
    elif n.startswith("foot"):
        a = step * (-1 if "-" in n else 1)
        z += 5 * a
        y += 4 * max(a, 0)
        rx += -28 * a
    elif n == "cape":
        rx += 26 * move + 6 * bob + 11 * punch
    elif n in ["left", "right"]:
        s = 1 if n == "right" else -1
        z -= 3 * step * s
        y += bob
        if k == "bat":
            rz = s * (4 + 25 * sin(t * pi * (10 if state == "idle" else 4)) + 42 * prep)
        elif k == "titan":
            y += 32 * prep if state == "windup" else -2 * punch if state == "attack" else -6 * stun
            z += 14 * punch if state == "attack" else 0
            rx = -49 * prep if state == "windup" else 19 * punch
        elif k in ["archer", "ranger"]:
            x -= s * 6 * punch
            rx = -46 + 22 * punch if s == 1 else -19 + 28 * punch
            rz = -9 * s
            ry = 16 if s < 0 else 0
            z += s * 7 * prep + 6 * punch
        elif k in heroes + people + ["skeleton"]:
            rx = -41 if s < 0 else -42 - 34 * prep + 105 * punch
            rz = 0 if s < 0 else -28
            if s > 0:
                y += 10 * prep
                if slash:
                    rx = 74
                    ry = ang * 0.66
                    rz = 0
                    x = 12 * sin(rad(ry))
                    z = 12 * cos(rad(ry))
                if state == "skill" and k == "reaper":
                    rx = 74
                    ry = 69
                if state == "skill" and k == "knight":
                    rx = -87 + 169 * sweep
        else:
            x += s * 4 * prep
            z += 4 * punch
        if held or carry or state == "thrown":
            y = 27 if carry else 19 + s * 7 * flap
            x = 12 * s
            rz = -s * (105 if carry else 70 + 36 * flap)
    elif n == "dizzy":
        sx = sy = sz = 1 if stun else 0.001
        ry = 360 * t
    elif n == "trail":
        sx = sy = sz = 1 if (slash or (k == "reaper" and state == "skill")) and 0.09 < t < 0.73 else 0.001
        ry = ang * 0.66 - (110 if direction < 0 else 0)
    elif n == "jaw":
        y -= 16 * (prep if state == "windup2" else 1 if alt else 0)
    elif n == "core":
        sx = sy = sz = 1 if stun else 0.001
    elif n == "fx":
        show = state == "skill" if k in heroes else state == "attack" if k == "morel" else alt
        sx = sy = sz = (max(0.01, punch) if k in heroes else 1 + t * 0.57) if show else 0.001
        if k == "morel":
            ry = t * 120
            sy = 1 if show else 0.001
    if (
        k in expansion
        and not n.startswith("foot")
        and (n != "body" or state not in ["dead", "dodge", "thrown", "held"])
    ):
        x, y, z, rx, ry, rz, sx, sy, sz = expansion_pose(n, state, t)
    if k in crossroads:
        x, y, z, rx, ry, rz, sx, sy, sz = crossroads_pose(n, state, t, (x, y, z, rx, ry, rz, sx, sy, sz))
    q = (R(0, ry) @ R(rx, 0, rz) if n == "right" else R(rx, ry, rz)).to_quaternion()
    return [[x / 24, y / 24, z / 24], [q.x, q.y, q.z, q.w], [sx, sy, sz]]


def png():
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    raw = b"".join(b"\0" + b"".join(bytes.fromhex(palette[i]) for i in row) for row in atlas)
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 64, 128, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw))
        + chunk(b"IEND", b"")
    )


def export():
    data = bytearray()
    g = dict(
        asset=dict(version="2.0", generator="Blender " + bpy.app.version_string + " / Tumbledeep"),
        nodes=[],
        meshes=[],
        animations=[],
        materials=[],
        bufferViews=[],
        accessors=[],
        scenes=[dict(nodes=[0])],
        scene=0,
    )

    def view(raw):
        data.extend(bytes(-len(data) % 4))
        g["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=len(raw)))
        data.extend(raw)
        return len(g["bufferViews"]) - 1

    def acc(vals, bounds=False):
        dim = len(vals[0])
        a = dict(
            bufferView=view(b"".join(struct.pack("<" + "f" * dim, *v) for v in vals)),
            componentType=5126,
            count=len(vals),
            type=["", "SCALAR", "VEC2", "VEC3", "VEC4"][dim],
        )
        if bounds:
            a.update(min=list(map(min, zip(*vals))), max=list(map(max, zip(*vals))))
        g["accessors"].append(a)
        return len(g["accessors"]) - 1

    g["images"] = [dict(bufferView=view(png()), mimeType="image/png", name=k + "_paint")]
    g["textures"] = [dict(source=0, sampler=0)]
    g["samplers"] = [dict(magFilter=9728, minFilter=9728)]
    for name in ["paint", "tint", "trail"]:
        rgb = (
            [(i / 255) ** 2.2 for i in bytes.fromhex(palette[defaults.get(k, 9)])] if name == "tint" else [1, 1, 1]
        )
        g["materials"].append(
            dict(
                name=name,
                pbrMetallicRoughness=dict(
                    baseColorTexture=dict(index=0), baseColorFactor=rgb + [1], metallicFactor=0
                ),
            )
        )
    names = list(parts)
    for idx, (name, (parent, p, r, v, f, info)) in enumerate(parts.items()):
        node = dict(name=name)
        g["nodes"].append(node)
        if parent:
            g["nodes"][names.index(parent)].setdefault("children", []).append(idx)
        pos, q, sc = pose(name, "idle", 0, 0)
        node.update(translation=pos, rotation=q, scale=sc)
        if not f:
            continue
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(a / 24, -c / 24, b / 24) for a, b, c in v], [], f)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        uv = mesh.uv_layers.new()
        for face, (c, custom) in zip(mesh.polygons, info):
            for j, li in enumerate(face.loop_indices):
                a, b = custom[j] if custom else ((c % 100 % 16) * 4 + 2, (c % 100 // 16) * 2 + 1)
                uv.data[li].uv = (a / 64, 1 - b / 128)
        mesh.calc_loop_triangles()
        buffers = {}
        for tri in mesh.loop_triangles:
            mat = info[tri.polygon_index][0] // 100
            verts, norms, uvs = buffers.setdefault(mat, ([], [], []))
            for vi, li in zip(tri.vertices, tri.loops):
                a, b, c = mesh.vertices[vi].co
                verts.append((a, c, -b))
                a, b, c = tri.normal
                norms.append((a, c, -b))
                a, b = uv.data[li].uv
                uvs.append((a, 1 - b))
        primitives = [
            dict(material=m, attributes=dict(POSITION=acc(vs, True), NORMAL=acc(ns), TEXCOORD_0=acc(us)))
            for m, (vs, ns, us) in buffers.items()
        ]
        node["mesh"] = len(g["meshes"])
        g["meshes"].append(dict(primitives=primitives))
    clips = dict(
        idle=1.6,
        move=0.44,
        carry_idle=1.6,
        carry_move=0.44,
        windup=0.6,
        windup2=0.6,
        skill=0.55,
        dodge=0.4,
        held=0.31,
        thrown=0.46,
        dead=0.6,
        stun=0.7,
        attack2=0.5,
    )
    clips.update(dict(attack0=0.35, attack1=0.35, secondary=0.5) if k in heroes else dict(attack=0.37))
    if k in expansion:
        clips.update(attack=1.4, attack2=3.0)
    if k in ["tick", "tock"]:
        clips["skill"] = 3.0
    tracks = {}
    for label, duration in clips.items():
        count = max(10, math.ceil(22 * duration))
        tracks[label] = [
            [pose(n, label, i / count, i * duration / count) for i in range(count + 1)] for n in names
        ]
    for label, duration in clips.items():
        anim = dict(name=label, samplers=[], channels=[])
        g["animations"].append(anim)
        times = {}
        for i, n in enumerate(names):
            for j, path in enumerate(["translation", "rotation", "scale"]):
                base = g["nodes"][i][path]
                if all(
                    all(all(abs(a - b) < 1e-5 for a, b in zip(s[j], base)) for s in samples[i])
                    for samples in tracks.values()
                ):
                    continue
                vals = [p[j] for p in tracks[label][i]]
                if all(v == vals[0] for v in vals):
                    vals = [vals[0], vals[-1]]
                if j == 1:
                    for a in range(1, len(vals)):
                        if sum(x * y for x, y in zip(vals[a], vals[a - 1])) < 0:
                            vals[a] = [-x for x in vals[a]]
                if len(vals) not in times:
                    times[len(vals)] = acc([(duration * t / (len(vals) - 1),) for t in range(len(vals))], True)
                anim["channels"].append(dict(sampler=len(anim["samplers"]), target=dict(node=i, path=path)))
                anim["samplers"].append(dict(input=times[len(vals)], output=acc(vals)))
    # Preserve tile footprint while fitting idle poses to their gameplay height.
    from mathutils import Quaternion

    matrices = []
    top = 0
    for i, (name, (parent, p, r, v, f, info)) in enumerate(parts.items()):
        node = g["nodes"][i]
        a, b, c, d = node["rotation"]
        tr = Matrix.LocRotScale(Vector(node["translation"]), Quaternion((d, a, b, c)), Vector(node["scale"]))
        if parent:
            tr = matrices[names.index(parent)] @ tr
        matrices.append(tr)
        if min(node["scale"]) > 0.01:
            for vert in v:
                top = max(top, (tr @ (Vector(vert) / 24)).y)
    factor = heights[k] / top
    print(k, "idle height", round(top, 2), "scale", round(factor, 2))
    if k in crossroads or k in expansion or k in heroes or k in bosses or top > heights[k] + 0.1:
        g["scenes"][0]["nodes"] = [len(g["nodes"])]
        g["nodes"].append(dict(name="Rig", scale=[1, factor, 1], children=[0]))
    data.extend(bytes(-len(data) % 4))
    g["buffers"] = [dict(byteLength=len(data))]
    js = json.dumps(g, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    (OUT / (k + ".glb")).write_bytes(
        struct.pack("<4sIII4s", b"glTF", 2, 28 + len(js) + len(data), len(js), b"JSON")
        + js
        + struct.pack("<I4s", len(data), b"BIN\0")
        + data
    )
    print(k, len(data))


heights = dict(
    zip(
        original_kinds,
        [
            1.65,
            1.65,
            1.67,
            1.65,
            0.89,
            1.26,
            1.39,
            1.18,
            1.22,
            1.07,
            1.18,
            3.55,
            3.55,
            3.65,
            1.47,
            1.46,
            1.49,
            1.41,
            1.49,
            1.32,
            0.62,
        ],
    )
)
heights.update(expansion)
heights.update(crossroads)
kinds = list(heights)
for name in (
    sys.argv[sys.argv.index("--") + 1 :]
    if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 1
    else kinds
):
    reset(name)
    setup()
    export()
(OUT / "heights.gd").write_text("extends RefCounted\nconst VALUES = " + json.dumps(heights, indent=2) + "\n")
