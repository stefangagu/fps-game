"""Schematic set for fy_frostyard, an original snow fight-yard layout.

Run:  python3 schematics.py      (writes SVG + PNG into ./schematics)
All units are GoldSrc (Hammer) units. Origin = arena centre, +x east, +y north.
"""
import heapq
import math
import subprocess
from itertools import product
from pathlib import Path
from xml.sax.saxutils import escape

OUT = Path(__file__).parent / "schematics"
HX, HY = 896, 640          # arena half-extents
WALL_H = 256
HULL_W, HULL_H = 32, 72    # standing player hull
RUN = 250                  # u/s, knife / pistol run speed
BLOCK_H = HULL_H           # anything this tall or taller counts as a sight blocker

# ---------------------------------------------------------------- layout data
def rot_box(b):
    x, y, w, d, h, name, kind = b
    return (-x - w, -y - d, w, d, h, name, kind)

HALF = [
    (-624, -208, 32, 416, 128, "Palisade", "wood"),
    (-704, 288, 192, 64, 80, "Log pile", "wood"),
    (-640, -416, 64, 128, 96, "Ice block", "ice"),
    (-352, 352, 192, 96, 128, "Woodshed", "wood"),
    (-352, -80, 48, 160, 40, "Snow berm", "snow"),
    (-288, -352, 64, 64, 56, "Low crate", "crate"),
    (-224, -352, 64, 64, 112, "Tall crate", "crate"),
]
CENTER = (-96, -128, 192, 256, 144, "Monolith", "stone")
BOXES = HALF + [rot_box(b) for b in HALF] + [CENTER]
POND = (320, 240)          # frozen pond ellipse radii (flat floor, no collision)

W_SPAWNS = [(x, y) for x in (-832, -752) for y in (-144, -48, 48, 144)]
E_SPAWNS = [(-x, -y) for x, y in W_SPAWNS]

HALF_ITEMS = [
    ("AK-47", -496, 80), ("M4A1", -496, -80), ("MP5", -528, 224),
    ("AWP", -144, 0), ("Scout", -256, 528), ("M3", -160, -520),
    ("Deagle", -696, 0), ("HE", -240, -224), ("Armor", -720, 240),
]
ITEMS = HALF_ITEMS + [(n, -x, -y) for n, x, y in HALF_ITEMS]

COL = {"wood": "#a9784c", "ice": "#8fd0ea", "snow": "#dfe9f3",
       "crate": "#c99a45", "stone": "#7f8b99"}
INK, MUTED, BG, FLOOR = "#1b2735", "#66768a", "#ffffff", "#f1f6fb"
WEST, EAST = "#2563c9", "#d1541f"

# ---------------------------------------------------------------- geometry
def seg_hits_box(p, q, box, pad=0.0):
    """Liang-Barsky: does segment p-q cross the box footprint?"""
    x, y, w, d = box[0] - pad, box[1] - pad, box[2] + 2 * pad, box[3] + 2 * pad
    dx, dy = q[0] - p[0], q[1] - p[1]
    t0, t1 = 0.0, 1.0
    for a, b in ((-dx, p[0] - x), (dx, x + w - p[0]),
                 (-dy, p[1] - y), (dy, y + d - p[1])):
        if a == 0:
            if b < 0:
                return False
        else:
            t = b / a
            if a < 0:
                t0 = max(t0, t)
            else:
                t1 = min(t1, t)
            if t0 > t1:
                return False
    return True

def visible(p, q):
    return not any(b[4] >= BLOCK_H and seg_hits_box(p, q, b) for b in BOXES)

def perch_views(eye=64):
    """Enemy spawns visible from the top of each tall crate (eye height assumed)."""
    out = []
    for b in [b for b in BOXES if b[5] == "Tall crate"]:
        c = (b[0] + b[2] / 2, b[1] + b[3] / 2)
        enemy = E_SPAWNS if c[0] < 0 else W_SPAWNS
        for i, q in enumerate(enemy, 1):
            points = ((c[0] + (q[0] - c[0]) * t / 1000, c[1] + (q[1] - c[1]) * t / 1000,
                       b[4] + eye - b[4] * t / 1000) for t in range(1001))
            if not any(o is not b and o[0] < x < o[0] + o[2] and
                       o[1] < y < o[1] + o[3] and z < o[4]
                       for x, y, z in points for o in BOXES):
                out.append((c, i))
    return out

