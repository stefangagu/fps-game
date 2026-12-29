#!/usr/bin/env python3
"""Builds the fy_snow map from the measurements in design/fy_snow/schematics.py.

Move or resize something in the schematics, then run this again to update the map:
    python3 tools/make_fy_snow.py

It rewrites scenes/maps/fy_snow.tscn completely, so changes made to that scene by hand are lost.
"""
import math
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "scenes" / "maps" / "fy_snow.tscn"
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "design" / "fy_snow"))
import schematics as plan  # noqa: E402

M = 0.025                  # meters per schematic unit: the 72 unit player is 1.8 m tall
HX, HZ, WALL = plan.HX * M, plan.HY * M, plan.WALL_H * M
QUARTER = math.pi / 2

# Physics layers, see project.godot.
WORLD, HIT_ONLY, WALK_ONLY = 1, 4, 16

COLORS = {                 # name: (red, green, blue, roughness)
    "snow": (0.90, 0.93, 0.97, 0.95),
    "bark_1": (0.47, 0.32, 0.21, 0.95),
    "bark_2": (0.53, 0.37, 0.24, 0.95),
    "bark_3": (0.42, 0.29, 0.19, 0.95),
    "cut_wood": (0.82, 0.64, 0.42, 0.9),
    "dark_wood": (0.23, 0.16, 0.11, 0.95),
    "plank": (0.60, 0.42, 0.27, 0.9),
    "crate": (0.86, 0.63, 0.29, 0.8),
    "crate_frame": (0.68, 0.46, 0.19, 0.8),
    "ice_1": (0.50, 0.78, 0.92, 0.12),
    "ice_2": (0.58, 0.83, 0.95, 0.12),
    "ice_core": (0.25, 0.52, 0.70, 0.3),
    "stone_1": (0.43, 0.48, 0.55, 0.9),
    "stone_2": (0.47, 0.52, 0.59, 0.9),
    "stone_3": (0.39, 0.44, 0.51, 0.9),
    "stone_core": (0.20, 0.23, 0.28, 0.95),
    "wall": (0.60, 0.68, 0.77, 0.95),
    "wall_base": (0.37, 0.44, 0.53, 0.95),
    "wall_line": (0.50, 0.58, 0.67, 0.95),
    "pond": (0.56, 0.78, 0.88, 0.1),
    "shore": (0.74, 0.86, 0.93, 0.5),
    "crack": (0.86, 0.95, 0.99, 0.4),
    "west": (0.10, 0.36, 0.86, 0.85),
    "east": (0.98, 0.42, 0.08, 0.85),
    "pine": (0.16, 0.34, 0.31, 0.95),
    "mountain": (0.52, 0.61, 0.72, 1.0),
}


def num(value):
    text = f"{value:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def vec(values):
    return f"Vector3({', '.join(num(v) for v in values)})"


