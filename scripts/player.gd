class_name Player
extends CharacterBody3D
## First-person movement, mouse look, health, and the weapons the player has. Passes the shoot and
## reload buttons on to the one in their hands.
## Others see the player's body, and hit it with their shots.

## Sent when the player starts playing (mouse captured) or opens the menu (mouse freed).
signal playing_changed(playing: bool)
signal team_changed(team: int)
## About the gun in the player's hands. `ammo` is NO_AMMO when it is the knife.
signal ammo_changed(ammo: int, reloading: bool)
## The names of the weapons by slot, empty where there is none, and which slot is in the hands.
signal weapons_changed(titles: Array[String], in_hand: int)
signal health_changed(health: int)
## `direction` is the side the hit came from, in radians: 0 is ahead, positive is to the right.
signal hurt(direction: float)
## The player stays down until the next round.
signal knocked_down(shooter: Node3D)
signal came_back

@export_group("Movement")
@export_range(1.0, 15.0, 0.1) var move_speed: float = 5.0
## How quickly the player reaches full speed and stops again.
@export_range(5.0, 100.0, 1.0) var acceleration: float = 45.0
## How high a jump goes, in meters, and how many seconds it takes from the ground to the ground.
@export_range(0.2, 3.0, 0.01) var jump_height: float = 1.03
@export_range(0.2, 2.0, 0.05) var jump_time: float = 0.7
## Meters walked between footstep sounds.
@export_range(0.5, 5.0, 0.1) var step_length: float = 2.0
## Walking speed while crouching, as a share of the normal speed.
@export_range(0.1, 1.0, 0.05) var crouch_speed: float = 0.45

@export_group("Health")
@export_range(1, 500) var max_health: int = 100

@export_group("Aiming")
## How far the view turns for each step of the mouse sensitivity in the settings.
@export_range(0.00005, 0.001, 0.000001) var turn_per_step: float = 0.000196

const NO_AMMO := -1
const MAX_LOOK_ANGLE := deg_to_rad(88.0)
const AIR_CONTROL := 0.3
## One and a half heads lower than standing.
const CROUCH_HEIGHT := 1.2
## Crouching in the air pulls the feet up this far, to get onto things too high for a normal jump.
const LEG_TUCK := 0.45
## How quickly the view moves between standing and crouching.
const CROUCH_VIEW_SPEED := 14.0
const LYING_EYES := 0.3
const LYING_TILT := deg_to_rad(65.0)
## Physics layer 2, "Player".
const SOLID_LAYER := 2

var playing := false
var team := Team.NONE
var crouching := false
var health: int
var is_down := false
## Before a round begins, the player can look around but not move or shoot.
var is_frozen := false
## While the buy menu is open, the mouse moves the cursor instead of the view, and can't shoot.
var is_buying := false
## What the player has, by Weapons.Slot. There is always a pistol and a knife.
var weapons: Dictionary[int, Weapon] = {}
## The one in their hands.
var weapon: Weapon
## Up and down look angle in radians, without recoil.
var look_pitch := 0.0

## How far the last shots moved the view, in radians: sideways and up.
var _recoil := Vector2.ZERO
var _recoil_recovery := 10.0
var _trigger_is_held := false
var _walked := 0.0
var _legs_tucked := false

@onready var _head: Node3D = $Head
@onready var _shape: CollisionShape3D = $Shape
@onready var _standing_shape: CapsuleShape3D = _shape.shape
@onready var _crouching_shape: CapsuleShape3D = _standing_shape.duplicate()
@onready var _standing_eyes := _head.position.y
@onready var _camera: Camera3D = $Head/Camera
@onready var _aim_ray: RayCast3D = $Head/Camera/AimRay
@onready var _body: PlayerBody = $Body
@onready var name_tag: Label3D = $Body/NameTag
@onready var _start_transform := global_transform
@onready var _footstep_sound: AudioStreamPlayer = $FootstepSound
@onready var _hurt_sound: AudioStreamPlayer = $HurtSound
@onready var _down_sound: AudioStreamPlayer = $DownSound