def blocked_point(x, y, pad=HULL_W / 2):
    if abs(x) > HX - pad or abs(y) > HY - pad:
        return True
    return any(b[0] - pad < x < b[0] + b[2] + pad and
               b[1] - pad < y < b[1] + b[3] + pad for b in BOXES)

STEP = 16

def path(a, b):
    """A* on a 16u grid around every box (no jumping). Returns points, length."""
    snap = lambda p: (round(p[0] / STEP), round(p[1] / STEP))
    s, g = snap(a), snap(b)
    best, came = {s: 0.0}, {}
    q = [(0.0, s)]
    while q:
        _, c = heapq.heappop(q)
        if c == g:
            break
        for dx, dy in product((-1, 0, 1), repeat=2):
            if not dx and not dy:
                continue
            n = (c[0] + dx, c[1] + dy)
            if blocked_point(n[0] * STEP, n[1] * STEP):
                continue
            if dx and dy and (blocked_point((c[0] + dx) * STEP, c[1] * STEP) or
                              blocked_point(c[0] * STEP, (c[1] + dy) * STEP)):
                continue
            cost = best[c] + STEP * math.hypot(dx, dy)
            if cost < best.get(n, 1e18):
                best[n], came[n] = cost, c
                h = STEP * math.hypot(g[0] - n[0], g[1] - n[1])
                heapq.heappush(q, (cost + h, n))
    if g not in best:
        raise ValueError(f"no path {a} -> {b}")
    pts, c = [g], g
    while c != s:
        c = came[c]
        pts.append(c)
    raw = [(x * STEP, y * STEP) for x, y in pts[::-1]]
    out, i = [raw[0]], 0
    while i < len(raw) - 1:
        j = len(raw) - 1
        while j > i + 1 and any(seg_hits_box(raw[i], raw[j], b, HULL_W / 2 - 0.1)
                                for b in BOXES):
            j -= 1
        out.append(raw[j])
        i = j
    return out, sum(math.dist(a, b) for a, b in zip(out, out[1:]))

# ---------------------------------------------------------------- SVG helpers
class Svg:
    def __init__(self, w, h, title, subtitle):
        self.w, self.h = w, h
        self.parts = [f'<rect width="{w}" height="{h}" fill="{BG}"/>']
        self.text(60, 66, title, 36, weight="bold")
        self.text(60, 100, subtitle, 19, MUTED)

    def add(self, s):
        self.parts.append(s)

    def text(self, x, y, s, size=18, fill=INK, anchor="start",
             weight="normal", halo=False, rotate=None):
        rot = f' transform="rotate({rotate} {x} {y})"' if rotate else ""
        def tag(extra):
            self.add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="Helvetica, Arial" '
                     f'font-size="{size}" font-weight="{weight}" fill="{fill}" '
                     f'text-anchor="{anchor}"{extra}{rot}>{escape(s)}</text>')
        if halo:
            tag(f' stroke="{BG}" stroke-width="4" stroke-linejoin="round"')
        tag("")

    def rect(self, x, y, w, h, fill, stroke=INK, sw=1.5, extra=""):
        self.add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" '
                 f'fill="{fill}" stroke="{stroke}" stroke-width="{sw}" {extra}/>')

    def line(self, a, b, stroke=INK, sw=1.5, dash=None):
        d = f' stroke-dasharray="{dash}"' if dash else ""
        self.add(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" '
                 f'stroke="{stroke}" stroke-width="{sw}"{d}/>')

    def poly(self, pts, fill="none", stroke=INK, sw=1.5, extra=""):
        s = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
        tag = "polyline" if fill == "none" else "polygon"
        self.add(f'<{tag} points="{s}" fill="{fill}" stroke="{stroke}" '
                 f'stroke-width="{sw}" stroke-linejoin="round" {extra}/>')

    def circle(self, x, y, r, fill, stroke=INK, sw=1.5):
        self.add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{fill}" '
                 f'stroke="{stroke}" stroke-width="{sw}"/>')

    def save(self, name):
        svg = OUT / f"{name}.svg"
        svg.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" '
                       f'height="{self.h}" viewBox="0 0 {self.w} {self.h}">'
                       + "".join(self.parts) + "</svg>")
        subprocess.run(["sips", "-s", "format", "png", str(svg), "--out",
                        str(OUT / f"{name}.png")], check=True, capture_output=True)

# ---------------------------------------------------------------- plan views
S = 1.0                    # pixels per unit on plan sheets
PW, PH = 2000, 1540
OX, OY = PW / 2, 150 + HY

