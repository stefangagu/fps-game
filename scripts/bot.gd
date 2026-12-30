class_name Bot
extends CharacterBody3D
## A simple bot. It patrols the map, stops to shoot at anyone from the other team it sees,
## and goes to look where it last saw or heard one. Its figure is the same one as the target, which
## takes care of health, hits, falling over and getting back up.

signal hit(is_head: bool, shooter: Node3D)
signal knocked_down(shooter: Node3D)

@export_enum("None", "Orange", "Blue") var team: int = Team.ORANGE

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

@export_group("Noticing others")
## How far it can see, in meters. Cover blocks its view.
@export_range(0.0, 60.0, 1.0) var sight_range: float = 25.0
## How wide it can see, in degrees.
@export_range(10.0, 360.0, 5.0) var sight_angle: float = 110.0

@export_group("Shooting")
## When someone is farther away than this, it walks closer while shooting. Nearer, it stands still.
@export_range(2.0, 60.0, 0.5) var fight_distance: float = 9.0
@export_range(0, 200) var damage: int = 25
## Seconds between spotting someone and the first shot.
@export_range(0.0, 5.0, 0.1) var reaction_time: float = 0.7
## It waits a random time between these two before the next shot.
@export_range(0.1, 5.0, 0.1) var shortest_pause: float = 0.5
@export_range(0.1, 5.0, 0.1) var longest_pause: float = 1.1
## How far a shot can be off, in degrees. Twice as much when the other one is running.
@export_range(0.0, 20.0, 0.1) var aim_error: float = 3.0

@export_group("Coming back")
## Seconds between being knocked down and returning at its own base. The same as the player's.
@export_range(2.0, 60.0, 0.5) var return_time: float = 3.0

enum State { WALKING, LOOKING, WATCHING, DOWN }

const PATROL_GROUP := &"patrol_spots"
const CHARACTER_GROUP := &"characters"
const BOT_GROUP := &"bots"
const EYES := Vector3(0.0, 1.6, 0.0)
const CHEST := Vector3(0.0, 1.1, 0.0)
## The world and the exact shapes of cover and characters. Blocks both sight and shots.
const SIGHT_LAYERS := 5
## The next spot is one of this many nearest ones that it hasn't visited lately.
const NEARBY_SPOTS := 5
const REMEMBERED_SPOTS := 5
## Walking on the spot for this long means something is in the way.
const STUCK_TIME := 1.0
const LYING_TIME := 1.8
const SINK_DEPTH := 1.0
const SHOT_RANGE := 100.0
const FLASH_TIME := 0.05
const MARK_LIFETIME := 10.0
## Physics layer 4, "Characters": what makes others bump into it.
const SOLID_LAYER := 8

var state := State.LOOKING
## The patrol spot it is heading for or looking around at. Empty when it is after someone.
var spot: Node3D

var _recent: Array[Node3D] = []
var _look_time := 0.0
var _look_from := 0.0
var _looked := 0.0
var _walked := 0.0
var _stuck_time := 0.0
var _stepping_aside := false
var _last_seen := Vector3.ZERO
var _shot_wait := 0.0

@onready var _agent: NavigationAgent3D = $Agent
@onready var _sway: Node3D = $Sway
@onready var _figure: Target = $Sway/Figure
@onready var _muzzle: Node3D = $Sway/Figure/Pivot/Muzzle
@onready var _footstep_sound: AudioStreamPlayer3D = $FootstepSound
@onready var _shot_sound: AudioStreamPlayer3D = $ShotSound


func _ready() -> void:
	# The figure leans and rocks while walking. The bot itself stays upright, so that's the solid part.
	(_figure.get_node("Solid") as StaticBody3D).collision_layer = 0
	_figure.reset_time = return_time
	_wear_team_colors()
	_figure.hit.connect(hit.emit)
	_figure.knocked_down.connect(_on_figure_knocked_down)
	_figure.getting_up.connect(_sway.show)
	_figure.stood_up.connect(_on_figure_stood_up)
	_look_around()


