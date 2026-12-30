class_name Gun
extends Weapon
## Fires instant-hit shots from the center of the screen, always exactly at the crosshair.
## Guns differ in how hard and fast they hit, and how much they kick.

signal fired
## Sent whenever the ammo count changes, and when a reload starts or ends.
signal ammo_changed(ammo: int, reloading: bool)

## Seconds before a mark on a wall disappears.
@export_range(1.0, 60.0, 1.0) var mark_lifetime: float = 10.0

@export_group("Ammo")
@export_range(1, 50) var magazine_size: int = 12
## Seconds from pressing reload until the weapon can fire again.
@export_range(0.3, 5.0, 0.1) var reload_time: float = 1.4

@export_group("Kick")
## How far each shot kicks the view upward, in degrees.
@export_range(0.0, 10.0, 0.1) var recoil_up: float = 1.4
## And at most this far to a random side.
@export_range(0.0, 10.0, 0.1) var recoil_side: float = 0.0
## How quickly the view settles after a shot.
@export_range(1.0, 30.0, 0.5) var recoil_recovery: float = 11.0
## How the weapon itself moves in the hands.
@export_range(0.0, 0.2, 0.005) var kick_back: float = 0.05
@export_range(0.0, 45.0, 0.5) var kick_up_degrees: float = 9.0

@export_group("Parts")
## The part that moves back with every shot.
@export var slide: Node3D
@export var muzzle_flash: Node3D
@export var magazine: Node3D
## The left hand that brings the new magazine. Part of the magazine.
@export var loading_hand: Node3D
## The left hand of a weapon that needs both. It lets go during a reload.
@export var support_hand: Node3D

const SLIDE_TRAVEL := 0.035
const FLASH_TIME := 0.045
## Where the weapon is held during a reload, compared to normal.
const RELOAD_SHIFT := Vector3(-0.03, 0.1, -0.03)
const RELOAD_TILT := Vector3(0.28, 0.12, -0.5)
## How far the magazine slides out of the grip. Far enough to leave the screen.
const MAGAZINE_DROP := 0.3

var ammo: int
var reloading := false

@onready var _slide_rest_z := slide.position.z
@onready var _magazine_rest := magazine.position
@onready var _hand_rest := loading_hand.position
@onready var _support_rest := support_hand.position if support_hand else Vector3.ZERO
@onready var _shot_sound: AudioStreamPlayer = $ShotSound
@onready var _empty_sound: AudioStreamPlayer = $EmptySound
@onready var _magazine_out_sound: AudioStreamPlayer = $MagazineOutSound
@onready var _magazine_in_sound: AudioStreamPlayer = $MagazineInSound
@onready var _slide_sound: AudioStreamPlayer = $SlideSound


func _ready() -> void:
	muzzle_flash.hide()
	loading_hand.hide()
	ammo = magazine_size


func shoot() -> bool:
	if _cooldown > 0.0001 or reloading:
		return false
	_cooldown += 60.0 / rounds_per_minute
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


## Swaps in a full magazine.
func reload() -> bool:
	if reloading or ammo == magazine_size:
		return false
	reloading = true
	_play_reload()
	_tell_ammo()
	return true


## An empty gun only clicks once.
func can_repeat() -> bool:
	return is_automatic and ammo > 0


## Keeps the ammo it had.
func put_away() -> void:
	super()
	slide.position.z = _slide_z()
	magazine.position = _magazine_rest
	muzzle_flash.hide()
	if reloading:
		_end_reload()


## With a full magazine.
func reset() -> void:
	ammo = magazine_size
	put_away()
	_tell_ammo()


func _finish_reload() -> void:
	ammo = magazine_size
	_end_reload()


func _end_reload() -> void:
	reloading = false
	loading_hand.hide()
	if support_hand:
		support_hand.position = _support_rest
		support_hand.show()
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
		var is_head := collider.is_in_group(HEAD_GROUP)
		victim.take_hit(head_damage if is_head else body_damage, is_head, holder)
	else:
		ShotEffects.leave_mark(collider, aim_ray.get_collision_point(), aim_ray.get_collision_normal(), mark_lifetime)


func _play_kick() -> void:
	_start_moving()
	position = _rest_position + Vector3(0.0, 0.0, kick_back)
	rotation = _rest_rotation + Vector3(deg_to_rad(kick_up_degrees), 0.0, 0.0)
	slide.position.z = _slide_rest_z + SLIDE_TRAVEL
	_move_tween.tween_property(self, "position", _rest_position, 0.22)
	_move_tween.tween_property(self, "rotation", _rest_rotation, 0.26)
	_move_tween.tween_property(slide, "position:z", _slide_z(), 0.1)


## Tilt up, old magazine out, new magazine in, slide forward, back to normal.
## Every step is a share of reload_time, so the whole move speeds up or slows down with it.
func _play_reload() -> void:
	_start_moving()
	slide.position.z = _slide_z()
	var t := reload_time
	var out := _magazine_rest - magazine.basis.y * MAGAZINE_DROP

	_move_tween.tween_property(self, "position", _rest_position + RELOAD_SHIFT, t * 0.22)
	_move_tween.tween_property(self, "rotation", _rest_rotation + RELOAD_TILT, t * 0.22)

	if support_hand:
		var away := _support_rest + Vector3(-0.08, -MAGAZINE_DROP, 0.1)
		_move_tween.tween_property(support_hand, "position", away, t * 0.16).set_ease(Tween.EASE_IN)
		_move_tween.tween_callback(support_hand.hide).set_delay(t * 0.16)
		_move_tween.tween_callback(support_hand.show).set_delay(t * 0.74)
		_move_tween.tween_property(support_hand, "position", _support_rest, t * 0.2).from(away).set_delay(t * 0.74)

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
