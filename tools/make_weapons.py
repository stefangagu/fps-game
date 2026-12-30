#!/usr/bin/env python3
"""Makes every weapon from simple shapes: the one in the player's hands, and the one others see.

Change the numbers or shapes and run it again:
    python3 tools/make_weapons.py

Sizes are in meters. The barrel points to -z, and every weapon has its grip in the same place, so
the right hand is the same for all of them.
"""
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "scenes" / "weapons"

# color, roughness, metallic
MATERIALS = {
    "steel": ((0.33, 0.37, 0.43), 0.75, 0.1),
    "frame": ((0.2, 0.22, 0.26), 0.6, 0.2),
    "dark": ((0.09, 0.1, 0.12), 0.7, 0.0),
    "silver": ((0.68, 0.71, 0.76), 0.5, 0.2),
    "wood": ((0.52, 0.27, 0.11), 0.65, 0.0),
    "rust": ((0.4, 0.2, 0.12), 0.6, 0.1),
    "glove": ((0.93, 0.56, 0.3), 0.85, 0.0),
    "sleeve": ((0.2, 0.33, 0.47), 0.95, 0.0),
}
GRIP_AT = (0, -0.07, 0.066)
GRIP_TILT = (-0.25, 0, 0)


def num(value):
    return f"{value:.5f}".rstrip("0").rstrip(".") if value else "0"


def vec(v):
    return f"Vector3({', '.join(num(x) for x in v)})"


def box(name, color, size, at, tilt=(0, 0, 0)):
    return name, color, ("BoxMesh", f"size = {vec(size)}"), at, tilt


def tube(name, color, radius, length, at):
    """A cylinder along the barrel."""
    shape = f"top_radius = {num(radius)}\nbottom_radius = {num(radius)}\nheight = {num(length)}\nradial_segments = 16"
    return name, color, ("CylinderMesh", shape), at, (1.5708, 0, 0)


def wedge(name, color, size, at, tilt=(0, 0, 0)):
    """Pointed at the top."""
    return name, color, ("PrismMesh", f"size = {vec(size)}"), at, tilt


def capsule(name, color, radius, length, at, tilt):
    return name, color, ("CapsuleMesh", f"radius = {num(radius)}\nheight = {num(length)}"), at, tilt


RIGHT_HAND = [
    capsule("Hand", "glove", 0.036, 0.115, (0.002, -0.074, 0.074), GRIP_TILT),
    capsule("Finger", "glove", 0.009, 0.075, (0.02, -0.036, 0.026), (1.4708, 0, 0)),
    capsule("Thumb", "glove", 0.01, 0.07, (-0.021, -0.022, 0.044), (1.7208, 0, 0)),
    capsule("Forearm", "sleeve", 0.043, 0.42, (0.052, -0.239, 0.239), (-0.927, 0.318, 0)),
]
# Comes from below on the left.
LEFT_HAND = [
    capsule("Hand", "glove", 0.036, 0.115, (0, 0, 0), (-0.927, -0.598, 0)),
    capsule("Thumb", "glove", 0.01, 0.07, (-0.012, 0.034, 0.012), (-0.35, 0, -0.2)),
    capsule("Forearm", "sleeve", 0.043, 0.42, (-0.108, -0.144, 0.158), (-0.927, -0.598, 0)),
]
# Holds the front of a long weapon from below, with the thumb along its left side.
SUPPORT_HAND = [
    capsule("Hand", "glove", 0.037, 0.12, (0, 0, 0), (-1.25, -0.35, 0)),
    capsule("Thumb", "glove", 0.011, 0.075, (-0.026, 0.03, -0.012), (1.45, 0, 0)),
    capsule("Forearm", "sleeve", 0.045, 0.5, (-0.125, -0.142, 0.217), (-1.0, -0.523, 0)),
]
TRIGGER = [
    box("GuardFront", "frame", (0.012, 0.032, 0.006), (0, -0.038, -0.012)),
    box("GuardBottom", "frame", (0.012, 0.006, 0.056), (0, -0.053, 0.014)),
    box("Trigger", "dark", (0.007, 0.026, 0.007), (0, -0.034, 0.02), (0.25, 0, 0)),
]