class Scene:
    """Collects the parts of a Godot scene file. Identical meshes and shapes are shared."""

    def __init__(self):
        self.resources, self.ids, self.nodes, self.names = [], {}, [], {}
        self.scripts = []

    def resource(self, kind, **values):
        body = "\n".join(f"{key} = {value}" for key, value in values.items())
        key = (kind, body)
        if key not in self.ids:
            self.ids[key] = f"{kind}_{len(self.ids) + 1}"
            self.resources.append(f'[sub_resource type="{kind}" id="{self.ids[key]}"]\n{body}\n')
        return f'SubResource("{self.ids[key]}")'

    def script(self, path):
        name = Path(path).stem
        self.scripts.append(f'[ext_resource type="Script" path="res://{path}" id="{name}"]\n')
        return f'ExtResource("{name}")'

    def node(self, kind, name, parent, groups=(), **values):
        """Adds a node and returns its path. Repeated names get a number."""
        count = self.names[(parent, name)] = self.names.get((parent, name), 0) + 1
        if count > 1:
            name = f"{name}{count}"
        head = f'[node name="{name}" type="{kind}"'
        if parent is not None:
            head += f' parent="{parent}"'
        if groups:
            head += " groups=[" + ", ".join(f'"{g}"' for g in groups) + "]"
        lines = [head + "]"] + [f"{key} = {value}" for key, value in values.items() if value is not None]
        self.nodes.append("\n".join(lines) + "\n")
        return "." if parent is None else name if parent == "." else f"{parent}/{name}"

    def save(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        text = "\n".join(["[gd_scene format=3]\n"] + self.scripts + self.resources + self.nodes)
        path.write_text(text, encoding="utf-8", newline="\n")


scene = Scene()

# ---------------------------------------------------------------- materials, meshes and shapes


def material(name):
    r, g, b, rough = COLORS[name]
    extra = {}
    if name == "snow":
        extra = SNOW_TEXTURE
    elif name.startswith("ice"):
        extra = {"emission_enabled": "true", "emission": f"Color({r}, {g}, {b}, 1)",
                 "emission_energy_multiplier": 0.12}
    color = "Color(1, 1, 1, 1)" if name == "snow" else f"Color({r}, {g}, {b}, 1)"
    return scene.resource("StandardMaterial3D", albedo_color=color, roughness=rough, **extra)


def snow_texture():
    """Soft blue-white patches, so open snow isn't one flat color."""
    noise = scene.resource("FastNoiseLite", noise_type=1, seed=4, frequency=0.012, fractal_octaves=3)
    ramp = scene.resource("Gradient", offsets="PackedFloat32Array(0.25, 0.75)",
                          colors="PackedColorArray(0.80, 0.86, 0.93, 1, 0.93, 0.95, 0.98, 1)")
    texture = scene.resource("NoiseTexture2D", width=512, height=512, seamless="true",
                             color_ramp=ramp, noise=noise)
    return {"albedo_texture": texture, "uv1_scale": "Vector3(0.12, 0.12, 0.12)",
            "uv1_triplanar": "true", "uv1_world_triplanar": "true"}


SNOW_TEXTURE = snow_texture()


def box(color, w, h, d):
    return scene.resource("BoxMesh", material=material(color), size=vec((w, h, d)))


def cylinder(color, radius, height, top=None, sides=20):
    return scene.resource("CylinderMesh", material=material(color), height=num(height), rings=1,
                          top_radius=num(radius if top is None else top), bottom_radius=num(radius),
                          radial_segments=sides)


def box_shape(w, h, d):
    return scene.resource("BoxShape3D", size=vec((w, h, d)))


def cylinder_shape(radius, height):
    return scene.resource("CylinderShape3D", height=num(height), radius=num(radius))


def hull_shape(points):
    flat = ", ".join(num(v) for p in points for v in p)
    return scene.resource("ConvexPolygonShape3D", points=f"PackedVector3Array({flat})")


def mesh(parent, name, resource, at, turn=None, transform=None, shadow=True):
    place = {"transform": transform} if transform else {
        "position": vec(at), "rotation": vec(turn) if turn else None}
    return scene.node("MeshInstance3D", name, parent, **place,
                      cast_shadow=None if shadow else 0, mesh=resource)


class Prop:
    """One piece of cover. Its origin is on the ground, in the middle of its footprint."""

    def __init__(self, entry, twin):
        x, y, w, d, h, self.title, _ = entry
        self.w, self.d, self.h = w * M, d * M, h * M
        name = self.title.title().replace(" ", "")
        if self.title != plan.CENTER[5]:
            name += "East" if twin else "West"
        at = ((x + w / 2) * M, 0, -(y + d / 2) * M)
        self.path = scene.node("Node3D", name, "Cover", position=vec(at),
                               rotation=vec((0, math.pi, 0)) if twin else None)
        self.bodies = {}

    def mesh(self, name, resource, at, turn=None, **more):
        mesh(self.path, name, resource, at, turn, **more)

    def collide(self, layer, shape, at, turn=None):
        """WORLD stops everything, HIT_ONLY only shots, WALK_ONLY only walking."""
        if layer not in self.bodies:
            name = {WORLD: "Solid", HIT_ONLY: "HitShape", WALK_ONLY: "WalkShape"}[layer]
            self.bodies[layer] = scene.node("StaticBody3D", name, self.path,
                                            collision_layer=layer, collision_mask=0)
        scene.node("CollisionShape3D", "Shape", self.bodies[layer], position=vec(at),
                   rotation=vec(turn) if turn else None, shape=shape)

    def part(self, name, color, size, at):
        """A box that is drawn and that shots hit exactly."""
        self.mesh(name, box(color, *size), at)
        self.collide(HIT_ONLY, box_shape(*size), at)

    def fill(self, layer):
        """Makes the whole footprint solid, exactly as measured in the schematics."""
        self.collide(layer, box_shape(self.w, self.h, self.d), (0, self.h / 2, 0))


def drift(parent, length, at, along_x, width=0.32, height=0.13):
    """Snow blown against the foot of something. Only for looks."""
    shape = scene.resource("CapsuleMesh", material=material("snow"), radius=num(width),
                           height=num(length), radial_segments=24, rings=4)
    squash = num(height / width)
    if along_x:
        basis = f"0, 1, 0, 0, 0, {squash}, 1, 0, 0"
    else:
        basis = f"1, 0, 0, 0, 0, -{squash}, 0, 1, 0"
    mesh(parent, "Drift", shape, None, shadow=False,
         transform=f"Transform3D({basis}, {', '.join(num(v) for v in at)})")


# ---------------------------------------------------------------- cover


def palisade(p):
    count = round(p.d / 0.8)
    step, tip = p.d / count, 0.6
    radius, height = step / 2 - 0.015, p.h - tip
    rng = random.Random(1)
    p.fill(WALK_ONLY)
    p.part("Core", "dark_wood", (0.3, height - 0.05, p.d - 0.1), (0, (height - 0.05) / 2, 0))
    ring = [(radius * math.cos(a * math.tau / 10), -tip / 2, radius * math.sin(a * math.tau / 10))
            for a in range(10)]
    for i in range(count):
        z = -p.d / 2 + step * (i + 0.5)
        p.mesh("Log", cylinder(rng.choice(["bark_1", "bark_2", "bark_3"]), radius, height), (0, height / 2, z))
        p.collide(HIT_ONLY, cylinder_shape(radius, height), (0, height / 2, z))
        p.mesh("Tip", cylinder("cut_wood", radius, tip, 0), (0, height + tip / 2, z))
        p.collide(HIT_ONLY, hull_shape(ring + [(0, tip / 2, 0)]), (0, height + tip / 2, z))
        p.mesh("Snow", cylinder("snow", radius * 0.68, tip * 0.62, 0), (0, p.h - tip * 0.29, z))
    for y in (0.75, 2.1):
        p.part("Beam", "dark_wood", (p.w, 0.16, p.d - 0.2), (0, y, 0))
    for side in (-1, 1):
        drift(p.path, p.d + 0.3, (side * p.w / 2, 0, 0), False)


def log_pile(p):
    rows, columns = 4, 3
    radius = p.d / columns / 2
    top = p.h - 0.06
    rise = (top - radius * 2) / (rows - 1)
    rng = random.Random(3)
    along = (0, 0, QUARTER)
    p.fill(WALK_ONLY)
    for row in range(rows):
        for column in range(columns):
            length = p.w - rng.choice([0.02, 0.08, 0.14])
            at = (0, radius + rise * row, -p.d / 2 + radius * (2 * column + 1))
            p.mesh("Log", cylinder(rng.choice(["bark_1", "bark_2", "bark_3"]), radius, length), at, along)
            p.mesh("Cut", cylinder("cut_wood", radius * 0.84, length + 0.006), at, along)
            p.collide(HIT_ONLY, cylinder_shape(radius, length), at, along)
    for column in range(columns):
        at = (0, p.h - radius * 0.95, -p.d / 2 + radius * (2 * column + 1))
        p.mesh("Snow", cylinder("snow", radius * 0.95, p.w - 0.3), at, along)
    for side in (-1, 1):
        drift(p.path, p.w + 0.2, (0, 0, side * p.d / 2), True)


def block_stack(p, colors, core, rows, long, gap, snow):
    """Big cut blocks, laid like bricks. `long` is the usual block length."""
    p.fill(WORLD)
    rng = random.Random(5)
    height = (p.h - snow) / rows
    p.mesh("Core", box(core, p.w - 0.05, p.h - snow, p.d - 0.05), (0, (p.h - snow) / 2, 0))
    across = 2 if p.w > 3 else 1
    for row in range(rows):
        count = round(p.d / long)
        cuts = [p.d * i / count for i in range(count + 1)]
        if row % 2:
            cuts = [0] + [c + p.d / count / 2 for c in cuts[:-1]] + [p.d]
        for a, b in zip(cuts, cuts[1:]):
            split = p.w * (0.5 if across == 1 else 0.4 if row % 2 else 0.6)
            for left, right in ([(0, p.w)] if across == 1 else [(0, split), (split, p.w)]):
                size = (right - left - gap, height - gap, b - a - gap)
                # Outer faces stay flush with the footprint, only the seams between blocks open up.
                at = ((left + right) / 2 - p.w / 2, height * (row + 0.5), (a + b) / 2 - p.d / 2)
                size = (size[0] + gap / 2, size[1], size[2] + (gap / 2 if a == 0 or b == p.d else 0))
                at = (at[0] + (gap / 4 if left > 0 else -gap / 4 if right < p.w else 0), at[1],
                      at[2] + (-gap / 4 if a == 0 else gap / 4 if b == p.d else 0))
                p.mesh("Block", box(rng.choice(colors), *size), at)
    p.mesh("Snow", box("snow", p.w, snow, p.d), (0, p.h - snow / 2, 0))
    for side in (-1, 1):
        drift(p.path, p.d + 0.2, (side * p.w / 2, 0, 0), False)
        drift(p.path, p.w + 0.2, (0, 0, side * p.d / 2), True)


def ice_block(p):
    block_stack(p, ["ice_1", "ice_2"], "ice_core", 3, 1.6, 0.03, 0.1)


def monolith(p):
    block_stack(p, ["stone_1", "stone_2", "stone_3"], "stone_core", 3, 1.6, 0.04, 0.14)


def woodshed(p):
    wall, inset = 2.5, 0.1
    w, d = p.w - inset * 2, p.d - inset * 2
    p.fill(WALK_ONLY)
    p.part("Walls", "plank", (w, wall, d), (0, wall / 2, 0))
    for x in (-1, 1):
        for z in (-1, 1):
            p.part("Post", "dark_wood", (0.22, wall, 0.22),
                   (x * (p.w / 2 - 0.12), wall / 2, z * (p.d / 2 - 0.12)))
    for i in range(1, 10):     # lines between the planks
        p.mesh("Line", box("dark_wood", 0.025, wall, 0.004), (-w / 2 + w * i / 10, wall / 2, -d / 2), shadow=False)
    for i in range(1, 5):
        p.mesh("Line", box("dark_wood", w + 0.004, wall, 0.025), (0, wall / 2, -d / 2 + d * i / 5), shadow=False)
    # Firewood stacked in the open front, which faces the middle of the map.
    p.part("Opening", "dark_wood", (w - 0.7, 2.0, 0.02), (0, 1.12, d / 2 + 0.01))
    rng = random.Random(8)
    radius, face = 0.155, (w - 0.8, 1.86)
    columns, rows = int(face[0] / (radius * 2)), int(face[1] / (radius * 2))
    for row in range(rows):
        for column in range(columns - row % 2):
            at = ((column - (columns - 1) / 2 + (row % 2) * 0.5) * radius * 2,
                  0.14 + radius + row * radius * 2, d / 2 + 0.03)
            p.mesh("Firewood", cylinder(rng.choice(["bark_1", "bark_3"]), radius * 0.97, 0.08, sides=12),
                   at, (QUARTER, 0, 0), shadow=False)
            p.mesh("Cut", cylinder("cut_wood", radius * 0.8, 0.084, sides=12), at, (QUARTER, 0, 0), shadow=False)
    p.collide(HIT_ONLY, box_shape(w - 0.8, rows * radius * 2, 0.07),
              (0, 0.14 + rows * radius, d / 2 + 0.035))
    eave = 0.08
    p.part("Eaves", "dark_wood", (p.w, eave, p.d), (0, wall + eave / 2, 0))
    base, rise = wall + eave, p.h - wall - eave
    prism = scene.resource("PrismMesh", material=material("snow"), size=vec((p.d, rise, p.w)))
    p.mesh("Roof", prism, (0, base + rise / 2, 0), (0, QUARTER, 0))
    p.collide(HIT_ONLY, hull_shape([(x * p.w / 2, y, z * p.d / 2) for x in (-1, 1)
                                    for y, z in ((base, -1), (base, 1), (p.h, 0))]), (0, 0, 0))
    drift(p.path, p.w + 0.2, (0, 0, -p.d / 2), True)
    for side in (-1, 1):
        drift(p.path, p.d + 0.2, (side * p.w / 2, 0, 0), False)


def snow_berm(p):
    radius = p.w / 2
    shape = scene.resource("CapsuleMesh", material=material("snow"), radius=num(radius),
                           height=num(p.d), radial_segments=32, rings=8)
    p.mesh("Mound", shape, None,
           transform=f"Transform3D(1, 0, 0, 0, 0, -{num(p.h / radius)}, 0, 1, 0, 0, 0, 0)")
    points = []
    for end in (-1, 1):
        for i in range(4):             # from the straight part out to the rounded tip
            out = math.sin(i / 3 * QUARTER) * radius
            size = math.cos(i / 3 * QUARTER)
            points += [(radius * size * math.cos(a / 8 * math.pi), p.h * size * math.sin(a / 8 * math.pi),
                        end * (p.d / 2 - radius + out)) for a in range(9)]
    p.collide(WORLD, hull_shape(sorted({tuple(round(v, 4) + 0.0 for v in q) for q in points})), (0, 0, 0))


def crate(p):
    p.fill(WALK_ONLY)
    count = max(1, round(p.h / 1.4))   # the tall crate is two crates on top of each other
    beam, inset, snow = 0.16, 0.05, 0.06
    height = (p.h - snow) / count
    w, d = p.w, p.d
    for i in range(count):
        y = height * i
        p.part("Box", "crate", (w - inset * 2, height - 0.04, d - inset * 2), (0, y + height / 2, 0))
        for x in (-1, 1):
            for z in (-1, 1):
                p.part("Post", "crate_frame", (beam, height - 0.01, beam),
                       (x * (w - beam) / 2, y + height / 2, z * (d - beam) / 2))
        for up in (y + beam / 2 + 0.005, y + height - beam / 2 - 0.005):
            for side in (-1, 1):
                p.part("Beam", "crate_frame", (w - beam * 2, beam, beam), (0, up, side * (d - beam) / 2))
                p.part("Beam", "crate_frame", (beam, beam, d - beam * 2), (side * (w - beam) / 2, up, 0))
    p.part("Snow", "snow", (w - 0.04, snow, d - 0.04), (0, p.h - snow / 2, 0))


BUILD = {"Palisade": palisade, "Log pile": log_pile, "Ice block": ice_block, "Woodshed": woodshed,
         "Snow berm": snow_berm, "Low crate": crate, "Tall crate": crate, "Monolith": monolith}

# ---------------------------------------------------------------- the yard


def light_and_air():
    sky = scene.resource("ProceduralSkyMaterial", sky_top_color="Color(0.36, 0.55, 0.78, 1)",
                         sky_horizon_color="Color(0.80, 0.87, 0.94, 1)", sky_curve=0.12,
                         ground_bottom_color="Color(0.70, 0.77, 0.85, 1)",
                         ground_horizon_color="Color(0.80, 0.87, 0.94, 1)", sun_angle_max=12.0)
    environment = scene.resource(
        "Environment", background_mode=2, sky=scene.resource("Sky", sky_material=sky),
        ambient_light_source=2, ambient_light_color="Color(0.77, 0.83, 0.92, 1)", ambient_light_energy=0.68,
        tonemap_mode=2, tonemap_white=1.6, ssao_enabled="true", ssao_radius=0.8, ssao_intensity=1.5,
        fog_enabled="true", fog_light_color="Color(0.80, 0.87, 0.94, 1)", fog_density=0.004,
        fog_sky_affect=0.0)
    scene.node("WorldEnvironment", "Environment", ".", environment=environment)
    # From the south, so neither base has to look into the sun.
    scene.node("DirectionalLight3D", "Sun", ".", rotation=vec((-0.85, 0.2, 0)),
               light_color="Color(1, 0.95, 0.86, 1)", light_energy=0.95, shadow_enabled="true",
               shadow_blur=1.4, directional_shadow_max_distance=70.0)
    flake = scene.resource("SphereMesh", radius=0.017, height=0.034, radial_segments=8, rings=4,
                           material=scene.resource("StandardMaterial3D", shading_mode=0,
                                                   albedo_color="Color(1, 1, 1, 1)"))
    falling = scene.resource(
        "ParticleProcessMaterial", emission_shape=3, emission_box_extents=vec((HX + 2, 0.5, HZ + 2)),
        direction="Vector3(0.25, -1, 0.1)", spread=8.0, initial_velocity_min=0.9, initial_velocity_max=1.5,
        gravity="Vector3(0, 0, 0)", scale_min=0.6, scale_max=1.3)
    scene.node("GPUParticles3D", "Snowfall", ".", position="Vector3(0, 9.5, 0)", cast_shadow=0, amount=2200,
               lifetime=10.0, preprocess=10.0, process_material=falling, draw_pass_1=flake,
               visibility_aabb=f"AABB({num(-HX - 5)}, -15, {num(-HZ - 5)}, {num(HX * 2 + 10)}, 17, {num(HZ * 2 + 10)})")


def yard():
    top = scene.node("Node3D", "Yard", ".")
    thick, cap = 0.8, 0.3

    def solid(name, color, size, at):
        body = scene.node("StaticBody3D", name, top, position=vec(at), collision_mask=0)
        mesh(body, "Mesh", box(color, *size), (0, 0, 0))
        scene.node("CollisionShape3D", "Shape", body, shape=box_shape(*size))
        return body

    solid("Ground", "snow", (HX * 2 + thick * 2, 0.4, HZ * 2 + thick * 2), (0, -0.2, 0))
    walls = [("WallNorth", 0, -1), ("WallSouth", 0, 1), ("WallWest", -1, 0), ("WallEast", 1, 0)]
    for name, sx, sz in walls:
        length = (HX * 2 + thick * 2) if sz else HZ * 2
        turn = lambda along, up, out: (along, up, out * sz) if sz else (out * sx, up, along)
        size = lambda along, up, out: (along, up, out) if sz else (out, up, along)
        edge = HZ if sz else HX
        body = solid(name, "wall", size(length, WALL - cap, thick), turn(0, (WALL - cap) / 2, edge + thick / 2))
        # Everything below is measured from the middle of this wall.
        y0, inner = -(WALL - cap) / 2, -thick / 2
        mesh(body, "Snow", box("snow", *size(length + 0.1, cap, thick + 0.16)), turn(0, y0 + WALL - cap / 2, 0))
        base = size(length, 0.5, 0.03)
        mesh(body, "Base", box("wall_base", *base), turn(0, y0 + 0.25, inner - 0.015))
        scene.node("CollisionShape3D", "BaseShape", body, position=vec(turn(0, y0 + 0.25, inner - 0.015)),
                   shape=box_shape(*base))
        span = HX if sz else HZ
        for i in range(-int(span / 3.2), int(span / 3.2) + 1):   # one line per 128 unit grid square
            mesh(body, "Line", box("wall_line", *size(0.05, WALL - cap - 0.5, 0.006)),
                 turn(i * 3.2, 0.25, inner), shadow=False)
        mesh(body, "Line", box("wall_line", *size(length, 0.05, 0.006)), turn(0, y0 + 3.4, inner), shadow=False)
        if sx:
            team = "west" if sx < 0 else "east"
            for along in (-6.4, 0, 6.4):
                mesh(body, "Banner", box(team, *size(1.5, 2.3, 0.008)), turn(along, y0 + 4.3, inner), shadow=False)
        drift(body, length, turn(0, y0, inner - 0.03), bool(sz), 0.45, 0.2)

    rx, rz = plan.POND[0] * M, plan.POND[1] * M
    flat = lambda x, z, up: f"Transform3D({num(x)}, 0, 0, 0, 1, 0, 0, 0, {num(z)}, 0, {up}, 0)"
    mesh(top, "Shore", cylinder("shore", 1, 0.002, sides=72), None, transform=flat(rx + 0.25, rz + 0.25, 0.001), shadow=False)
    mesh(top, "Pond", cylinder("pond", 1, 0.002, sides=72), None, transform=flat(rx, rz, 0.002), shadow=False)
    rng = random.Random(12)
    for _ in range(9):                 # cracks in the ice
        angle, reach = rng.uniform(0, math.tau), rng.uniform(0.62, 0.8)
        x, z, heading = rx * reach * math.cos(angle), rz * reach * math.sin(angle), rng.uniform(0, math.tau)
        for _ in range(4):
            length = rng.uniform(0.35, 0.8)
            nx, nz = x + math.cos(heading) * length, z - math.sin(heading) * length
            if (nx / rx) ** 2 + (nz / rz) ** 2 > 0.92:
                break
            mesh(top, "Crack", box("crack", round(length, 1), 0.001, 0.03), ((x + nx) / 2, 0.0033, (z + nz) / 2),
                 (0, heading, 0), shadow=False)
            x, z, heading = nx, nz, heading + rng.uniform(-0.8, 0.8)


def scenery():
    """Pines and mountains behind the walls. Nothing here can be reached."""
    top = scene.node("Node3D", "Scenery", ".")
    rng = random.Random(21)
    spots = [(x, side * (HZ + rng.uniform(4, 8))) for side in (-1, 1) for x in range(-24, 25, 6)]
    spots += [(side * (HX + rng.uniform(4, 8)), z) for side in (-1, 1) for z in range(-13, 14, 6)]
    for x, z in spots:
        size = rng.choice([0.9, 1.0, 1.15, 1.3])
        tree = scene.node("Node3D", "Pine", top, position=vec((x + rng.uniform(-1.5, 1.5), 0, z)),
                          rotation=vec((0, rng.uniform(0, 6), 0)), scale=vec((size, size, size)))
        for y, radius, height in ((3.4, 2.5, 4.2), (5.8, 2.0, 3.6), (8.0, 1.4, 3.0)):
            mesh(tree, "Branches", cylinder("pine", radius, height, 0, 9), (0, y, 0), shadow=False)
            mesh(tree, "Snow", cylinder("snow", radius * 0.62, height * 0.6, 0, 9), (0, y + height * 0.215, 0), shadow=False)
    for i in range(13):
        angle, away = i / 13 * math.tau + rng.uniform(-0.12, 0.12), rng.uniform(60, 66)
        height, radius = rng.choice([17, 21, 26]), rng.choice([15, 18])
        hill = scene.node("Node3D", "Mountain", top, rotation=vec((0, rng.uniform(0, 6), 0)),
                          position=vec((away * math.cos(angle), 0, away * math.sin(angle))))
        mesh(hill, "Rock", cylinder("mountain", radius, height, 0, 7), (0, height / 2, 0), shadow=False)
        mesh(hill, "Snow", cylinder("snow", radius * 0.47, height * 0.46, 0, 7), (0, height * 0.775, 0), shadow=False)


def spawns():
    top = scene.node("Node3D", "Spawns", ".")
    for team, places, turn in (("West", plan.W_SPAWNS, -QUARTER), ("East", plan.E_SPAWNS, QUARTER)):
        side = scene.node("Node3D", team, top)
        for i, (x, y) in enumerate(places, 1):
            scene.node("Marker3D", f"Spawn{i}_", side, groups=(f"{team.lower()}_spawns",),
                       position=vec((x * M, 0, -y * M)), rotation=vec((0, turn, 0)))


def patrol():
    """Enemies walk between the pickup spots of the schematics, except the ones inside the bases."""
    top = scene.node("Node3D", "PatrolSpots", ".")
    behind_palisade = abs(plan.HALF[0][0])
    for name, x, y in plan.ITEMS:
        if abs(x) < behind_palisade:
            side = "West" if x < 0 else "East"
            scene.node("Marker3D", name.replace("-", "") + side, top, groups=("patrol_spots",),
                       position=vec((x * M, 0, -y * M)))


def walk_area():
    """Filled in when the map loads, see scripts/walk_area.gd."""
    # The 0.5 m radius keeps enemies clear of corners.
    ground = scene.resource(
        "NavigationMesh", geometry_parsed_geometry_type=1, geometry_collision_mask=WORLD | WALK_ONLY,
        geometry_source_geometry_mode=1, geometry_source_group_name='&"walk_map"', agent_height=2.0,
        agent_radius=0.5, agent_max_climb=0.25)
    scene.node("NavigationRegion3D", "WalkArea", ".", navigation_mesh=ground,
               script=scene.script("scripts/walk_area.gd"))


if __name__ == "__main__":
    plan.check()
    scene.node("Node3D", "FySnow", None, groups=("walk_map",))
    light_and_air()
    yard()
    scene.node("Node3D", "Cover", ".")
    for entry in plan.HALF:
        BUILD[entry[5]](Prop(entry, False))
    for entry in plan.HALF:
        BUILD[entry[5]](Prop(plan.rot_box(entry), True))
    BUILD[plan.CENTER[5]](Prop(plan.CENTER, False))
    spawns()
    patrol()
    scenery()
    walk_area()
    scene.save(OUT)
    print(f"Saved {OUT.relative_to(ROOT).as_posix()}: {len(plan.BOXES)} pieces of cover, {len(scene.nodes)} parts")
