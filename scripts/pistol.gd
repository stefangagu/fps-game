class_name Pistol
extends Node3D
## Fires instant-hit shots from the center of the screen.
## Anything whose scene root has take_hit(damage, is_head) can be shot.

signal fired
## Sent whenever the ammo count changes, and when a reload starts or ends.
signal ammo_changed(ammo: int, reloading: bool)

@export_range(1, 20) var damage: int = 1
@export_range(1.0, 15.0, 0.5) var shots_per_second: float = 6.0
## Seconds before a mark on a wall disappears.
@export_range(1.0, 60.0, 1.0) var mark_lifetime: float = 10.0

@export_group("Ammo")
@export_range(1, 50) var magazine_size: int = 12
## Seconds from pressing reload until the pistol can fire again.
@export_range(0.3, 5.0, 0.1) var reload_time: float = 1.4

@export_group("Kick")
@export_range(0.0, 0.2, 0.005) var kick_back: float = 0.05
@export_range(0.0, 45.0, 0.5) var kick_up_degrees: float = 9.0

@export_group("Parts")
@export var aim_ray: RayCast3D
@export var slide: Node3D
@export var muzzle_flash: Node3D
@export var magazine: Node3D
## The left hand that brings the new magazine. Part of the magazine.
@export var loading_hand: Node3D

const HEAD_GROUP := &"head"
const SLIDE_TRAVEL := 0.035
const FLASH_TIME := 0.045
## Where the pistol is held during a reload, compared to normal.
const RELOAD_SHIFT := Vector3(-0.03, 0.1, -0.03)
const RELOAD_TILT := Vector3(0.28, 0.12, -0.5)
## How far the magazine slides out of the grip. Far enough to leave the screen.
const MAGAZINE_DROP := 0.3

var ammo: int
var reloading := false

var _cooldown := 0.0
var _move_tween: Tween
var _mark_mesh: CylinderMesh

@onready var _rest_position := position
@onready var _rest_rotation := rotation
@onready var _slide_rest_z := slide.position.z
@onready var _magazine_rest := magazine.position
@onready var _hand_rest := loading_hand.position
@onready var _shot_sound: AudioStreamPlayer = $ShotSound
@onready var _empty_sound: AudioStreamPlayer = $EmptySound
@onready var _magazine_out_sound: AudioStreamPlayer = $MagazineOutSound
@onready var _magazine_in_sound: AudioStreamPlayer = $MagazineInSound
@onready var _slide_sound: AudioStreamPlayer = $SlideSound


func _ready() -> void:
	muzzle_flash.hide()
	loading_hand.hide()
	_mark_mesh = _make_mark_mesh()
	ammo = magazine_size
	# Deferred, so everything that listens is ready to hear the starting count.
	_tell_ammo.call_deferred()


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)


## Fires if the pistol is ready. Returns whether a shot went off.
func shoot() -> bool:
	if _cooldown > 0.0 or reloading:
		return false
	_cooldown = 1.0 / shots_per_second
	if ammo == 0:
		_empty_sound.play()
		return false
	ammo -= 1
	_resolve_hit()
	_play_kick()
	_play_flash()
	_shot_sound.play()
	fired.emit()
	_tell_ammo()
	return true


## Swaps in a full magazine. Returns whether a reload started.
func reload() -> bool:
	if reloading or ammo == magazine_size:
		return false
	reloading = true
	_play_reload()
	_tell_ammo()
	return true


func _finish_reload() -> void:
	ammo = magazine_size
	reloading = false
	loading_hand.hide()
	_tell_ammo()


func _tell_ammo() -> void:
	ammo_changed.emit(ammo, reloading)


## The slide stays back when the magazine is empty.
func _slide_z() -> float:
	return _slide_rest_z + (SLIDE_TRAVEL if ammo == 0 else 0.0)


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
	if _move_tween:
		_move_tween.kill()
	position = _rest_position + Vector3(0.0, 0.0, kick_back)
	rotation = _rest_rotation + Vector3(deg_to_rad(kick_up_degrees), 0.0, 0.0)
	slide.position.z = _slide_rest_z + SLIDE_TRAVEL
	_move_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "position", _rest_position, 0.22)
	_move_tween.tween_property(self, "rotation", _rest_rotation, 0.26)
	_move_tween.tween_property(slide, "position:z", _slide_z(), 0.1)


## Tilt up, old magazine out, new magazine in, slide forward, back to normal.
## Every step is a share of reload_time, so the whole move speeds up or slows down with it.
func _play_reload() -> void:
	if _move_tween:
		_move_tween.kill()
	slide.position.z = _slide_z()
	var t := reload_time
	var out := _magazine_rest - magazine.basis.y * MAGAZINE_DROP
	_move_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_move_tween.tween_property(self, "position", _rest_position + RELOAD_SHIFT, t * 0.22)
	_move_tween.tween_property(self, "rotation", _rest_rotation + RELOAD_TILT, t * 0.22)

	_move_tween.tween_callback(_magazine_out_sound.play).set_delay(t * 0.12)
	_move_tween.tween_property(magazine, "position", out, t * 0.2) \
			.set_ease(Tween.EASE_IN).set_delay(t * 0.12)

	_move_tween.tween_callback(_show_loading_hand).set_delay(t * 0.35)
	_move_tween.tween_property(magazine, "position", _magazine_rest, t * 0.27) \
			.from(out).set_delay(t * 0.35)
	_move_tween.tween_callback(_magazine_in_sound.play).set_delay(t * 0.54)
	_move_tween.tween_property(loading_hand, "position", _hand_rest + Vector3.DOWN * MAGAZINE_DROP, t * 0.2) \
			.set_ease(Tween.EASE_IN).set_delay(t * 0.64)

	if ammo == 0:
		_move_tween.tween_callback(_slide_sound.play).set_delay(t * 0.72)
		_move_tween.tween_property(slide, "position:z", _slide_rest_z, 0.05).set_delay(t * 0.72)

	_move_tween.tween_property(self, "position", _rest_position, t * 0.24).set_delay(t * 0.76)
	_move_tween.tween_property(self, "rotation", _rest_rotation, t * 0.24).set_delay(t * 0.76)
	_move_tween.chain().tween_callback(_finish_reload)


func _show_loading_hand() -> void:
	loading_hand.position = _hand_rest
	loading_hand.show()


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