def grooves(first, count, size, step=0.012, y=0.002, color="dark"):
    return [box(f"Groove{i + 1}", color, size, (0, y, first + i * step)) for i in range(count)]


# Every weapon: its numbers, the fixed parts, the slide (moves with every shot) and the magazine.
WEAPONS = {
    "glock": dict(
        numbers=dict(title="Glock", price=0, kill_money=400,
                     body_damage=27, head_damage=60, rounds_per_minute=400, is_automatic=False,
                     magazine_size=15, reload_time=1.4,
                     recoil_up=1.3, recoil_side=0.2, recoil_recovery=11.0, kick_back=0.05, kick_up_degrees=9.0),
        at=(0.17, -0.15, -0.42), sound="gunshot", volume=-6.0,
        muzzle=(0, 0.02, -0.15), flash=1.0,
        parts=[
            tube("Barrel", "dark", 0.009, 0.03, (0, 0.02, -0.13)),
            box("Frame", "frame", (0.03, 0.026, 0.18), (0, -0.011, -0.012)),
            box("Grip", "dark", (0.03, 0.115, 0.05), GRIP_AT, GRIP_TILT),
            *TRIGGER,
        ],
        slide_at=(0, 0.02, -0.012),
        slide=[
            box("SlideBody", "steel", (0.034, 0.036, 0.21), (0, 0, 0)),
            box("FrontSight", "dark", (0.006, 0.01, 0.012), (0, 0.022, -0.093)),
            box("RearSight", "dark", (0.024, 0.01, 0.012), (0, 0.022, 0.092)),
            *grooves(0.05, 4, (0.0355, 0.024, 0.004)),
        ],
        magazine_at=GRIP_AT, magazine_tilt=GRIP_TILT, hand_below=0.088,
        magazine=[
            box("Body", "steel", (0.022, 0.108, 0.04), (0, 0, 0)),
            box("Base", "frame", (0.032, 0.01, 0.053), (0, -0.0625, 0)),
        ],
    ),
    "tech_9": dict(
        numbers=dict(title="Tech-9", price=500, kill_money=350,
                     body_damage=34, head_damage=55, rounds_per_minute=600, is_automatic=False,
                     magazine_size=18, reload_time=1.6,
                     recoil_up=1.7, recoil_side=0.5, recoil_recovery=11.0, kick_back=0.045, kick_up_degrees=8.0),
        at=(0.17, -0.15, -0.42), sound="shot_tech_9", volume=-7.0,
        muzzle=(0, 0.022, -0.27), flash=0.9,
        parts=[
            box("Receiver", "frame", (0.036, 0.046, 0.25), (0, 0.018, 0.0)),
            tube("Shroud", "dark", 0.017, 0.12, (0, 0.022, -0.18)),
            *[tube(f"Ring{i + 1}", "steel", 0.0185, 0.007, (0, 0.022, -0.145 - i * 0.026)) for i in range(4)],
            tube("Barrel", "steel", 0.008, 0.02, (0, 0.022, -0.248)),
            box("MagazineWell", "frame", (0.03, 0.045, 0.046), (0, -0.022, -0.05)),
            box("Grip", "dark", (0.03, 0.115, 0.046), GRIP_AT, GRIP_TILT),
            box("FrontSight", "dark", (0.006, 0.018, 0.01), (0, 0.048, -0.115)),
            box("RearSight", "dark", (0.022, 0.012, 0.01), (0, 0.046, 0.112)),
            *TRIGGER,
        ],
        # A knob on the left.
        slide_at=(-0.024, 0.026, -0.05),
        slide=[box("Knob", "steel", (0.022, 0.012, 0.014), (0, 0, 0))],
        magazine_at=(0, -0.1, -0.05), magazine_tilt=(0.06, 0, 0), hand_below=0.09,
        magazine=[
            box("Body", "steel", (0.022, 0.16, 0.034), (0, 0, 0)),
            box("Base", "dark", (0.028, 0.01, 0.042), (0, -0.083, 0)),
        ],
    ),
    "deagle": dict(
        numbers=dict(title="Deagle", price=1000, kill_money=300,
                     body_damage=60, head_damage=120, rounds_per_minute=150, is_automatic=False,
                     magazine_size=7, reload_time=1.6,
                     recoil_up=5.0, recoil_side=0.8, recoil_recovery=8.0, kick_back=0.09, kick_up_degrees=20.0),
        at=(0.17, -0.155, -0.43), sound="shot_deagle", volume=-3.0,
        muzzle=(0, 0.026, -0.2), flash=1.5,
        parts=[
            box("BarrelBlock", "silver", (0.036, 0.034, 0.12), (0, 0.027, -0.13)),
            box("Rib", "silver", (0.018, 0.01, 0.12), (0, 0.048, -0.13)),
            tube("Barrel", "dark", 0.011, 0.012, (0, 0.027, -0.187)),
            box("FrontSight", "dark", (0.006, 0.012, 0.014), (0, 0.058, -0.178)),
            box("Frame", "silver", (0.034, 0.03, 0.24), (0, -0.007, -0.04)),
            box("Grip", "dark", (0.036, 0.122, 0.056), GRIP_AT, GRIP_TILT),
            *TRIGGER,
        ],
        slide_at=(0, 0.031, 0.022),
        slide=[
            box("SlideBody", "silver", (0.043, 0.046, 0.18), (0, 0, 0)),
            box("RearSight", "dark", (0.026, 0.012, 0.012), (0, 0.028, 0.078)),
            *grooves(0.04, 4, (0.0445, 0.03, 0.004)),
        ],
        magazine_at=GRIP_AT, magazine_tilt=GRIP_TILT, hand_below=0.092,
        magazine=[
            box("Body", "steel", (0.026, 0.114, 0.044), (0, 0, 0)),
            box("Base", "silver", (0.038, 0.012, 0.059), (0, -0.067, 0)),
        ],
    ),
    "m4": dict(
        numbers=dict(title="M4", price=2800, kill_money=200,
                     body_damage=28, head_damage=90, rounds_per_minute=700, is_automatic=True,
                     magazine_size=30, reload_time=2.0,
                     recoil_up=0.8, recoil_side=0.25, recoil_recovery=8.0, kick_back=0.022, kick_up_degrees=1.2),
        at=(0.15, -0.165, -0.34), sound="shot_m4", volume=-7.0,
        muzzle=(0, 0.022, -0.53), flash=1.1,
        parts=[
            box("Receiver", "frame", (0.04, 0.062, 0.21), (0, 0.004, -0.02)),
            box("Handguard", "dark", (0.044, 0.05, 0.19), (0, 0.018, -0.22)),
            *[box(f"Rib{i + 1}", "frame", (0.0465, 0.052, 0.006), (0, 0.018, -0.15 - i * 0.028)) for i in range(6)],
            tube("Barrel", "steel", 0.0085, 0.18, (0, 0.022, -0.4)),
            tube("MuzzleBrake", "dark", 0.013, 0.045, (0, 0.022, -0.495)),
            box("SightPost", "dark", (0.012, 0.05, 0.016), (0, 0.048, -0.335), (0.25, 0, 0)),
            box("FrontSight", "dark", (0.005, 0.016, 0.006), (0, 0.078, -0.34)),
            box("HandleFront", "frame", (0.012, 0.03, 0.014), (0, 0.048, -0.075)),
            box("HandleBack", "frame", (0.012, 0.03, 0.02), (0, 0.048, 0.05)),
            box("HandleTop", "frame", (0.018, 0.012, 0.15), (0, 0.068, -0.012)),
            box("Grip", "dark", (0.03, 0.105, 0.044), GRIP_AT, GRIP_TILT),
            tube("StockTube", "dark", 0.015, 0.12, (0, 0.012, 0.14)),
            box("Stock", "dark", (0.034, 0.1, 0.13), (0, -0.012, 0.25)),
            *TRIGGER,
        ],
        # The bolt behind the opening on the right.
        slide_at=(0.0205, 0.016, -0.03),
        slide=[box("Bolt", "steel", (0.004, 0.018, 0.055), (0, 0, 0))],
        magazine_at=(0, -0.082, -0.07), magazine_tilt=(0.12, 0, 0), hand_below=0.095,
        magazine=[
            box("Body", "steel", (0.026, 0.13, 0.052), (0, 0, 0)),
            box("Base", "dark", (0.03, 0.01, 0.058), (0, -0.068, 0)),
        ],
        support_at=(-0.004, -0.026, -0.235),
    ),
    "ak_47": dict(
        numbers=dict(title="AK-47", price=3000, kill_money=200,
                     body_damage=36, head_damage=110, rounds_per_minute=600, is_automatic=True,
                     magazine_size=30, reload_time=2.2,
                     recoil_up=1.2, recoil_side=2.2, recoil_recovery=7.0, kick_back=0.035, kick_up_degrees=2.2),
        at=(0.15, -0.165, -0.34), sound="shot_ak_47", volume=-6.0,
        muzzle=(0, 0.018, -0.56), flash=1.3,
        parts=[
            box("Receiver", "steel", (0.038, 0.05, 0.23), (0, 0, -0.015)),
            box("Cover", "frame", (0.034, 0.018, 0.17), (0, 0.032, 0.005)),
            box("Handguard", "wood", (0.044, 0.04, 0.16), (0, 0.004, -0.21)),
            box("UpperGuard", "wood", (0.034, 0.026, 0.12), (0, 0.042, -0.2)),
            tube("GasTube", "steel", 0.009, 0.12, (0, 0.044, -0.31)),
            box("GasBlock", "steel", (0.016, 0.044, 0.018), (0, 0.032, -0.368)),
            tube("Barrel", "steel", 0.0085, 0.25, (0, 0.018, -0.41)),
            tube("MuzzleBrake", "dark", 0.012, 0.03, (0, 0.018, -0.54)),
            box("SightPost", "dark", (0.012, 0.05, 0.014), (0, 0.044, -0.49)),
            box("FrontSight", "dark", (0.005, 0.014, 0.006), (0, 0.074, -0.49)),
            box("RearSight", "dark", (0.02, 0.016, 0.03), (0, 0.05, -0.115)),
            box("Grip", "wood", (0.03, 0.1, 0.042), GRIP_AT, GRIP_TILT),
            box("Stock", "wood", (0.034, 0.058, 0.23), (0, -0.026, 0.205), (0.14, 0, 0)),
            box("StockEnd", "dark", (0.036, 0.09, 0.012), (0, -0.045, 0.322)),
            *TRIGGER,
        ],
        # The handle on the right.
        slide_at=(0.026, 0.014, -0.06),
        slide=[box("Handle", "dark", (0.024, 0.01, 0.012), (0, 0, 0))],
        magazine_at=(0, -0.08, -0.08), magazine_tilt=(0, 0, 0), hand_below=0.11,
        # Curved forward, in three pieces.
        magazine=[
            box("Top", "rust", (0.026, 0.066, 0.05), (0, 0.022, 0.004), (0.1, 0, 0)),
            box("Middle", "rust", (0.026, 0.062, 0.05), (0, -0.03, -0.006), (0.32, 0, 0)),
            box("Bottom", "rust", (0.026, 0.06, 0.05), (0, -0.076, -0.028), (0.56, 0, 0)),
        ],
        support_at=(-0.004, -0.032, -0.225),
    ),
}


