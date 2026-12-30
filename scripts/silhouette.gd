class_name Silhouette
## Makes someone visible through walls, as a flat shape in their team's color.

const SHADER := preload("res://scenes/silhouette.gdshader")
const STRENGTH := 0.8


static func set_shown(figure: Node3D, team: int, shown: bool) -> void:
	var material: ShaderMaterial = null
	if shown:
		material = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("color", Color(Team.COLORS[team], STRENGTH))
	for part: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		part.material_overlay = material


static func is_shown(figure: Node3D) -> bool:
	return figure.find_children("*", "MeshInstance3D", true, false).any(func(part: MeshInstance3D) -> bool: return part.material_overlay != null)