func _physics_process(delta: float) -> void:
	if state == State.DOWN:
		return
	var opponent := _find_visible_opponent()
	if opponent:
		if state != State.WATCHING:
			state = State.WATCHING
			_shot_wait = reaction_time
		_last_seen = opponent.global_position
	elif state == State.WATCHING:
		_investigate(_last_seen)

	var wanted := Vector3.ZERO
	match state:
		State.WALKING:
			wanted = _walk(delta)
		State.LOOKING:
			_look(delta)
		State.WATCHING:
			_turn_towards(_last_seen - global_position, delta)
			var chest_is_clear := _is_clear_to(opponent.get_chest())
			if not chest_is_clear or _distance_to(opponent) > fight_distance:
				wanted = _walk_up_to(opponent)
			_shoot_when_ready(opponent, chest_is_clear, delta)
	if state != State.WALKING:
		_stuck_time = 0.0
	_move(wanted, delta)


## Joins a team and starts at its base.
func join(new_team: int) -> void:
	team = new_team
	_wear_team_colors()
	_go_home()
	_look_around()


func _wear_team_colors() -> void:
	_figure.team = team
	_figure.body_color = Team.COLORS[team]
	Team.paint(_figure.get_node("Pivot/Belt"), Team.DARK_COLORS[team])
	for arm: String in ["ArmLeft", "ArmRight"]:
		Team.paint(_figure.get_node("Pivot").get_node(arm), Team.COLORS[team].darkened(0.12))


## Called when someone from the other team makes a sound nearby.
func hear(at: Vector3) -> void:
	if (state == State.WALKING and not _stepping_aside) or state == State.LOOKING:
		_investigate(at)


## Whether the other team can see and hurt it.
func is_in_play() -> bool:
	return state != State.DOWN


func get_eyes() -> Vector3:
	return global_position + EYES


func get_chest() -> Vector3:
	return global_position + CHEST


func _find_visible_opponent() -> CharacterBody3D:
	var nearest: CharacterBody3D = null
	for other: CharacterBody3D in get_tree().get_nodes_in_group(CHARACTER_GROUP):
		if other == self or Team.are_teammates(self, other):
			continue
		if (nearest == null or _distance_to(other) < _distance_to(nearest)) and _can_see(other):
			nearest = other
	return nearest


func _can_see(other: CharacterBody3D) -> bool:
	if not other.is_in_play():
		return false
	var to: Vector3 = other.get_eyes() - get_eyes()
	if to.length() > sight_range:
		return false
	if (-global_basis.z).angle_to(Vector3(to.x, 0.0, to.z)) > deg_to_rad(sight_angle / 2.0):
		return false
	return _is_clear_to(other.get_eyes())


