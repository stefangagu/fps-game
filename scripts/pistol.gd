class_name Pistol
extends Node3D
## Fires instant-hit shots from the center of the screen.
## Anything whose scene root has take_hit(damage, is_head, shooter) can be shot.

signal fired
## Sent whenever the ammo count changes, and when a reload starts or ends.
signal ammo_changed(ammo: int, reloading: bool)

## Everyone has 100 health, so this is three body shots.
@export_range(1, 200) var damage: int = 34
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

@onready var _rest_position := position
@onready var _rest_rotation := rotation
@onready var _slide_rest_z := slide.position.z
@onready var _magazine_rest := magazine.position
@onready var _hand_rest := loading_hand.position
@onready var _gloves: Array[MeshInstance3D] = [
	$Hand, $Finger, $Thumb, $Magazine/LoadingHand/Hand, $Magazine/LoadingHand/Thumb,
]
@onready var _sleeves: Array[MeshInstance3D] = [$Forearm, $Magazine/LoadingHand/Forearm]
@onready var _shot_sound: AudioStreamPlayer = $ShotSound
@onready var _empty_sound: AudioStreamPlayer = $EmptySound
@onready var _magazine_out_sound: AudioStreamPlayer = $MagazineOutSound
@onready var _magazine_in_sound: AudioStreamPlayer = $MagazineInSound
@onready var _slide_sound: AudioStreamPlayer = $SlideSound


func _ready() -> void:
	muzzle_flash.hide()
	loading_hand.hide()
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


## Gives the gloves and sleeves the team's color.
func wear(team: int) -> void:
	for part in _gloves:
		Team.paint(part, Team.COLORS[team])
	for part in _sleeves:
		Team.paint(part, Team.COLORS[team].darkened(0.35))


## Back to normal with a full magazine, whatever it was doing.
func reset() -> void:
	if _move_tween:
		_move_tween.kill()
	position = _rest_position
	rotation = _rest_rotation
	slide.position.z = _slide_rest_z
	magazine.position = _magazine_rest
	_finish_reload()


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
		victim.take_hit(damage, collider.is_in_group(HEAD_GROUP), owner)
	else:
		ShotEffects.leave_mark(collider, aim_ray.get_collision_point(), aim_ray.get_collision_normal(), mark_lifetime)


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
