class_name Team
## The two teams: their names, colors and bases.

enum { NONE, ORANGE, BLUE }

const NAMES: Dictionary[int, String] = {ORANGE: "Team Orange", BLUE: "Team Blue"}
const COLORS: Dictionary[int, Color] = {ORANGE: Color(0.96, 0.45, 0.1), BLUE: Color(0.13, 0.38, 0.93)}
## For belts and other darker details.
const DARK_COLORS: Dictionary[int, Color] = {ORANGE: Color(0.35, 0.13, 0.14), BLUE: Color(0.07, 0.12, 0.32)}
## The groups that hold each team's start spots.
const BASES: Dictionary[int, StringName] = {ORANGE: &"east_spawns", BLUE: &"west_spawns"}


static func other(team: int) -> int:
	return BLUE if team == ORANGE else ORANGE


## Gives one part a color of its own, and leaves other things with the same material alone.
static func paint(part: MeshInstance3D, color: Color) -> void:
	var material: StandardMaterial3D = part.mesh.surface_get_material(0).duplicate()
	material.albedo_color = color
	part.material_override = material


## Whether two characters are on the same team. Someone without a team has no teammates.
static func are_teammates(a: Node, b: Node) -> bool:
	return a != null and b != null and a.team != NONE and a.team == b.team
