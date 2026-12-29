class_name Player
extends CharacterBody3D
## First-person movement, mouse look and health. Passes the shoot and reload buttons on to the pistol.

## Sent when the player starts playing (mouse captured) or stops (mouse freed).
signal playing_changed(playing: bool)
signal team_changed(team: int)
## Passed on from the pistol.
signal ammo_changed(ammo: int, reloading: bool)
signal health_changed(health: int)
## `direction` is the side the hit came from, in radians: 0 is ahead, positive is to the right.
signal hurt(direction: float)
## The player is back after this many seconds.
signal knocked_down(seconds: float)
signal came_back

@export_group("Movement")
@export_range(1.0, 15.0, 0.1) var move_speed: float = 5.0
## How quickly the player reaches full speed and stops again.
@export_range(5.0, 100.0, 1.0) var acceleration: float = 45.0
@export_range(1.0, 10.0, 0.1) var jump_strength: float = 4.5
## Meters walked between footstep sounds.
@export_range(0.5, 5.0, 0.1) var step_length: float = 2.0
## Walking speed while crouching, as a share of the normal speed.
@export_range(0.1, 1.0, 0.05) var crouch_speed: float = 0.45

@export_group("Health")
@export_range(1, 500) var max_health: int = 100
## A headshot does this many times the normal damage.
@export_range(1, 20) var headshot_multiplier: int = 3
## Seconds between being knocked down and coming back at the base.
@export_range(0.5, 30.0, 0.5) var return_time: float = 3.0

@export_group("Noise")
## How far away enemies hear a shot, in meters.
@export_range(0.0, 60.0, 1.0) var shot_reach: float = 30.0
## How far away enemies hear a footstep. Crouching is silent.
@export_range(0.0, 60.0, 1.0) var step_reach: float = 9.0

@export_group("Aiming")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.002
## How far each shot kicks the view upward, in degrees.
@export_range(0.0, 10.0, 0.1) var recoil_degrees: float = 1.4
## How quickly the view settles after a shot.
@export_range(1.0, 30.0, 0.5) var recoil_recovery: float = 11.0

const MAX_LOOK_ANGLE := deg_to_rad(88.0)
const AIR_CONTROL := 0.3
const CROUCH_HEIGHT := 1.0
## Crouching in the air pulls the feet up this far, to get onto things too high for a normal jump.
const LEG_TUCK := 0.45
## How quickly the view moves between standing and crouching.
const CROUCH_VIEW_SPEED := 14.0
## The part of the body above the neck, which has its own hit area.
const HEAD_HEIGHT := 0.4
const LYING_EYES := 0.3
const LYING_TILT := deg_to_rad(65.0)
## Meters to keep from others when coming back.
const HOME_CLEARANCE: Dictionary[StringName, float] = {&"enemies": 6.0, &"player": 1.0}
## Physics layer 2, "Player".
const SOLID_LAYER := 2

var playing := false
var team := Team.NONE
var crouching := false
var health: int
var is_down := false
## Up and down look angle in radians, without recoil.
var look_pitch := 0.0

var _recoil := 0.0
var _walked := 0.0
var _legs_tucked := false

@onready var _head: Node3D = $Head
@onready var _shape: CollisionShape3D = $Shape
@onready var _standing_shape: CapsuleShape3D = _shape.shape
@onready var _crouching_shape: CapsuleShape3D = _standing_shape.duplicate()
@onready var _standing_eyes := _head.position.y
@onready var _pistol: Pistol = $Head/Camera/Pistol
@onready var _body_area_shape: CollisionShape3D = $BodyArea/Shape
@onready var _head_area_shape: CollisionShape3D = $Head/HeadArea/Shape
@onready var _start_transform := global_transform
@onready var _footstep_sound: AudioStreamPlayer = $FootstepSound
@onready var _hurt_sound: AudioStreamPlayer = $HurtSound
@onready var _down_sound: AudioStreamPlayer = $DownSound


func _ready() -> void:
	_crouching_shape.height = CROUCH_HEIGHT
	_pistol.fired.connect(_on_pistol_fired)
	_pistol.ammo_changed.connect(ammo_changed.emit)
	# Nobody can shoot themselves.
	_pistol.aim_ray.add_exception($BodyArea)
	_pistol.aim_ray.add_exception($Head/HeadArea)
	# It has no team color yet.
	_pistol.hide()
	health = max_health
	# Deferred, so everything that listens is ready to hear the starting health.
	health_changed.emit.call_deferred(health)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing:
		set_playing(false)


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		# The click that continues the game must not also fire a shot.
		if event.is_action_pressed("shoot") and team != Team.NONE:
			set_playing(true)
		return

	if event.is_action_pressed("free_mouse"):
		set_playing(false)
	elif is_down:
		return
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		rotate_y(-motion.screen_relative.x * mouse_sensitivity)
		look_pitch -= motion.screen_relative.y * mouse_sensitivity
		look_pitch = clampf(look_pitch, -MAX_LOOK_ANGLE, MAX_LOOK_ANGLE)
	elif event.is_action_pressed("shoot"):
		_pistol.shoot()
	elif event.is_action_pressed("reload"):
		_pistol.reload()


