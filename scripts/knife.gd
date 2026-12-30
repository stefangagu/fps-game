class_name Knife
extends Weapon
## Swings at whoever is right in front. It hurts the same everywhere, needs no ammo, and nobody
## hears it.

## How far it can hit, in meters from the eyes.
@export_range(0.5, 5.0, 0.1) var reach: float = 1.7

## A swing goes from side to side, so it also hits next to the crosshair. In degrees, and whoever
## is closest to the crosshair is hit first.
const SWING := [0.0, 8.0, -8.0, 16.0, -16.0]
const SWING_TIME := 0.11
const RETURN_TIME := 0.26
const START_SHIFT := Vector3(0.05, 0.05, 0.0)
const START_TILT := Vector3(0.25, -0.35, -0.5)
const END_SHIFT := Vector3(-0.2, -0.03, -0.1)
const END_TILT := Vector3(-0.25, 0.75, 0.7)

@onready var _swing_sound: AudioStreamPlayer = $SwingSound
@onready var _wall_sound: AudioStreamPlayer = $WallSound


func shoot() -> bool:
	if _cooldown > 0.0001:
		return false
	_cooldown += 60.0 / rounds_per_minute
	_swing_sound.play()
	_play_swing()
	_resolve_hit()
	return true


func _resolve_hit() -> void:
	var far := aim_ray.target_position
	var hits_wall := false
	var victim: Node3D = null
	for degrees: float in SWING:
		aim_ray.target_position = (far.normalized() * reach).rotated(Vector3.UP, deg_to_rad(degrees))
		aim_ray.force_raycast_update()
		if not aim_ray.is_colliding():
			continue
		var hit := (aim_ray.get_collider() as Node3D).owner
		if hit != null and hit.has_method("take_hit"):
			victim = hit
			break
		hits_wall = hits_wall or degrees == 0.0
	aim_ray.target_position = far
	if victim:
		victim.take_hit(body_damage, false, holder)
	elif hits_wall:
		_wall_sound.play()


func _play_swing() -> void:
	_start_moving()
	position = _rest_position + START_SHIFT
	rotation = _rest_rotation + START_TILT
	_move_tween.tween_property(self, "position", _rest_position + END_SHIFT, SWING_TIME)
	_move_tween.tween_property(self, "rotation", _rest_rotation + END_TILT, SWING_TIME)
	_move_tween.tween_property(self, "position", _rest_position, RETURN_TIME).set_delay(SWING_TIME)
	_move_tween.tween_property(self, "rotation", _rest_rotation, RETURN_TIME).set_delay(SWING_TIME)