# The blade points up along the handle here, and the whole knife leans forward out of the fist.
KNIFE = dict(
    numbers=dict(title="Knife", price=0, kill_money=1500,
                 body_damage=50, head_damage=50, rounds_per_minute=120, is_automatic=True,
                 draw_time=0.3, run_speed=1.3, reach=1.7),
    at=(0.21, -0.16, -0.4),
    lean=(-0.8, 0.25, 0.35),
    parts=[
        box("Handle", "dark", (0.026, 0.13, 0.034), (0, 0, 0)),
        box("HandleEnd", "steel", (0.03, 0.012, 0.038), (0, -0.07, 0)),
        box("Guard", "steel", (0.03, 0.012, 0.066), (0, 0.07, 0)),
        box("Blade", "silver", (0.007, 0.15, 0.038), (0, 0.15, 0)),
        wedge("Tip", "silver", (0.038, 0.055, 0.007), (0, 0.2525, 0), (0, 1.5708, 0)),
    ],
)


class Scene:
    def __init__(self, in_hand):
        self.in_hand = in_hand
        self.ext, self.sub, self.nodes = [], {}, []

    def link(self, kind, path, id):
        self.ext.append(f'[ext_resource type="{kind}" path="res://{path}" id="{id}"]')

    def material(self, name):
        color, roughness, metallic = MATERIALS[name]
        lines = [f"albedo_color = Color({', '.join(num(c) for c in color)}, 1)", f"roughness = {num(roughness)}",
                 f"metallic = {num(metallic)}", "metallic_specular = 0.3"]
        if self.in_hand:
            # Drawn a little closer than it is, so it never pokes into a wall.
            lines += ["use_z_clip_scale = true", "z_clip_scale = 0.45"]
        self.sub.setdefault(name, ("StandardMaterial3D", "\n".join(lines)))

    def node(self, name, parent, kind="Node3D", **values):
        lines = [f'[node name="{name}" type="{kind}"' + (f' parent="{parent}"' if parent else "") + "]"]
        self.nodes.append("\n".join(lines + [f"{key} = {value}" for key, value in values.items()]))

    def parts(self, parent, parts):
        for name, color, (kind, shape), at, tilt in parts:
            self.material(color)
            id = f"mesh_{len(self.sub)}"
            text = f'material = SubResource("{color}")\n{shape}'
            for known, value in self.sub.items():
                if value == (kind, text):
                    id = known
            self.sub[id] = (kind, text)
            values = dict(position=vec(at))
            if any(tilt):
                values["rotation"] = vec(tilt)
            if self.in_hand:
                values["cast_shadow"] = 0
            self.node(name, parent, "MeshInstance3D", **values, mesh=f'SubResource("{id}")')

    def root(self, w, script, links, gloves, sleeves):
        self.link("Script", f"scripts/{script}.gd", script)
        paths = lambda names: "[" + ", ".join(f'NodePath("{n}")' for n in names) + "]"
        lines = [f'[node name="{w["numbers"]["title"]}" type="Node3D" node_paths=PackedStringArray('
                 + ", ".join(f'"{key}"' for key in [*links, "gloves", "sleeves"]) + ")]",
                 f"position = {vec(w['at'])}", "rotation = Vector3(0.02, 0.05, 0)", f'script = ExtResource("{script}")']
        for key, value in w["numbers"].items():
            lines.append(f"{key} = " + (f'"{value}"' if isinstance(value, str) else str(value).lower()))
        lines += [f'{key} = NodePath("{path}")' for key, path in links.items()]
        lines += [f"gloves = {paths(gloves)}", f"sleeves = {paths(sleeves)}"]
        self.nodes.append("\n".join(lines))

    def save(self, name):
        subs = [f'[sub_resource type="{kind}" id="{id}"]\n{text}' for id, (kind, text) in self.sub.items()]
        text = "\n\n".join(["[gd_scene format=3]", *(["\n".join(self.ext)] if self.ext else []), *subs, *self.nodes])
        (OUT / f"{name}.tscn").write_text(text + "\n", encoding="utf-8", newline="\n")