func _process(delta: float) -> void:
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-recoil_recovery * delta))
	var eyes := _standing_eyes
	if is_down:
		eyes = LYING_EYES
	elif crouching:
		eyes -= _standing_shape.height - CROUCH_HEIGHT
	var glide := 1.0 - exp(-CROUCH_VIEW_SPEED * (0.5 if is_down else 1.0) * delta)
	_head.position.y = lerpf(_head.position.y, eyes, glide)
	_head.rotation.z = lerpf(_head.rotation.z, LYING_TILT if is_down else 0.0, glide)
	_update_head()


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if playing and not is_down:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if is_on_floor() and Input.is_action_just_pressed("jump"):
			velocity.y = jump_strength
		_update_crouch(Input.is_action_pressed("crouch"))

	if not is_on_floor():
		velocity += get_gravity() * delta

	var speed := move_speed * (crouch_speed if crouching and is_on_floor() else 1.0)
	var wanted := global_basis * Vector3(input.x, 0.0, input.y) * speed
	var step := acceleration * delta * (1.0 if is_on_floor() else AIR_CONTROL)
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(wanted.x, wanted.z), step)
	velocity.x = flat.x
	velocity.z = flat.y
	var before := global_position
	move_and_slide()
	_update_footsteps(global_position - before, delta)


## Joins a team and starts playing at its base.
func join(new_team: int) -> void:
	team = new_team
	_pistol.wear(team)
	team_changed.emit(team)
	_come_back()
	set_playing(true)


func set_playing(value: bool) -> void:
	playing = value
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE
	playing_changed.emit(value)


## Called by whoever shoots the player. Shots from teammates do nothing.
func take_hit(damage: int, is_head: bool, shooter: Node3D = null) -> void:
	if not is_in_play() or Team.are_teammates(self, shooter):
		return
	health = maxi(health - damage * (headshot_multiplier if is_head else 1), 0)
	var from := shooter.global_position if shooter else global_position
	var side := global_basis.inverse() * (from - global_position)
	hurt.emit(atan2(side.x, -side.z))
	health_changed.emit(health)
	if health == 0:
		_fall()
	else:
		_hurt_sound.play()


## Whether the player can be seen and hurt: not while paused or knocked down.
func is_in_play() -> bool:
	return playing and not is_down


func get_eyes() -> Vector3:
	return _head.global_position


func get_chest() -> Vector3:
	return global_position + Vector3.UP * _shape.shape.height * 0.62


func _fall() -> void:
	is_down = true
	_set_solid(false)
	_pistol.reset()
	_pistol.hide()
	_down_sound.play()
	knocked_down.emit(return_time)
	var tween := create_tween()
	tween.tween_interval(return_time)
	tween.tween_callback(_come_back)


func _come_back() -> void:
	var home := StartSpots.pick(self, Team.BASES[team], HOME_CLEARANCE) if team != Team.NONE else null
	global_transform = home.global_transform if home else _start_transform
	velocity = Vector3.ZERO
	look_pitch = 0.0
	_recoil = 0.0
	_legs_tucked = false
	_set_crouching(false)
	_head.position.y = _standing_eyes
	_head.rotation.z = 0.0
	_set_solid(true)
	_pistol.show()
	is_down = false
	health = max_health
	health_changed.emit(health)
	came_back.emit()


func _set_solid(value: bool) -> void:
	collision_layer = SOLID_LAYER if value else 0
	_body_area_shape.set_deferred("disabled", not value)
	_head_area_shape.set_deferred("disabled", not value)


func _make_noise(reach: float) -> void:
	for enemy: Enemy in get_tree().get_nodes_in_group("enemies"):
		if not Team.are_teammates(self, enemy) and enemy.global_position.distance_to(global_position) <= reach:
			enemy.hear(global_position)


func _update_crouch(wanted: bool) -> void:
	if is_on_floor():
		_legs_tucked = false
	if wanted and not crouching:
		_set_crouching(true)
		if not is_on_floor():
			_legs_tucked = true
			_move_feet(LEG_TUCK)
	elif crouching and not wanted:
		# Tucked legs stretch out again first, so tapping crouch in the air gains no height.
		var stretch := LEG_TUCK if _legs_tucked else 0.0
		if _can_stand_at(global_position + Vector3.DOWN * stretch):
			_set_crouching(false)
			_legs_tucked = false
			_move_feet(-stretch)


func _set_crouching(value: bool) -> void:
	crouching = value
	_shape.shape = _crouching_shape if value else _standing_shape
	_shape.position.y = _shape.shape.height / 2.0
	var body: CapsuleShape3D = _body_area_shape.shape
	body.height = _shape.shape.height - HEAD_HEIGHT
	_body_area_shape.position.y = body.height / 2.0


## Moves the feet but keeps the view where it is. The view then glides to its new height.
func _move_feet(up: float) -> void:
	global_position.y += up
	_head.position.y -= up


func _can_stand_at(feet: Vector3) -> bool:
	# A touch smaller than the player, so the floor and nearby walls don't count.
	var room := CapsuleShape3D.new()
	room.radius = _standing_shape.radius - 0.02
	room.height = _standing_shape.height - 0.04
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.transform.origin = feet + Vector3.UP * _standing_shape.height / 2.0
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Uses the distance really covered, so pushing against a wall stays silent. So does crouching.
func _update_footsteps(moved: Vector3, delta: float) -> void:
	moved.y = 0.0
	if not is_on_floor() or crouching:
		return
	if moved.length() < 0.5 * delta:
		# Standing still: the next step comes soon after setting off.
		_walked = step_length * 0.7
		return
	_walked += moved.length()
	if _walked >= step_length:
		_walked -= step_length
		_footstep_sound.play()
		_make_noise(step_reach)


func _update_head() -> void:
	_head.rotation.x = clampf(look_pitch + _recoil, -MAX_LOOK_ANGLE, MAX_LOOK_ANGLE)


func _on_pistol_fired() -> void:
	_recoil += deg_to_rad(recoil_degrees)
	_make_noise(shot_reach)