def P(x, y):
    return OX + x * S, OY - y * S

def base_plan(title, subtitle, names=False, grid=True, under=None):
    v = Svg(PW, PH, title, subtitle)
    x0, y0 = P(-HX, HY)
    v.rect(x0, y0, 2 * HX, 2 * HY, FLOOR, "none")
    v.add(f'<ellipse cx="{OX}" cy="{OY}" rx="{POND[0]}" ry="{POND[1]}" '
          f'fill="#d3ecf8" stroke="#9cc7dd" stroke-dasharray="8 6"/>')
    if under:
        under(v)
    if grid:
        for x in range(-HX, HX + 1, 128):
            v.line(P(x, -HY), P(x, HY), "#c9d7e6", 0.7)
        for y in range(-HY, HY + 1, 128):
            v.line(P(-HX, y), P(HX, y), "#c9d7e6", 0.7)
    v.rect(x0, y0, 2 * HX, 2 * HY, "none", INK, 8)
    for x, y, w, d, h, name, kind in BOXES:
        px, py = P(x, y + d)
        v.rect(px, py, w, d, COL[kind], INK, 2)
        if names:
            cx, cy = px + w / 2, py + d / 2
            rot = -90 if d > w * 1.5 else None
            if min(w, d) >= 90:
                v.text(cx, cy - 2, name, 18, anchor="middle", weight="bold", halo=True)
                v.text(cx, cy + 20, f"h {h}", 16, anchor="middle", halo=True)
            elif d > w * 1.5:
                v.text(px - 8, cy, f"{name} · h {h}", 16, anchor="middle",
                       halo=True, rotate=-90)
            else:
                below = name == "Tall crate"
                v.text(cx, py + d + 20 if below else py - 8,
                       f"{name} · h {h}", 16, anchor="middle", halo=True)
    # north arrow
    v.line((1920, 130), (1920, 70), INK, 3)
    v.poly([(1910, 85), (1920, 62), (1930, 85)], INK)
    v.text(1920, 152, "N", 20, anchor="middle", weight="bold")
    return v

def dim(v, a, b, label, off):
    """Dimension line between screen points, offset perpendicular by off px."""
    horiz = abs(a[1] - b[1]) < 1
    da = (a[0], a[1] + off) if horiz else (a[0] + off, a[1])
    db = (b[0], b[1] + off) if horiz else (b[0] + off, b[1])
    v.line(a, da, MUTED, 0.8)
    v.line(b, db, MUTED, 0.8)
    v.line(da, db, INK, 1.2)
    for p in (da, db):
        v.line((p[0] - 6, p[1] + 6), (p[0] + 6, p[1] - 6), INK, 2)
    mx, my = (da[0] + db[0]) / 2, (da[1] + db[1]) / 2
    if horiz:
        v.text(mx, my - 8, label, 17, anchor="middle", halo=True)
    else:
        v.text(mx - 8, my, label, 17, anchor="middle", halo=True, rotate=-90)

def marker(v, x, y, colour, label=None):
    px, py = P(x, y)
    v.rect(px - 16, py - 16, 32, 32, colour, BG, 2)
    if label:
        v.text(px, py + 6, label, 16, BG, "middle", "bold")

def sheet_floorplan():
    v = base_plan("01 · Floor plan", "fy_frostyard — original layout, 180° rotational "
                  "symmetry. Grid 128 u. Heights (h) in units.", names=True)
    dim(v, P(-HX, -HY), P(HX, -HY), "1792", 60)
    dim(v, P(-HX, -HY), P(-HX, HY), "1280", -60)
    dim(v, P(-592, -HY), P(-96, -HY), "496  palisade → monolith", -40)
    dim(v, P(-96, 128), P(96, 128), "192", -40)
    dim(v, P(96, -128), P(96, 128), "256", 40)
    dim(v, P(-624, -208), P(-624, 208), "416", -34)
    dim(v, P(-256, 448), P(-256, HY), "192 lane", 40)
    v.text(*P(0, -205), "frozen pond (flat floor)", 17, "#2f6f8f", "middle")
    v.text(*P(-790, 420), "WEST BASE", 24, WEST, "middle", "bold")
    v.text(*P(790, -420), "EAST BASE", 24, EAST, "middle", "bold")
    v.save("01_floorplan")

