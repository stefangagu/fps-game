class_name ShotEffects
## What a shot leaves behind. Used by the player and the bots.

const MARK := preload("res://scenes/effects/bullet_mark.tscn")
const TRACER := preload("res://scenes/effects/tracer.tscn")


## A dark mark on a surface, which disappears after `lifetime` seconds.
static func leave_mark(surface: Node3D, point: Vector3, normal: Vector3, lifetime: float) -> void:
	var mark: MeshInstance3D = MARK.instantiate()
	surface.add_child(mark)
	mark.global_position = point
	mark.global_basis = Basis(Quaternion(Vector3.UP, normal))
	var tween := mark.create_tween()
	tween.tween_interval(lifetime)
	tween.tween_property(mark, "scale", Vector3.ONE * 0.01, 0.3)
	tween.tween_callback(mark.queue_free)


## A short streak of light from the gun to where the shot landed.
static func draw_tracer(parent: Node, from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.5:
		return
	var tracer: MeshInstance3D = TRACER.instantiate()
	parent.add_child(tracer)
	var up := Vector3.RIGHT if absf(from.direction_to(to).y) > 0.99 else Vector3.UP
	tracer.look_at_from_position((from + to) / 2.0, to, up)
	tracer.scale.z = from.distance_to(to)
	var tween := tracer.create_tween()
	tween.tween_property(tracer, "transparency", 1.0, 0.12)
	tween.tween_callback(tracer.queue_free)
