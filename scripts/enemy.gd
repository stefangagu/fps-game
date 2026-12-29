class_name Enemy
extends CharacterBody3D
## An opponent that patrols the map. Its figure is the same one as the target,
## which takes care of health, hits, falling over and getting back up.

signal hit(is_head: bool)
signal knocked_down

@export_group("Movement")
## The same as the player's.
@export_range(1.0, 15.0, 0.1) var move_speed: float = 5.0
@export_range(5.0, 100.0, 1.0) var acceleration: float = 45.0
## How quickly it turns, in degrees per second.
@export_range(90.0, 1080.0, 10.0) var turn_speed: float = 480.0
## Meters walked between footstep sounds.
@export_range(0.5, 5.0, 0.1) var step_length: float = 2.0

@export_group("Patrol")
## It stops at every spot to look around, for a random time between these two.
@export_range(0.0, 10.0, 0.1) var shortest_stop: float = 0.8
@export_range(0.0, 10.0, 0.1) var longest_stop: float = 2.5

@export_group("Coming back")
## Seconds between being knocked down and returning at its own base.
@export_range(2.0, 60.0, 0.5) var return_time: float = 5.0
@export var home_group: StringName = &"east_spawns"

enum State { WALKING, LOOKING, DOWN }

const PATROL_GROUP := &"patrol_spots"
const PLAYER_GROUP := &"player"
## The next spot is one of this many nearest ones that it hasn't visited lately.
const NEARBY_SPOTS := 5
const REMEMBERED_SPOTS := 5
## Walking on the spot for this long means something is in the way.
const STUCK_TIME := 1.0
const LYING_TIME := 1.8
const SINK_DEPTH := 1.0
const SAFE_DISTANCE := 6.0
## Physics layer 4, "Characters": what makes others bump into it.
const SOLID_LAYER := 8

var state := State.LOOKING
## Where it is heading, or where it is looking around.
var spot: Node3D

var _recent: Array[Node3D] = []
var _look_time := 0.0
var _look_from := 0.0
var _looked := 0.0
var _walked := 0.0
var _stuck_time := 0.0

@onready var _agent: NavigationAgent3D = $Agent
@onready var _sway: Node3D = $Sway
@onready var _figure: Target = $Sway/Figure
@onready var _footstep_sound: AudioStreamPlayer3D = $FootstepSound


func _ready() -> void:
	# The figure leans and rocks while walking. The enemy itself stays upright, so that's the solid part.
	(_figure.get_node("Solid") as StaticBody3D).collision_layer = 0
	_figure.reset_time = return_time
	_figure.hit.connect(hit.emit)
	_figure.knocked_down.connect(_on_figure_knocked_down)
	_figure.getting_up.connect(_sway.show)
	_figure.stood_up.connect(_on_figure_stood_up)
	_look_around()


func _physics_process(delta: float) -> void:
	if state == State.DOWN:
		return
	var wanted := Vector3.ZERO
	if state == State.WALKING:
		wanted = _walk(delta)
	else:
		_look(delta)
	_move(wanted, delta)


func _look_around() -> void:
	state = State.LOOKING
	_looked = 0.0
	_look_time = randf_range(shortest_stop, longest_stop)
	_look_from = rotation.y


## Turns left and right, and moves on when the time is up.
func _look(delta: float) -> void:
	_looked += delta
	rotation.y = _look_from + sin(_looked * 2.2) * 0.9
	if _looked >= _look_time:
		_choose_spot()


func _choose_spot() -> void:
	var spots: Array[Node] = get_tree().get_nodes_in_group(PATROL_GROUP)
	spots = spots.filter(func(other: Node) -> bool: return other not in _recent)
	if spots.is_empty():
		_recent.clear()
		_look_around()
		return
	spots.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance_to(a) < _distance_to(b))
	spot = spots.slice(0, NEARBY_SPOTS).pick_random()
	_recent.append(spot)
	if _recent.size() > REMEMBERED_SPOTS:
		_recent.pop_front()
	_agent.target_position = spot.global_position
	_stuck_time = 0.0
	state = State.WALKING


func _walk(delta: float) -> Vector3:
	# The walkable area needs a moment after the map loads.
	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return Vector3.ZERO
	var to := _agent.get_next_path_position() - global_position
	if _agent.is_navigation_finished():
		_look_around()
		return Vector3.ZERO

	_stuck_time = _stuck_time + delta if get_real_velocity().length() < move_speed * 0.2 else 0.0
	if _stuck_time > STUCK_TIME:
		_choose_spot()
		return Vector3.ZERO

	to.y = 0.0
	if to.length() < 0.01:
		return Vector3.ZERO
	rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), deg_to_rad(turn_speed) * delta)
	return to.normalized() * move_speed


func _move(wanted: Vector3, delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	var flat := Vector2(velocity.x, velocity.z)
	flat = flat.move_toward(Vector2(wanted.x, wanted.z), acceleration * delta)
	velocity.x = flat.x
	velocity.z = flat.y
	var before := global_position
	move_and_slide()
	var moved := global_position - before
	moved.y = 0.0
	_animate_walk(moved.length(), delta)


## Bobs and rocks from side to side, with a footstep each time a foot would land.
func _animate_walk(moved: float, delta: float) -> void:
	var step := floori(_walked / step_length)
	_walked += moved
	if floori(_walked / step_length) != step:
		_footstep_sound.play()
	var effort := clampf(moved / delta / move_speed, 0.0, 1.0)
	var stride := _walked / step_length * PI
	var settle := 1.0 - exp(-12.0 * delta)
	_sway.position.y = lerpf(_sway.position.y, absf(sin(stride)) * 0.07 * effort, settle)
	_sway.rotation.x = lerpf(_sway.rotation.x, -0.12 * effort, settle)
	_sway.rotation.z = lerpf(_sway.rotation.z, cos(stride) * 0.06 * effort, settle)


## Lies there for a moment, sinks into the snow and moves to its base.
## The figure gets back up by itself once return_time is over.
func _on_figure_knocked_down() -> void:
	state = State.DOWN
	collision_layer = 0
	velocity = Vector3.ZERO
	var tween := create_tween()
	tween.tween_interval(LYING_TIME)
	tween.tween_property(_sway, "position:y", -SINK_DEPTH, 0.6) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(_go_home)
	knocked_down.emit()


func _on_figure_stood_up() -> void:
	collision_layer = SOLID_LAYER
	_look_around()


func _go_home() -> void:
	_sway.hide()
	_sway.position = Vector3.ZERO
	_sway.rotation = Vector3.ZERO
	var home := _choose_home()
	if home:
		global_transform = home.global_transform
	_recent.clear()


## A random place in its base, but never right next to the player.
func _choose_home() -> Node3D:
	var homes := get_tree().get_nodes_in_group(home_group)
	if homes.is_empty():
		return null
	var player: Node3D = get_tree().get_first_node_in_group(PLAYER_GROUP)
	if player == null:
		return homes.pick_random()
	var safe := homes.filter(func(home: Node3D) -> bool:
		return home.global_position.distance_to(player.global_position) > SAFE_DISTANCE)
	if not safe.is_empty():
		return safe.pick_random()
	homes.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(player.global_position) \
				> b.global_position.distance_to(player.global_position))
	return homes[0]


func _distance_to(other: Node3D) -> float:
	return global_position.distance_to(other.global_position)