def sheet_items():
    v = base_plan("02 · Spawns and pickups", "8 spawns per side. Each pickup has a "
                  "rotated twin, so both sides get the same set.")
    for i, (x, y) in enumerate(W_SPAWNS, 1):
        marker(v, x, y, WEST, str(i))
    for i, (x, y) in enumerate(E_SPAWNS, 1):
        marker(v, x, y, EAST, str(i))
    for name, x, y in ITEMS:
        px, py = P(x, y)
        v.circle(px, py, 11, "#ffd23f", INK, 2)
        v.text(px, py - 18, name, 18, anchor="middle", weight="bold", halo=True)
    v.text(60, 1490, "Pickup coordinates for the west half (east = negate x and y):", 19,
           weight="bold")
    v.text(60, 1520, "   ".join(f"{n} ({x}, {y})" for n, x, y in HALF_ITEMS), 17)
    v.save("02_spawns_pickups")

def sheet_sightlines():
    cell = 16
    def shade(v):
        for i in range(-HX // cell, HX // cell):
            for j in range(-HY // cell, HY // cell):
                c = (i * cell + cell / 2, j * cell + cell / 2)
                if blocked_point(*c, pad=0):
                    continue
                w = any(visible(s, c) for s in W_SPAWNS)
                e = any(visible(s, c) for s in E_SPAWNS)
                if w or e:
                    col = "#8d5bc4" if w and e else WEST if w else EAST
                    px, py = P(i * cell, (j + 1) * cell)
                    v.rect(px, py, cell, cell, col, "none", 0,
                           'fill-opacity="0.30"')
    seen = sum(visible(a, b) for a in W_SPAWNS for b in E_SPAWNS)
    v = base_plan("03 · What each base can see", f"Line of sight from all 8 spawns. "
                  f"Cover ≥ {BLOCK_H} u blocks sight. Spawn-to-spawn pairs visible: "
                  f"{seen} of {len(W_SPAWNS) * len(E_SPAWNS)}.", grid=False, under=shade)
    for x, y in W_SPAWNS:
        marker(v, x, y, WEST)
    for x, y in E_SPAWNS:
        marker(v, x, y, EAST)
    for k, (col, label) in enumerate([(WEST, "seen from west spawns only"),
                                      (EAST, "seen from east spawns only"),
                                      ("#8d5bc4", "seen from both (contested)"),
                                      (FLOOR, "not visible from any spawn")]):
        x = 110 + k * 460
        v.rect(x, 1470, 34, 34, col, INK, 1,
               'fill-opacity="0.45"' if col != FLOOR else "")
        v.text(x + 46, 1494, label, 20)
    v.save("03_sightlines")
    return seen

def sheet_routes():
    start = (-752, 48)
    routes = [("Centre AWP", (-144, 0), "#c0267a", None),
              ("Scout, north", (-256, 528), "#168a52", None),
              ("Shotgun, south", (-160, -512), "#7a4fc2", None),
              ("AK-47", (-496, 80), "#d18a00", None),
              ("Enemy base via north", (256, 528), "#168a52", "12 9"),
              ("Enemy base via south", (-256, -528), "#7a4fc2", "12 9")]
    v = base_plan("04 · Routes and run times", f"Shortest ground route (no jumping) "
                  f"from west spawn 7, at {RUN} u/s. East routes are identical, rotated.")
    rows = []
    for name, goal, col, dash in routes:
        if dash:    # full crossing, forced through a lane waypoint
            a, la = path(start, goal)
            b, lb = path(goal, (752, -48))
            pts, length = a + b[1:], la + lb
        else:
            pts, length = path(start, goal)
        d = f'stroke-dasharray="{dash}"' if dash else ""
        v.poly([P(*p) for p in pts], stroke=col, sw=6, extra=d + ' stroke-opacity="0.85"')
        if not dash:
            v.circle(*P(*pts[-1]), 11, col, BG, 3)
        rows.append((name, col, length, length / RUN))
    marker(v, *start, WEST, "7")
    marker(v, 752, -48, EAST)
    for k, (name, col, length, t) in enumerate(rows):
        x, y = 140 + (k % 3) * 640, 1465 + (k // 3) * 36
        v.line((x, y - 6), (x + 46, y - 6), col, 7, "12 6" if k > 3 else None)
        v.text(x + 58, y, f"{name}: {length:.0f} u · {t:.1f} s", 20)
    v.save("04_routes")
    return rows

# ---------------------------------------------------------------- elevations
def sheet_elevations():
    v = Svg(2000, 1280, "05 · Elevations and sections",
            "Heights to scale. Grey figure = 32 × 72 u standing player.")
    sc = 1.0

    def view(ground, title, spans, lo, hi):
        ox = 1000
        v.text(104, ground - WALL_H - 18, title, 22, weight="bold")
        v.rect(ox + lo, ground - WALL_H, hi - lo, WALL_H, FLOOR, MUTED, 1)
        for h in (40, 72, 128):
            v.line((ox + lo, ground - h), (ox + hi, ground - h), "#b7c6d8", 1, "6 6")
            v.text(ox + lo - 8, ground - h + 5, str(h), 15, MUTED, "end")
        for a, w, h, name, kind in spans:
            v.rect(ox + a * sc, ground - h, w * sc, h, COL[kind], INK, 2)
        v.line((ox + lo - 30, ground), (ox + hi + 30, ground), INK, 4)

    def player(x, ground):
        v.rect(1000 + x - 16, ground - 72, 32, 72, "#9aa6b4", INK, 1.5)

    def labels(spans, ground):
        seen_x = []
        for a, w, h, name, kind in sorted(spans, key=lambda s: s[0]):
            cx = 1000 + a + w / 2
            level = sum(abs(cx - p) < 110 for p in seen_x[-2:])
            seen_x.append(cx)
            v.text(cx, ground + 24 + level * 20, f"{name} {h}", 15, anchor="middle")

    # A: south elevation, everything projected; far objects drawn first
    ga = 420
    spans = [(x, w, h, n, k) for x, y, w, d, h, n, k in
             sorted(BOXES, key=lambda b: -b[1])]
    view(ga, "A · South elevation (all objects, looking north)", spans, -HX, HX)
    player(-752, ga)
    player(752, ga)
    v.text(1000 - HX, ga + 30, "WEST", 18, WEST, weight="bold")
    v.text(1000 + HX, ga + 30, "EAST", 18, EAST, "end", "bold")

    # B: true section along y = 0
    gb = 790
    cut = [(x, w, h, n, k) for x, y, w, d, h, n, k in BOXES if y < 0 < y + d]
    view(gb, "B · Section along the west–east centre line (y = 0)", cut, -HX, HX)
    labels(cut, gb)
    for x in (-752, -448, 448, 752):
        player(x, gb)

    # C: true section across y at x = -256
    gc = 1150
    xs = -256
    cut = [(y, d, h, n, k) for x, y, w, d, h, n, k in BOXES if x < xs < x + w]
    view(gc, f"C · North–south section at x = {xs} (south on the left)", cut, -HY, HY)
    labels(cut, gc)
    player(128, gc)
    player(-176, gc)
    v.save("05_elevations")

# ---------------------------------------------------------------- isometric
def sheet_iso():
    v = Svg(2400, 1600, "06 · Isometric view",
            "Seen from the south-west. South and west walls cut away.")
    c, s = math.cos(math.radians(30)), math.sin(math.radians(30))

    def I(x, y, z=0):
        return 1200 + (x - y) * c * 0.88 + 0, 900 - ((x + y) * s + z) * 0.88

    def shade(hexcol, f):
        return "#" + "".join(f"{int(int(hexcol[i:i+2], 16) * f):02x}" for i in (1, 3, 5))

    def prism(x, y, w, d, h, col):
        v.poly([I(x, y), I(x + w, y), I(x + w, y, h), I(x, y, h)], shade(col, .82))
        v.poly([I(x, y), I(x, y + d), I(x, y + d, h), I(x, y, h)], shade(col, .66))
        v.poly([I(x, y, h), I(x + w, y, h), I(x + w, y + d, h), I(x, y + d, h)], col)

    v.poly([I(-HX, -HY), I(HX, -HY), I(HX, HY), I(-HX, HY)], FLOOR, INK, 2)
    v.poly([I(POND[0] * math.cos(t / 30 * math.pi), POND[1] * math.sin(t / 30 * math.pi))
            for t in range(60)], "#d3ecf8", "#9cc7dd")
    v.poly([I(-HX, HY), I(HX, HY), I(HX, HY, WALL_H), I(-HX, HY, WALL_H)], "#cfdbe8")
    v.poly([I(HX, -HY), I(HX, HY), I(HX, HY, WALL_H), I(HX, -HY, WALL_H)], "#bccbdc")

    def behind(a, b):   # a must be painted before b
        return a[0] >= b[0] + b[2] or a[1] >= b[1] + b[3]

    objs = [("box", b) for b in BOXES]
    objs += [("w", (x - 16, y - 16, 32, 32)) for x, y in W_SPAWNS]
    objs += [("e", (x - 16, y - 16, 32, 32)) for x, y in E_SPAWNS]
    while objs:
        for i, (kind, a) in enumerate(objs):
            if not any(behind(b, a) and not behind(a, b)
                       for j, (_, b) in enumerate(objs) if i != j):
                break
        else:
            i = 0
        kind, b = objs.pop(i)
        if kind == "box":
            prism(*b[:5], COL[b[6]])
        else:
            prism(*b, HULL_H, "#4f86e0" if kind == "w" else "#ee7a45")
    seen = set()
    for x, y, w, d, h, name, _ in HALF + [CENTER]:
        if name not in seen:
            seen.add(name)
            px, py = I(x + w / 2, y + d / 2, h)
            v.text(px, py - 12, name, 19, anchor="middle", weight="bold", halo=True)
    v.save("06_isometric")

# ---------------------------------------------------------------- prop sheet
def sheet_props():
    v = Svg(2000, 1420, "07 · Cover kit", "Front and top views of each prop with "
            "size in units (width × depth × height). Figure = 32 × 72 u player.")
    props = HALF + [CENTER]
    for k, (x, y, w, d, h, name, kind) in enumerate(props):
        cx, cy = 60 + (k % 4) * 475, 140 + (k // 4) * 540
        v.rect(cx, cy, 455, 520, FLOOR, "#c9d7e6", 1)
        v.text(cx + 20, cy + 36, name, 24, weight="bold")
        v.text(cx + 20, cy + 64, f"{w} × {d} × {h}", 19, MUTED)
        ground = cy + 270
        total = w + 24 + 32
        left = cx + (455 - total) / 2
        v.rect(left, ground - h, w, h, COL[kind], INK, 2)
        v.rect(left + w + 24, ground - 72, 32, 72, "#9aa6b4", INK, 1.5)
        v.line((cx + 30, ground), (cx + 425, ground), INK, 3)
        v.text(cx + 20, ground + 30, "front", 15, MUTED)
        v.rect(cx + (455 - w) / 2, cy + 320 + (176 - d * 0.5) / 2 if d > 176 else
               cy + 320 + (176 - d) / 2, w, d * 0.5 if d > 176 else d, COL[kind], INK, 2)
        v.text(cx + 20, cy + 506, "top (depth at half scale)" if d > 176 else "top",
               15, MUTED)
        note = ("blocks sight" if h >= BLOCK_H else "can be seen over")
        v.text(cx + 435, cy + 64, note, 17, INK, "end")
    v.text(60, 1270, "Movement assumptions (verify in your build)", 24, weight="bold")
    notes = ["Standing hull: 32 × 32 × 72", "Jump: about 45 u",
             "Crouch-jump: about 63 u", "Low crate (56): crouch-jump up",
             "Low → tall crate: +56, same move", f"Run speed used: {RUN} u/s"]
    for i, line in enumerate(notes):
        v.text(60 + (i % 3) * 640, 1320 + (i // 3) * 40, line, 20)
    v.save("07_cover_kit")

# ---------------------------------------------------------------- main
def check():
    for name, x, y in ITEMS:
        assert not blocked_point(x, y), f"{name} at {(x, y)} overlaps geometry"
    for p in W_SPAWNS + E_SPAWNS:
        assert not blocked_point(*p), f"spawn {p} overlaps geometry"
    for i, a in enumerate(BOXES):
        for b in BOXES[i + 1:]:
            assert not (a[0] < b[0] + b[2] and b[0] < a[0] + a[2] and
                        a[1] < b[1] + b[3] and b[1] < a[1] + a[3]), (a[5], b[5])
    for n, x, y in ITEMS:
        path(W_SPAWNS[0], (x, y))

if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    check()
    for eye in (53, 64):
        print(f"enemy spawns seen from tall crates, eye {eye}:", perch_views(eye))
    sheet_floorplan()
    sheet_items()
    print("spawn pairs visible:", sheet_sightlines())
    for r in sheet_routes():
        print(f"{r[0]:24s} {r[2]:7.0f} u  {r[3]:.1f} s")
    sheet_elevations()
    sheet_iso()
    sheet_props()
    print("done")