func _ready() -> void:
	_crouching_shape.height = CROUCH_HEIGHT
	# Nobody can shoot themselves.
	for area in _body.get_hit_areas():
		_aim_ray.add_exception(area)
	_body.show_only_shadow()
	_start_over_with_weapons()
	health = max_health
	# Deferred, so everything that listens is ready to hear the starting health.
	health_changed.emit.call_deferred(health)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and playing:
		set_playing(false)


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return

	if event.is_action_pressed("free_mouse"):
		get_viewport().set_input_as_handled()
		set_playing(false)
	elif is_down:
		return
	elif is_buying and event is InputEventMouse:
		return
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var turn := motion.screen_relative * turn_per_step * Settings.sensitivity
		rotate_y(-turn.x)
		look_pitch -= turn.y
		look_pitch = clampf(look_pitch, -MAX_LOOK_ANGLE, MAX_LOOK_ANGLE)
	elif event.is_action_pressed("shoot"):
		_trigger_is_held = true
		if not is_frozen:
			weapon.shoot()
	elif event.is_action_released("shoot"):
		_trigger_is_held = false
	elif event.is_action_pressed("reload"):
		weapon.reload()
	elif event.is_action_pressed("take_rifle"):
		switch_to(Weapons.Slot.RIFLE)
	elif event.is_action_pressed("take_pistol"):
		switch_to(Weapons.Slot.PISTOL)
	elif event.is_action_pressed("take_knife"):
		switch_to(Weapons.Slot.KNIFE)


func _process(delta: float) -> void:
	_recoil = _recoil.lerp(Vector2.ZERO, 1.0 - exp(-_recoil_recovery * delta))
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
			velocity.y = 4.0 * jump_height / jump_time
		_update_crouch(Input.is_action_pressed("crouch"))
		# The first shot came with the click.
		if _trigger_is_held and weapon.can_repeat():
			weapon.shoot()

	if not is_on_floor():
		velocity.y -= 8.0 * jump_height / (jump_time * jump_time) * delta

	var speed := move_speed * weapon.run_speed * (crouch_speed if crouching and is_on_floor() else 1.0)
	var wanted := global_basis * Vector3(input.x, 0.0, input.y) * speed
	var step := acceleration * delta * (1.0 if is_on_floor() else AIR_CONTROL)
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(wanted.x, wanted.z), step)
	velocity.x = flat.x
	velocity.z = flat.y
	var before := global_position
	move_and_slide()
	_update_footsteps(global_position - before, delta)


func join(new_team: int) -> void:
	team = new_team
	_body.wear(team)
	_start_over_with_weapons()
	team_changed.emit(team)
	set_playing(true)


## Back to how the game opens, for when a match is over.
func leave_team() -> void:
	team = Team.NONE
	prepare_round()
	weapon.hide()
	_body.hide()
	team_changed.emit(team)


## Gives the player a weapon, in place of the one they had in that slot, and puts it in their hands.
func carry(which: int) -> void:
	var slot := Weapons.SLOTS[which]
	_lose(slot)
	var new: Weapon = Weapons.IN_HAND[which].instantiate()
	new.kind = which
	new.holder = self
	new.aim_ray = _aim_ray
	if new is Gun:
		new.fired.connect(_on_gun_fired.bind(new))
		new.ammo_changed.connect(_tell_ammo.unbind(2))
	weapons[slot] = new
	_camera.add_child(new)
	if team != Team.NONE:
		new.wear(team)
	_take_in_hands(slot)


## Does nothing when the slot is empty, or already in the player's hands.
func switch_to(slot: int) -> void:
	if weapons.has(slot) and weapons[slot] != weapon:
		_take_in_hands(slot)


func has_weapon(which: int) -> bool:
	return weapons.values().any(func(other: Weapon) -> bool: return other.kind == which)


## What everyone begins with, and goes back to after dying.
func _start_over_with_weapons() -> void:
	for slot: int in weapons.keys():
		_lose(slot)
	carry(Weapons.KNIFE)
	carry(Weapons.GLOCK)


func _lose(slot: int) -> void:
	if not weapons.has(slot):
		return
	var old := weapons[slot]
	weapons.erase(slot)
	if weapon == old:
		weapon = null
	_camera.remove_child(old)
	old.queue_free()


