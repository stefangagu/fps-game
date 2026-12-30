class_name Weapon
extends Node3D
## Something in the player's hands: a Gun or the Knife. This is what they have in common.
## Anything whose scene root has take_hit(damage, is_head, shooter) can be hurt with it.
## The scenes are made by tools/make_weapons.py: change the numbers and shapes there.

@export var title := ""
## Everyone has 100 health.
@export_range(1, 200) var body_damage: int = 27
@export_range(1, 200) var head_damage: int = 60
## Shots, or swings of the knife.
@export_range(30, 1200) var rounds_per_minute: int = 400
## Goes on while the button is held. Otherwise every shot needs a click.
@export var is_automatic := false
## Seconds between taking it in the hands and the first shot.
@export_range(0.05, 2.0, 0.05) var draw_time: float = 0.5
## How fast the player runs with it: 1 is normal.
@export_range(0.5, 2.0, 0.05) var run_speed: float = 1.0

@export_group("Money")
@export_range(0, 10000, 50) var price: int = 0
## What the player earns for every kill with it.
@export_range(0, 10000, 50) var kill_money: int = 400

@export_group("Parts")
@export var gloves: Array[MeshInstance3D] = []
@export var sleeves: Array[MeshInstance3D] = []

const HEAD_GROUP := &"head"
const DRAW_FROM := Vector3(0.0, -0.22, 0.04)
const DRAW_TILT := Vector3(-0.5, 0.0, 0.0)

## Which one of Weapons this is.
var kind: int
## Who gets the credit for its hits, and where it aims.
var holder: Node3D
var aim_ray: RayCast3D

var _cooldown := 0.0
var _move_tween: Tween

@onready var _rest_position := position
@onready var _rest_rotation := rotation


## Goes a little below zero, so shots that fall between two steps don't slow the weapon down.
func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, -delta)


## Uses it, if it is ready. Returns whether it did.
func shoot() -> bool:
	return false


## Returns whether a reload started.
func reload() -> bool:
	return false


## Whether it goes on by itself while the button is held.
func can_repeat() -> bool:
	return is_automatic


## Comes up from below when the player takes it in their hands.
func draw() -> void:
	# Putting it away and taking it out again is never faster than waiting.
	_cooldown = maxf(_cooldown, draw_time)
	position = _rest_position + DRAW_FROM
	rotation = _rest_rotation + DRAW_TILT
	_start_moving()
	_move_tween.tween_property(self, "position", _rest_position, draw_time)
	_move_tween.tween_property(self, "rotation", _rest_rotation, draw_time)


## Gives the gloves and sleeves the team's color.
func wear(team: int) -> void:
	for part in gloves:
		Team.paint(part, Team.COLORS[team])
	for part in sleeves:
		Team.paint(part, Team.COLORS[team].darkened(0.35))


## Stops whatever it was doing. A reload has to start over.
func put_away() -> void:
	if _move_tween:
		_move_tween.kill()
	position = _rest_position
	rotation = _rest_rotation


## As good as new, for the next round.
func reset() -> void:
	put_away()


func _start_moving() -> void:
	if _move_tween:
		_move_tween.kill()
	_move_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