def in_hand(id, w):
    s = Scene(True)
    s.link("PackedScene", "scenes/effects/muzzle_flash.tscn", "flash_scene")
    for sound in [w["sound"], "empty_click", "magazine_out", "magazine_in", "slide_snap"]:
        s.link("AudioStream", f"sounds/{sound}.wav", sound)
    s.sub["shot_sounds"] = ("AudioStreamRandomizer", "random_pitch = 1.05\nrandom_volume_offset_db = 1.0\n"
                            f'streams_count = 1\nstream_0/stream = ExtResource("{w["sound"]}")')
    hands = ["", "Magazine/LoadingHand/"] + (["SupportHand/"] if "support_at" in w else [])
    gloves = [h + part for h in hands for part in (["Hand", "Finger", "Thumb"] if not h else ["Hand", "Thumb"])]
    links = dict(slide="Slide", muzzle_flash="MuzzleFlash", magazine="Magazine", loading_hand="Magazine/LoadingHand")
    if "support_at" in w:
        links["support_hand"] = "SupportHand"
    s.root(w, "gun", links, gloves, [h + "Forearm" for h in hands])
    s.parts(".", w["parts"])
    s.node("Slide", ".", position=vec(w["slide_at"]))
    s.parts("Slide", w["slide"])
    s.node("Magazine", ".", position=vec(w["magazine_at"]), rotation=vec(w["magazine_tilt"]))
    s.parts("Magazine", w["magazine"])
    s.node("LoadingHand", "Magazine", position=vec((-0.012, -w["hand_below"], 0.01)), visible="false")
    s.parts("Magazine/LoadingHand", LEFT_HAND)
    s.parts(".", RIGHT_HAND)
    if "support_at" in w:
        s.node("SupportHand", ".", position=vec(w["support_at"]))
        s.parts("SupportHand", SUPPORT_HAND)
    player = "AudioStreamPlayer"
    s.node("ShotSound", ".", player, stream='SubResource("shot_sounds")', volume_db=w["volume"], max_polyphony=8)
    for name, sound, volume in [("EmptySound", "empty_click", -12.0), ("MagazineOutSound", "magazine_out", -13.0),
                                ("MagazineInSound", "magazine_in", -10.0), ("SlideSound", "slide_snap", -10.0)]:
        s.node(name, ".", player, stream=f'ExtResource("{sound}")', volume_db=volume)
    s.nodes.append('[node name="MuzzleFlash" parent="." instance=ExtResource("flash_scene")]\n'
                   f"position = {vec(w['muzzle'])}\nscale = {vec([w['flash']] * 3)}\nvisible = false")
    s.save(id)


