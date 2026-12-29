class_name Pistol
extends Node3D
## Fires instant-hit shots from the center of the screen.
## Anything whose scene root has take_hit(damage, is_head) can be shot.

signal fired

@export_range(1, 20) var damage: int = 1
@export_range(1.0, 15.0, 0.5) var shots_per_second: float = 6.0
## Seconds before a mark on a wall disappears.
@export_range(1.0, 60.0, 1.0) var mark_lifetime: float = 10.0

@export_group("Kick")
@export_range(0.0, 0.2, 0.005) var kick_back: float = 0.05
@export_range(0.0, 45.0, 0.5) var kick_up_degrees: float = 9.0

@export_group("Parts")
@export var aim_ray: RayCast3D
@export var slide: Node3D
@export var muzzle_flash: Node3D

const HEAD_GROUP := &"head"
const SLIDE_TRAVEL := 0.035
const FLASH_TIME := 0.045

var _cooldown := 0.0
var _kick_tween: Tween
var _mark_mesh: CylinderMesh

@onready var _rest_position := position
@onready var _rest_rotation := rotation
@onready var _slide_rest_z := slide.position.z
@onready var _shot_sound: AudioStreamPlayer = $ShotSound


func _ready() -> void:
	muzzle_flash.hide()
	_mark_mesh = _make_mark_mesh()


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)


## Fires if the pistol is ready. Returns whether a shot went off.
func shoot() -> bool:
	if _cooldown > 0.0:
		return false
	_cooldown = 1.0 / shots_per_second
	_resolve_hit()
	_play_kick()
	_play_flash()
	_shot_sound.play()
	fired.emit()
	return true


func _resolve_hit() -> void:
	aim_ray.force_raycast_update()
	if not aim_ray.is_colliding():
		return
	var collider := aim_ray.get_collider() as Node3D
	var victim := collider.owner
	if victim != null and victim.has_method("take_hit"):
		victim.take_hit(damage, collider.is_in_group(HEAD_GROUP))
	else:
		_leave_mark(collider, aim_ray.get_collision_point(), aim_ray.get_collision_normal())


func _play_kick() -> void:
	if _kick_tween:
		_kick_tween.kill()
	position = _rest_position + Vector3(0.0, 0.0, kick_back)
	rotation = _rest_rotation + Vector3(deg_to_rad(kick_up_degrees), 0.0, 0.0)
	slide.position.z = _slide_rest_z + SLIDE_TRAVEL
	_kick_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_kick_tween.tween_property(self, "position", _rest_position, 0.22)
	_kick_tween.tween_property(self, "rotation", _rest_rotation, 0.26)
	_kick_tween.tween_property(slide, "position:z", _slide_rest_z, 0.1)


func _play_flash() -> void:
	muzzle_flash.rotation.z = randf() * TAU
	muzzle_flash.show()
	get_tree().create_timer(FLASH_TIME).timeout.connect(muzzle_flash.hide)


func _leave_mark(surface: Node3D, point: Vector3, normal: Vector3) -> void:
	var mark := MeshInstance3D.new()
	mark.mesh = _mark_mesh
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.add_child(mark)
	mark.global_position = point
	mark.global_basis = Basis(Quaternion(Vector3.UP, normal))
	var tween := mark.create_tween()
	tween.tween_interval(mark_lifetime)
	tween.tween_property(mark, "scale", Vector3.ONE * 0.01, 0.3)
	tween.tween_callback(mark.queue_free)


func _make_mark_mesh() -> CylinderMesh:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.1, 0.11, 0.13)
	material.roughness = 1.0
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.03
	mesh.bottom_radius = 0.038
	mesh.height = 0.008
	mesh.radial_segments = 12
	mesh.material = material
	return mesh
