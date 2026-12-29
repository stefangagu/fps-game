extends SceneTree
## Checks the basic rules of the game without opening a window. Run with:
##   godot --headless --fixed-fps 60 --path . --script tests/smoke_test.gd

const BODY := Vector3(0.0, 0.9, 0.0)
const HEAD := Vector3(0.0, 1.6, 0.0)

var _failures := 0
var _player: Player
var _pistol: Pistol
var _target: Target
var _hud: Hud


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_player = main.get_node("Player")
	_pistol = main.get_node("Player/Head/Camera/Pistol")
	_target = main.get_node("Target")
	_hud = main.get_node("HUD")
	await _seconds(0.5)

	await _check_start_click()
	await _check_mouse_and_keys()
	await _check_body_shots()
	await _check_headshot()
	await _check_misses()
	await _check_walls_are_solid()
	await _check_target_is_solid()
	await _check_jump()
	await _check_hit_sounds()
	await _check_footsteps()
	await _check_freeing_the_mouse()

	# Let the last sounds stop before closing, or Godot warns about them.
	main.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame

	print("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures else 0)


func _check_start_click() -> void:
	var shots := [0]
	var count := func() -> void: shots[0] += 1
	_pistol.fired.connect(count)
	_expect(not _player.playing, "game waits for a click to start")
	await _click()
	_expect(_player.playing and shots[0] == 0, "first click starts the game without firing")
	_aim_at(Vector3(-5.0, 2.5, -9.0))
	await _click()
	_expect(shots[0] == 1, "next click fires one shot")
	_pistol.shoot()
	_expect(shots[0] == 1, "fire rate limits how fast shots go off")
	_pistol.fired.disconnect(count)


func _check_mouse_and_keys() -> void:
	_player.rotation.y = 0.0
	_player.look_pitch = 0.0
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(100.0, -50.0)
	motion.screen_relative = motion.relative
	Input.parse_input_event(motion)
	await _seconds(0.1)
	_expect(_player.rotation.y < 0.0 and _player.look_pitch > 0.0, "mouse right and up looks right and up")

	_player.rotation.y = 0.0
	var home := _player.global_position
	for key: Array in [[KEY_W, Vector3.FORWARD], [KEY_S, Vector3.BACK], [KEY_A, Vector3.LEFT], [KEY_D, Vector3.RIGHT]]:
		_player.global_position = home
		_player.velocity = Vector3.ZERO
		_press_key(key[0], true)
		await _seconds(0.5)
		_press_key(key[0], false)
		var moved := _player.global_position - home
		_expect(moved.dot(key[1]) > 1.0, "%s moves the right way" % OS.get_keycode_string(key[0]))
		await _seconds(0.3)
	_player.global_position = home


func _check_body_shots() -> void:
	await _shoot_at(_target.global_position + BODY)
	await _shoot_at(_target.global_position + BODY)
	_expect(not _target.is_down and _target.health == 1, "two body shots leave the target standing")
	await _shoot_at(_target.global_position + BODY)
	_expect(_target.is_down, "third body shot knocks it down")
	_expect(_hud.knockdowns == 1, "knockdown is counted")
	await _seconds(2.0)
	_expect(_target.is_down, "target is still down after 2 seconds")
	await _seconds(1.5)
	_expect(not _target.is_down and _target.health == _target.max_health,
			"target is back up with full health after 3 seconds")


func _check_headshot() -> void:
	await _shoot_at(_target.global_position + HEAD)
	_expect(_target.is_down, "one headshot knocks it down")
	_expect(_hud.knockdowns == 2, "second knockdown is counted")
	await _seconds(4.0)
	_expect(not _target.is_down, "target gets back up again")


func _check_misses() -> void:
	var wall := _player.get_parent().get_node("Room/WallFront")
	var marks := _marks_on(wall)
	await _shoot_at(Vector3(2.0, 2.0, -9.0))
	_expect(_target.health == _target.max_health, "shooting the wall does no damage")
	_expect(_marks_on(wall) == marks + 1, "shooting the wall leaves a mark")


func _check_walls_are_solid() -> void:
	for degrees: float in [0.0, 90.0, 180.0, 270.0, 45.0, 225.0]:
		_player.global_position = Vector3(1.0, 0.0, 3.0)
		_player.velocity = Vector3.ZERO
		_player.rotation.y = deg_to_rad(degrees)
		Input.action_press("move_forward")
		await _seconds(4.0)
		Input.action_release("move_forward")
		var at := _player.global_position
		var travelled := at.distance_to(Vector3(1.0, 0.0, 3.0))
		_expect(absf(at.x) < 6.0 and absf(at.z) < 9.0 and absf(at.y) < 0.1 and travelled > 1.0,
				"walls stop the player walking at %d degrees (ended at %.1v)" % [degrees, at])


func _check_target_is_solid() -> void:
	_player.global_position = _target.global_position + Vector3(0.0, 0.0, 3.0)
	_player.rotation.y = 0.0
	Input.action_press("move_forward")
	await _seconds(1.5)
	Input.action_release("move_forward")
	_expect(_player.global_position.z > _target.global_position.z + 0.5, "player can't walk through the target")


func _check_jump() -> void:
	_player.global_position = Vector3(0.0, 0.0, 6.0)
	_player.velocity = Vector3.ZERO
	await _seconds(0.3)
	Input.action_press("jump")
	var highest := 0.0
	for i in 60:
		await physics_frame
		highest = maxf(highest, _player.global_position.y)
	Input.action_release("jump")
	await _seconds(0.5)
	_expect(highest > 0.9 and _player.is_on_floor(), "player jumps %.2f m and lands" % highest)


func _check_hit_sounds() -> void:
	_player.global_position = Vector3(0.0, 0.0, 3.5)
	var shot: AudioStreamPlayer = _pistol.get_node("ShotSound")
	var body: AudioStreamPlayer3D = _target.get_node("BodyHitSound")
	var head: AudioStreamPlayer3D = _target.get_node("HeadHitSound")
	for shot_at: Array in [["wall", Vector3(2.0, 2.0, -9.0), false, false],
			["body", _target.global_position + BODY, true, false],
			["head", _target.global_position + HEAD, false, true]]:
		_aim_at(shot_at[1])
		await _seconds(0.8)
		shot.stop()
		body.stop()
		head.stop()
		_pistol.shoot()
		_expect(shot.playing and body.playing == shot_at[2] and head.playing == shot_at[3],
				"shooting the %s plays the right sounds" % shot_at[0])
	await _seconds(4.0)


func _check_footsteps() -> void:
	_player.global_position = Vector3(0.0, 0.0, 8.0)
	_player.rotation.y = 0.0
	_player.velocity = Vector3.ZERO
	await _seconds(0.3)
	_expect(await _count_steps(1.0) == 0, "standing still is silent")
	Input.action_press("move_forward")
	var steps := await _count_steps(1.6)
	_expect(steps >= 3 and steps <= 5, "walking plays footsteps (%d in 1.6 s)" % steps)
	Input.action_release("move_forward")
	_player.global_position = Vector3(1.0, 0.0, 8.6)
	_player.rotation.y = PI
	Input.action_press("move_forward")
	await _seconds(0.5)
	_expect(await _count_steps(1.5) == 0, "pushing against a wall is silent")
	Input.action_release("move_forward")


func _count_steps(time: float) -> int:
	var sound: AudioStreamPlayer = _player.get_node("FootstepSound")
	var steps := 0
	sound.stop()
	for i in roundi(time * Engine.physics_ticks_per_second):
		await physics_frame
		if sound.playing:
			steps += 1
			sound.stop()
	return steps


func _check_freeing_the_mouse() -> void:
	_press_key(KEY_ESCAPE, true)
	await _seconds(0.1)
	_expect(not _player.playing, "Esc frees the mouse")


func _press_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _click() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame


func _aim_at(point: Vector3) -> void:
	var to := point - (_player.global_position + Vector3(0.0, 1.62, 0.0))
	_player.rotation.y = atan2(-to.x, -to.z)
	_player.look_pitch = atan2(to.y, Vector2(to.x, to.z).length())


## Aims, lets the recoil settle, fires, then lets the hit register.
func _shoot_at(point: Vector3) -> void:
	_aim_at(point)
	await _seconds(0.8)
	_pistol.shoot()
	await _seconds(0.05)


func _marks_on(surface: Node) -> int:
	return surface.find_children("*", "MeshInstance3D", false, false).size()


func _seconds(time: float) -> void:
	await create_timer(time).timeout


func _expect(passed: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if passed else "FAIL", what])
	if not passed:
		_failures += 1