def held(id, w):
    """Without hands, a bit larger than life, and turned to where the body looks."""
    s = Scene(False)
    is_long = "support_at" in w
    s.node("Held", "", position=vec((-0.07, -0.01, 0.47) if is_long else (-0.05, -0.085, 0.5)),
           rotation="Vector3(0, 3.14159, 0)", scale=vec([1.35 if is_long else 1.55] * 3))
    s.parts(".", w["parts"])
    s.node("Slide", ".", position=vec(w["slide_at"]))
    s.parts("Slide", w["slide"])
    s.node("Magazine", ".", position=vec(w["magazine_at"]), rotation=vec(w["magazine_tilt"]))
    s.parts("Magazine", w["magazine"])
    s.node("RightHand", ".", "Marker3D", position=vec((0.019, -0.045, 0.065)))
    s.node("LeftHand", ".", "Marker3D", position=vec(w.get("support_at", (-0.031, -0.049, 0.049))))
    s.save(id + "_held")


def knife_in_hand(w):
    s = Scene(True)
    for sound in ["knife_swing", "knife_wall"]:
        s.link("AudioStream", f"sounds/{sound}.wav", sound)
        s.sub[sound + "s"] = ("AudioStreamRandomizer", "random_pitch = 1.12\nrandom_volume_offset_db = 1.0\n"
                              f'streams_count = 1\nstream_0/stream = ExtResource("{sound}")')
    s.root(w, "knife", {}, ["Hand", "Thumb"], ["Forearm"])
    s.node("Blade", ".", position=vec(RIGHT_HAND[0][3]), rotation=vec(w["lean"]))
    s.parts("Blade", w["parts"])
    s.parts(".", [part for part in RIGHT_HAND if part[0] != "Finger"])
    for name, sound, volume in [("SwingSound", "knife_swing", -8.0), ("WallSound", "knife_wall", -10.0)]:
        s.node(name, ".", "AudioStreamPlayer", stream=f'SubResource("{sound}s")', volume_db=volume)
    s.save("knife")


def knife_held(w):
    s = Scene(False)
    s.node("Held", "", position=vec((-0.14, -0.1, 0.5)), rotation="Vector3(0, 3.14159, 0)", scale=vec([1.55] * 3))
    s.node("Blade", ".", rotation=vec((-0.75, 0, 0)))
    s.parts("Blade", w["parts"])
    s.node("RightHand", ".", "Marker3D", position=vec((0, 0, 0)))
    # The left arm hangs in the air a little, ready for balance.
    s.node("LeftHand", ".", "Marker3D", position=vec((-0.26, -0.08, 0.1)))
    s.save("knife_held")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    knife_in_hand(KNIFE)
    knife_held(KNIFE)
    for id, weapon in WEAPONS.items():
        in_hand(id, weapon)
        held(id, weapon)
    print("Saved", ", ".join(sorted(p.name for p in OUT.glob("*.tscn"))))