func _is_clear_to(point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(get_eyes(), point, SIGHT_LAYERS)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Straight there, but around cover. It keeps facing the opponent meanwhile.
func _walk_up_to(opponent: CharacterBody3D) -> Vector3:
	if _agent.target_position.distance_to(opponent.global_position) > 1.0:
		_agent.target_position = opponent.global_position
	var to := _agent.get_next_path_position() - global_position
	to.y = 0.0
	return to.normalized() * move_speed


func _shoot_when_ready(opponent: CharacterBody3D, chest_is_clear: bool, delta: float) -> void:
	_shot_wait -= delta
	# When low cover hides the chest, it aims for the head.
	var aim: Vector3 = (opponent.get_chest() if chest_is_clear else opponent.get_eyes()) - get_eyes()
	var is_facing := (-global_basis.z).angle_to(Vector3(aim.x, 0.0, aim.z)) < deg_to_rad(10.0)
	if _shot_wait > 0.0 or not is_facing:
		return
	_shot_wait = randf_range(shortest_pause, longest_pause)
	var running := clampf(opponent.velocity.length() / move_speed, 0.0, 1.0)
	_shoot(_spread(aim.normalized(), aim_error * (1.0 + running)))


## A random direction within `degrees` of the given one.
func _spread(direction: Vector3, degrees: float) -> Vector3:
	var sideways := direction.cross(Vector3.UP).normalized().rotated(direction, randf() * TAU)
	return direction.rotated(sideways, deg_to_rad(degrees) * sqrt(randf()))


func _shoot(direction: Vector3) -> void:
	var from := get_eyes()
	var to := from + direction * SHOT_RANGE
	var ray := PhysicsRayQueryParameters3D.create(from, to, SIGHT_LAYERS)
	ray.collide_with_areas = true
	ray.exclude = [_figure.get_node("Pivot/BodyArea").get_rid(), _figure.get_node("Pivot/HeadArea").get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(ray)
	if result:
		to = result.position
		var collider: Node3D = result.collider
		if collider is Area3D and collider.owner.has_method("take_hit"):
			collider.owner.take_hit(damage, false, self)
		elif collider is not Area3D:
			ShotEffects.leave_mark(collider, to, result.normal, MARK_LIFETIME)
	ShotEffects.draw_tracer(get_parent(), _muzzle.global_position, to)
	_shot_sound.play()
	Hearing.alert_bots(self, Hearing.SHOT)
	_muzzle.show()
	create_tween().tween_callback(_muzzle.hide).set_delay(FLASH_TIME)


func _investigate(at: Vector3) -> void:
	spot = null
	_walk_to(at)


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
	# Teammates spread out over the map.
	var taken := get_tree().get_nodes_in_group(BOT_GROUP).map(func(other: Bot) -> Node3D:
		return other.spot if other.team == team else null)
	spots = spots.filter(func(other: Node) -> bool: return other not in _recent and other not in taken)
	if spots.is_empty():
		_recent.clear()
		_look_around()
		return
	spots.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance_to(a) < _distance_to(b))
	spot = spots.slice(0, NEARBY_SPOTS).pick_random()
	_recent.append(spot)
	if _recent.size() > REMEMBERED_SPOTS:
		_recent.pop_front()
	_walk_to(spot.global_position)


func _walk_to(place: Vector3) -> void:
	_agent.target_position = place
	_stepping_aside = false
	state = State.WALKING


func _walk(delta: float) -> Vector3:
	# The walkable area needs a moment after the map loads.
	if NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return Vector3.ZERO
	var to := _agent.get_next_path_position() - global_position
	if _agent.is_navigation_finished():
		if _stepping_aside:
			_choose_spot()
		else:
			_look_around()
		return Vector3.ZERO

	_stuck_time = _stuck_time + delta if get_real_velocity().length() < move_speed * 0.2 else 0.0
	if _stuck_time > STUCK_TIME:
		_step_aside()
		return Vector3.ZERO

	to.y = 0.0
	if to.length() < 0.01:
		return Vector3.ZERO
	_turn_towards(to, delta)
	return to.normalized() * move_speed


## Routes only go around cover, not around people. So when someone is in the way, it first
## walks a little to the left or right and a bit back, and goes on from there.
func _step_aside() -> void:
	spot = null
	_stuck_time = 0.0
	var aside := global_basis * Vector3([-1.5, 1.5].pick_random(), 0.0, 0.7)
	_walk_to(NavigationServer3D.map_get_closest_point(_agent.get_navigation_map(), global_position + aside))
	_stepping_aside = true


func _turn_towards(direction: Vector3, delta: float) -> void:
	rotation.y = rotate_toward(rotation.y, atan2(-direction.x, -direction.z), deg_to_rad(turn_speed) * delta)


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
		Hearing.alert_bots(self, Hearing.STEP)
	var effort := clampf(moved / delta / move_speed, 0.0, 1.0)
	var stride := _walked / step_length * PI
	var settle := 1.0 - exp(-12.0 * delta)
	_sway.position.y = lerpf(_sway.position.y, absf(sin(stride)) * 0.07 * effort, settle)
	_sway.rotation.x = lerpf(_sway.rotation.x, -0.12 * effort, settle)
	_sway.rotation.z = lerpf(_sway.rotation.z, cos(stride) * 0.06 * effort, settle)


## Lies there for a moment, sinks into the snow and moves to its base.
## The figure gets back up by itself once return_time is over.
func _on_figure_knocked_down(shooter: Node3D) -> void:
	state = State.DOWN
	spot = null
	collision_layer = 0
	velocity = Vector3.ZERO
	var tween := create_tween()
	tween.tween_interval(LYING_TIME)
	tween.tween_property(_sway, "position:y", -SINK_DEPTH, 0.6) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(_sway.hide)
	tween.tween_callback(_go_home)
	knocked_down.emit(shooter)


func _on_figure_stood_up() -> void:
	collision_layer = SOLID_LAYER
	_look_around()


func _go_home() -> void:
	velocity = Vector3.ZERO
	_sway.position = Vector3.ZERO
	_sway.rotation = Vector3.ZERO
	var home := StartSpots.pick(self)
	if home:
		global_transform = home.global_transform
	_recent.clear()


func _distance_to(other: Node3D) -> float:
	return global_position.distance_to(other.global_position)