func _take_in_hands(slot: int) -> void:
	_trigger_is_held = false
	weapon = weapons[slot]
	for other: Weapon in weapons.values():
		other.put_away()
		other.hide()
	_body.hold(weapon.kind)
	# Without a team there is no color to wear yet.
	if team != Team.NONE and not is_down:
		weapon.show()
		weapon.draw()
	# Deferred, so everything that listens is ready to hear about the first ones.
	_tell_weapons.call_deferred()


func _tell_weapons() -> void:
	var titles: Array[String] = []
	for slot: int in Weapons.Slot.values():
		titles.append(weapons[slot].title if weapons.has(slot) else "")
	weapons_changed.emit(titles, Weapons.SLOTS[weapon.kind])
	_tell_ammo()


func _tell_ammo() -> void:
	if weapon is Gun:
		ammo_changed.emit(weapon.ammo, weapon.reloading)
	else:
		ammo_changed.emit(NO_AMMO, false)


func set_playing(value: bool) -> void:
	playing = value
	_trigger_is_held = false
	_update_mouse()
	playing_changed.emit(value)


func _on_buy_menu_opened_changed(is_open: bool) -> void:
	is_buying = is_open
	_trigger_is_held = false
	_update_mouse()


## The cursor of the buy menu can't leave the window, because a click outside would open the menu.
func _update_mouse() -> void:
	if not playing:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif is_buying:
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Called by whoever shoots the player. Shots from teammates do nothing.
func take_hit(damage: int, _is_head: bool, shooter: Node3D = null) -> void:
	if not is_in_play() or Team.are_teammates(self, shooter):
		return
	health = maxi(health - damage, 0)
	var from := shooter.global_position if shooter else global_position
	var side := global_basis.inverse() * (from - global_position)
	hurt.emit(atan2(side.x, -side.z))
	health_changed.emit(health)
	if health == 0:
		_fall(shooter)
	else:
		_hurt_sound.play()


func set_visible_through_walls(value: bool) -> void:
	Silhouette.set_shown(_body, team, value)


## Whether the player can be seen and hurt: not while in the menu or knocked down.
func is_in_play() -> bool:
	return playing and not is_down


func get_eyes() -> Vector3:
	return _head.global_position


func get_chest() -> Vector3:
	return global_position + Vector3.UP * _shape.shape.height * 0.62


func _fall(shooter: Node3D) -> void:
	is_down = true
	_set_solid(false)
	_trigger_is_held = false
	weapon.put_away()
	weapon.hide()
	_body.fall()
	_down_sound.play()
	knocked_down.emit(shooter)


## Back to the base with full health and ammo, frozen until begin_round(). Whoever survived keeps
## their weapons, with the best one in their hands.
func prepare_round() -> void:
	is_frozen = true
	set_physics_process(false)
	_set_solid(false)
	var home := StartSpots.pick(self)
	global_transform = home.global_transform if home else _start_transform
	velocity = Vector3.ZERO
	look_pitch = 0.0
	_recoil = Vector2.ZERO
	_legs_tucked = false
	_set_crouching(false)
	_head.position.y = _standing_eyes
	_head.rotation.z = 0.0
	if is_down:
		is_down = false
		_start_over_with_weapons()
	for each: Weapon in weapons.values():
		each.reset()
	_take_in_hands(Weapons.Slot.RIFLE if weapons.has(Weapons.Slot.RIFLE) else Weapons.Slot.PISTOL)
	_body.stand_up()
	health = max_health
	health_changed.emit(health)
	came_back.emit()


func begin_round() -> void:
	is_frozen = false
	_set_solid(true)
	set_physics_process(true)


func _set_solid(value: bool) -> void:
	collision_layer = SOLID_LAYER if value else 0
	_body.set_hittable(value)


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
		Hearing.alert_bots(self, Hearing.STEP)


func _update_head() -> void:
	_head.rotation.x = clampf(look_pitch + _recoil.y, -MAX_LOOK_ANGLE, MAX_LOOK_ANGLE)
	_head.rotation.y = _recoil.x
	_body.pose(_head.position.y, _head.rotation.x)


func _on_gun_fired(gun: Gun) -> void:
	_recoil += Vector2(randf_range(-1.0, 1.0) * deg_to_rad(gun.recoil_side), deg_to_rad(gun.recoil_up))
	_recoil_recovery = gun.recoil_recovery
	Hearing.alert_bots(self, Hearing.SHOT)
