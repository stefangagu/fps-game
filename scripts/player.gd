class_name Player
extends CharacterBody3D
## First-person movement and mouse look. Passes the shoot button on to the pistol.

## Sent when the player starts playing (mouse captured) or stops (mouse freed).
signal playing_changed(playing: bool)

@export_group("Movement")
@export_range(1.0, 15.0, 0.1) var move_speed: float = 5.0
## How quickly the player reaches full speed and stops again.
@export_range(5.0, 100.0, 1.0) var acceleration: float = 45.0
@export_range(1.0, 10.0, 0.1) var jump_strength: float = 4.5
## Meters walked between footstep sounds.
@export_range(0.5, 5.0, 0.1) var step_length: float = 2.0

@export_group("Aiming")
@export_range(0.0005, 0.01, 0.0001) var mouse_sensitivity: float = 0.002
## How far each shot kicks the view upward, in degrees.
@export_range(0.0, 10.0, 0.1) var recoil_degrees: float = 1.4
## How quickly the view settles after a shot.
@export_range(1.0, 30.0, 0.5) var recoil_recovery: float = 11.0

const MAX_LOOK_ANGLE := deg_to_rad(88.0)
const AIR_CONTROL := 0.3

var playing := false
## Up and down look angle in radians, without recoil.
var look_pitch := 0.0

var _recoil := 0.0
var _walked := 0.0

@onready var _head: Node3D = $Head
@onready var _pistol: Pistol = $Head/Camera/Pistol
@onready var _footstep_sound: AudioStreamPlayer = $FootstepSound


func _ready() -> void:
	_pistol.fired.connect(_on_pistol_fired)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing:
		set_playing(false)


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		# The click that starts the game must not also fire a shot.
		if event.is_action_pressed("shoot"):
			set_playing(true)
		return

	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		rotate_y(-motion.screen_relative.x * mouse_sensitivity)
		look_pitch -= motion.screen_relative.y * mouse_sensitivity
		look_pitch = clampf(look_pitch, -MAX_LOOK_ANGLE, MAX_LOOK_ANGLE)
	elif event.is_action_pressed("shoot"):
		_pistol.shoot()
	elif event.is_action_pressed("free_mouse"):
		set_playing(false)


func _process(delta: float) -> void:
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-recoil_recovery * delta))
	_update_head()


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if playing:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if is_on_floor() and Input.is_action_just_pressed("jump"):
			velocity.y = jump_strength

	if not is_on_floor():
		velocity += get_gravity() * delta

	var wanted := global_basis * Vector3(input.x, 0.0, input.y) * move_speed
	var step := acceleration * delta * (1.0 if is_on_floor() else AIR_CONTROL)
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(wanted.x, wanted.z), step)
	velocity.x = flat.x
	velocity.z = flat.y
	var before := global_position
	move_and_slide()
	_update_footsteps(global_position - before, delta)


func set_playing(value: bool) -> void:
	playing = value
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE
	playing_changed.emit(value)


## Uses the distance really covered, so pushing against a wall stays silent.
func _update_footsteps(moved: Vector3, delta: float) -> void:
	moved.y = 0.0
	if not is_on_floor():
		return
	if moved.length() < 0.5 * delta:
		# Standing still: the next step comes soon after setting off.
		_walked = step_length * 0.7
		return
	_walked += moved.length()
	if _walked >= step_length:
		_walked -= step_length
		_footstep_sound.play()


func _update_head() -> void:
	_head.rotation.x = clampf(look_pitch + _recoil, -MAX_LOOK_ANGLE, MAX_LOOK_ANGLE)


func _on_pistol_fired() -> void:
	_recoil += deg_to_rad(recoil_degrees)
