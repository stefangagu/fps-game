class_name PlayerBody
extends Node3D
## What others see of a player, and the areas their shots can hit. The two move together, so
## what you see is what you hit. It looks the same as the bots.

## From the eyes down to the middle of the head.
const EYES_TO_HEAD := 0.04
## From the middle of the head down to the top of the body.
const HEAD_TO_BODY := 0.18
## Where the belt and the shoulders are, as a share of the body's height.
const BELT := 0.44
const SHOULDERS := 0.82
const NAME_ABOVE_HEAD := 0.36
## How far up or down the arms can point.
const MAX_ARM_ANGLE := deg_to_rad(70.0)

## Where the arms start, for the left one. The right one mirrors it.
const SHOULDER := Vector3(0.27, -0.028, 0.06)
## An arm starts this much inside the body.
const ARM_INSIDE := 0.08

const FULL_SPEED := 5.0
const STEP_LENGTH := 2.0
const LEAN := 0.07
const ROCK := 0.04
const BOB := 0.05
const FALL_TIME := 0.45
## Lifts the body as it tips over, so it lies on the floor and not in it.
const LYING_HEIGHT := 0.3
const FALL_TURN := deg_to_rad(50.0)

var _is_down := false
var _walked := 0.0
var _fall_tween: Tween
var _gun: Node3D
var _shows_only_shadow := false

@onready var _sway: Node3D = $Sway
@onready var _pivot: Node3D = $Sway/Figure/Pivot
@onready var _body: MeshInstance3D = $Sway/Figure/Pivot/Body
@onready var _belt: MeshInstance3D = $Sway/Figure/Pivot/Belt
@onready var _head: Node3D = $Sway/Figure/Pivot/Head
@onready var _arms: Node3D = $Sway/Figure/Pivot/Arms
@onready var _body_area: Area3D = $Sway/Figure/Pivot/BodyArea
@onready var _body_shape: CollisionShape3D = $Sway/Figure/Pivot/BodyArea/Shape
@onready var _head_area: Area3D = $Sway/Figure/Pivot/Head/HeadArea
@onready var _head_shape: CollisionShape3D = $Sway/Figure/Pivot/Head/HeadArea/Shape
@onready var _name_tag: Label3D = $NameTag
@onready var _last_position := global_position


## Leans into the way it moves, and bobs and rocks with every step. It only looks at where the
## player went, so it needs to know nothing else about them.
func _physics_process(delta: float) -> void:
	var moved := global_position - _last_position
	_last_position = global_position
	moved.y = 0.0
	# Starting again at the base isn't a step.
	if _is_down or moved.length() > 1.0:
		moved = Vector3.ZERO
	_walked += moved.length()
	var speed := (global_basis.inverse() * moved / delta / FULL_SPEED).limit_length()
	var stride := _walked / STEP_LENGTH * PI
	var settle := 1.0 - exp(-12.0 * delta)
	_sway.position.y = lerpf(_sway.position.y, absf(sin(stride)) * BOB * speed.length(), settle)
	_sway.rotation.x = lerpf(_sway.rotation.x, speed.z * LEAN, settle)
	_sway.rotation.z = lerpf(_sway.rotation.z, -speed.x * LEAN + cos(stride) * ROCK * speed.length(), settle)


## Follows the player's eyes: lower when crouching, and the head and arms point where they look.
func pose(eye_height: float, look_pitch: float) -> void:
	if _is_down:
		return
	_head.position.y = eye_height - EYES_TO_HEAD
	var height := maxf(_head.position.y - HEAD_TO_BODY, (_body.mesh as CapsuleMesh).radius * 2.0)
	if not is_equal_approx(height, (_body.mesh as CapsuleMesh).height):
		(_body.mesh as CapsuleMesh).height = height
		(_body_shape.shape as CapsuleShape3D).height = height
	_body.position.y = height / 2.0
	_body_shape.position.y = height / 2.0
	_belt.position.y = height * BELT
	_arms.position.y = height * SHOULDERS
	# The figure faces the other way inside, so up is down.
	_head.rotation.x = -look_pitch
	_arms.rotation.x = -clampf(look_pitch, -MAX_ARM_ANGLE, MAX_ARM_ANGLE)
	_name_tag.position.y = _head.position.y + NAME_ABOVE_HEAD


func wear(team: int) -> void:
	Team.paint(_body, Team.COLORS[team])
	Team.paint(_belt, Team.DARK_COLORS[team])
	for arm: String in ["ArmLeft", "ArmRight"]:
		Team.paint(_arms.get_node(arm), Team.COLORS[team].darkened(0.12))
	show()


## For the player's own screen: they look out from inside it, so only its shadow is there.
func show_only_shadow() -> void:
	_shows_only_shadow = true
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## Puts a weapon in its hands.
func hold(which: int) -> void:
	if _gun:
		_gun.free()
	_gun = Weapons.SEEN_BY_OTHERS[which].instantiate()
	_arms.add_child(_gun)
	_reach("Right", SHOULDER * Vector3(-1.0, 1.0, 1.0))
	_reach("Left", SHOULDER)
	if _shows_only_shadow:
		show_only_shadow()


## Moves a hand to its place on the weapon, and the arm between it and the shoulder.
func _reach(side: String, shoulder: Vector3) -> void:
	var hand: Vector3 = _gun.transform * (_gun.get_node(side + "Hand") as Node3D).position
	(_arms.get_node("Hand" + side) as Node3D).position = hand
	var arm: MeshInstance3D = _arms.get_node("Arm" + side)
	var from := shoulder - shoulder.direction_to(hand) * ARM_INSIDE
	arm.transform = Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(hand))), (from + hand) / 2.0) \
			.scaled_local(Vector3(1.0, from.distance_to(hand) / (arm.mesh as CapsuleMesh).height, 1.0))


func fall() -> void:
	_is_down = true
	_fall_tween = create_tween().set_parallel()
	_fall_tween.tween_property(_pivot, "rotation:x", -PI / 2.0, FALL_TIME) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_fall_tween.tween_property(_pivot, "position:y", LYING_HEIGHT, FALL_TIME)
	_fall_tween.tween_property(_pivot, "rotation:y", FALL_TURN * [-1.0, 1.0].pick_random(), FALL_TIME)


## On its feet again at once.
func stand_up() -> void:
	if _fall_tween:
		_fall_tween.kill()
	_pivot.rotation = Vector3.ZERO
	_pivot.position.y = 0.0
	_is_down = false


func set_hittable(value: bool) -> void:
	_body_shape.set_deferred("disabled", not value)
	_head_shape.set_deferred("disabled", not value)


func get_hit_areas() -> Array[Area3D]:
	return [_body_area, _head_area]


## Shots hit the body, but the player is the one who gets hurt.
func take_hit(damage: int, is_head: bool, shooter: Node3D = null) -> void:
	(owner as Player).take_hit(damage, is_head, shooter)
