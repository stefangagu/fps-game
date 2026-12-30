class_name Target
extends Node3D
## A character that stands still, takes hits, falls over and gets back up.

signal hit(is_head: bool, shooter: Node3D)
signal knocked_down(shooter: Node3D)

@export_range(1, 500) var max_health: int = 100
## A headshot does this many times the normal damage.
@export_range(1, 20) var headshot_multiplier: int = 3
## Seconds on the floor before standing back up. With 0 it stays down until revive().
@export_range(0.0, 60.0, 0.5) var reset_time: float = 3.0
@export var body_color := Color(0.9, 0.33, 0.28):
	set(value):
		body_color = value
		if is_node_ready():
			_materials[0].albedo_color = value

const FALL_TIME := 0.45
const STAND_TIME := 0.35
const FLASH_TIME := 0.16
## Lifts the character as it tips over, so it lies on the floor and not in it.
const LYING_HEIGHT := 0.3
## Turns the character as it falls, so it doesn't lie exactly in line with the player.
const FALL_TURN := deg_to_rad(50.0)

var team := Team.NONE
var health: int
var is_down := false

var _move_tween: Tween

@onready var _pivot: Node3D = $Pivot
@onready var _reset_timer: Timer = $ResetTimer
@onready var _body_hit_sound: AudioStreamPlayer3D = $BodyHitSound
@onready var _head_hit_sound: AudioStreamPlayer3D = $HeadHitSound
@onready var _materials: Array[StandardMaterial3D] = [
	($Pivot/Body as MeshInstance3D).get_surface_override_material(0),
	($Pivot/Head as MeshInstance3D).get_surface_override_material(0),
]
@onready var _shapes: Array[CollisionShape3D] = [
	$Pivot/BodyArea/Shape, $Pivot/HeadArea/Shape, $Solid/Shape,
]


func _ready() -> void:
	health = max_health
	_materials[0].albedo_color = body_color
	_reset_timer.timeout.connect(_stand_up)


## Shots from teammates do nothing.
func take_hit(damage: int, is_head: bool, shooter: Node3D = null) -> void:
	if is_down or Team.are_teammates(self, shooter):
		return
	health -= damage * (headshot_multiplier if is_head else 1)
	_flash()
	if is_head:
		_head_hit_sound.play()
	else:
		_body_hit_sound.play()
	hit.emit(is_head, shooter)
	if health <= 0:
		_fall()
		knocked_down.emit(shooter)


func _fall() -> void:
	is_down = true
	_set_shapes_enabled(false)
	if reset_time > 0.0:
		_reset_timer.start(reset_time)
	var tween := create_tween().set_parallel()
	_move_tween = tween
	tween.tween_property(_pivot, "rotation:x", -PI / 2.0, FALL_TIME) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_pivot, "position:y", LYING_HEIGHT, FALL_TIME)
	tween.tween_property(_pivot, "rotation:y", FALL_TURN * [-1.0, 1.0].pick_random(), FALL_TIME)


func _stand_up() -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_pivot, "rotation:x", 0.0, STAND_TIME)
	tween.tween_property(_pivot, "rotation:y", 0.0, STAND_TIME)
	tween.tween_property(_pivot, "position:y", 0.0, STAND_TIME).set_trans(Tween.TRANS_CUBIC)
	await tween.finished
	_recover()


## Back on its feet at once, with full health.
func revive() -> void:
	if _move_tween:
		_move_tween.kill()
	_pivot.rotation = Vector3.ZERO
	_pivot.position.y = 0.0
	_recover()


func _recover() -> void:
	health = max_health
	is_down = false
	_set_shapes_enabled(true)


func _flash() -> void:
	for material in _materials:
		material.emission_energy_multiplier = 1.5
		create_tween().tween_property(material, "emission_energy_multiplier", 0.0, FLASH_TIME)


func _set_shapes_enabled(enabled: bool) -> void:
	for shape in _shapes:
		shape.set_deferred("disabled", not enabled)
