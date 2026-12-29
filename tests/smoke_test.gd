extends SceneTree
## Checks the basic rules of the game without opening a window. Run with:
##   godot --headless --fixed-fps 60 --path . --script tests/smoke_test.gd

const BODY := Vector3(0.0, 0.9, 0.0)
const HEAD := Vector3(0.0, 1.6, 0.0)
const EYE := Vector3(0.0, 1.62, 0.0)
## Everything that stops a shot: the world and the exact shapes of cover.
const SHOT_LAYERS := 5

var _failures := 0
var _main: Node
var _player: Player
var _pistol: Pistol
var _target: Target
var _enemy: Enemy
var _hud: Hud


func _initialize() -> void:
	_run()


func _run() -> void:
	print("-- Basics, in the practice room")
	await _open_game(true)
	await _check_start_click()
	await _check_mouse_and_keys()
	await _check_body_shots()
	await _check_headshot()
	await _check_misses()
	await _check_walls_are_solid()
	await _check_target_is_solid()
	await _check_jump()
	await _check_crouch()
	await _check_crouch_jump_height()
	await _check_hit_sounds()
	await _check_ammo()
	await _check_reload()
	await _check_footsteps()
	await _check_freeing_the_mouse()
	await _close_game()

	print("-- The fy_snow map")
	await _open_game(false)
	await _check_snow_start()
	_check_bases_are_hidden()
	await _check_lanes()
	await _check_berm()
	await _check_crates()
	await _check_snow_walls()
	await _check_shooting_past_cover()
	await _close_game()

	print("-- The enemy")
	await _open_game(false, true)
	await _check_enemy_start()
	await _check_patrol()
	await _check_enemy_blocked()
	await _check_enemy_down()
	await _check_enemy_sight()
	await _check_enemy_hearing()
	await _check_enemy_shoots()
	await _close_game()

	print("-- Player health")
	await _open_game(false)
	await _check_hurt()
	await _check_hit_areas()
	await _check_knocked_down()
	await _close_game()

	print("-- Teams")
	await _open_game(false, true)
	await _check_team_screen()
	await _check_teammates()
	await _check_team_bases()
	await _close_game()

	await _open_game(false, false, true)
	await _check_group()
	await _close_game()

	print("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures else 0)


func _open_game(practice: bool, with_enemy := false, with_all_enemies := false) -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	_player = _main.get_node("Player")
	_pistol = _main.get_node("Player/Head/Camera/Pistol")
	_enemy = _main.get_node("Enemy")
	_hud = _main.get_node("HUD")
	for child in _main.get_children():
		if child is Enemy and (child != _enemy or not with_enemy) and not with_all_enemies:
			child.free()
	if practice:
		_main.get_node("Map").free()
		var room: Node = load("res://scenes/maps/practice_room.tscn").instantiate()
		room.name = "Map"
		_main.add_child(room)
		_player.transform = Transform3D(Basis(), Vector3(0.0, 0.0, 3.5))
		_target = room.get_node("Target")
		_target.hit.connect(_hud._on_enemy_hit)
		_target.knocked_down.connect(_hud._on_enemy_knocked_down)
	root.add_child(_main)
	await _seconds(0.5)


func _close_game() -> void:
	# Let the last sounds stop before closing, or Godot warns about them.
	_main.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame


func _check_start_click() -> void:
	var shots := [0]
	var count := func() -> void: shots[0] += 1
	_pistol.fired.connect(count)
	await _click()
	_expect(not _player.playing and shots[0] == 0, "game waits until a team is picked")
	await _pick_team(Team.BLUE)
	_expect(_player.playing and shots[0] == 0, "picking a team starts the game without firing")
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
	_expect(not _target.is_down and _target.health == 32, "two body shots leave the target standing")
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
	var wall := _main.get_node("Map/Room/WallFront")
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


func _check_crouch() -> void:
	var camera: Camera3D = _player.get_node("Head/Camera")
	_put_player(Vector3(1.0, 0.0, 6.0))
	_player.rotation.y = 0.0
	await _seconds(0.3)
	var standing := camera.global_position.y
	_press_key(KEY_CTRL, true)
	await _seconds(0.6)
	_expect(_player.crouching and camera.global_position.y < standing - 0.7,
			"Ctrl crouches (eyes from %.2f to %.2f m)" % [standing, camera.global_position.y])
	var from := _player.global_position
	_press_key(KEY_W, true, true)
	var steps := await _count_steps(1.0)
	_press_key(KEY_W, false, true)
	var moved := from.distance_to(_player.global_position)
	_expect(moved > 1.5 and moved < 3.0 and steps == 0, "crouching is slow and silent (%.1f m in 1 s)" % moved)

	# A slab at 1.3 meters: enough room to crouch, not to stand.
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	slab.add_child(shape)
	_main.add_child(slab)
	slab.global_position = _player.global_position + Vector3.UP * 1.8
	await _seconds(0.1)
	_press_key(KEY_CTRL, false)
	await _seconds(0.5)
	_expect(_player.crouching, "stays down when there is no room to stand up")
	slab.free()
	await _seconds(0.6)
	_expect(not _player.crouching and absf(camera.global_position.y - standing) < 0.02, "letting go stands back up")


func _check_crouch_jump_height() -> void:
	var peaks: Array[float] = []
	for tapping: bool in [false, true]:
		_put_player(Vector3(1.0, 0.0, 6.0))
		await _seconds(0.3)
		Input.action_press("jump")
		var highest := 0.0
		for i in 60:
			await physics_frame
			# Hold crouch from early in the jump, or tap it over and over.
			if i >= 6:
				if tapping and i % 4 >= 2:
					Input.action_release("crouch")
				else:
					Input.action_press("crouch")
			highest = maxf(highest, _player.global_position.y)
		Input.action_release("jump")
		Input.action_release("crouch")
		await _seconds(0.5)
		peaks.append(highest)
		_expect(_player.is_on_floor() and not _player.crouching and absf(_player.global_position.y) < 0.02,
				"lands on its feet after a crouch-jump")
	_expect(peaks[0] > 1.45 and peaks[0] < 1.6, "a crouch-jump reaches %.2f m" % peaks[0])
	_expect(peaks[1] < 1.6, "tapping crouch in the air gives no extra height (%.2f m)" % peaks[1])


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


func _check_ammo() -> void:
	_aim_at(Vector3(-5.0, 2.5, -9.0))
	_pistol.reload()
	await _seconds(_pistol.reload_time + 0.2)
	_expect(_pistol.ammo == _pistol.magazine_size and _hud_ammo() == str(_pistol.magazine_size),
			"a full magazine holds %d shots" % _pistol.magazine_size)
	await _press_reload()
	_expect(not _pistol.reloading, "a full pistol doesn't reload")
	await _click()
	_expect(_pistol.ammo == _pistol.magazine_size - 1 and _hud_ammo() == str(_pistol.ammo),
			"a shot uses one bullet and the screen shows it")
	var shots := 1
	for i in _pistol.magazine_size * 2:
		await _seconds(0.25)
		if _pistol.shoot():
			shots += 1
	_expect(shots == _pistol.magazine_size and _pistol.ammo == 0, "the pistol stops firing when empty")
	var shot: AudioStreamPlayer = _pistol.get_node("ShotSound")
	var empty: AudioStreamPlayer = _pistol.get_node("EmptySound")
	await _seconds(1.0)
	shot.stop()
	empty.stop()
	_pistol.shoot()
	_expect(empty.playing and not shot.playing, "an empty pistol only clicks")
	_expect(_hud.get_node("%ReloadHint").visible, "the screen says to reload")


func _check_reload() -> void:
	var rest := _pistol.position
	await _press_reload()
	_expect(_pistol.reloading, "R starts a reload")
	await _seconds(_pistol.reload_time * 0.5)
	_expect(not _pistol.shoot() and _pistol.ammo == 0, "can't shoot during a reload")
	await _seconds(_pistol.reload_time * 0.5 + 0.1)
	_expect(not _pistol.reloading and _pistol.ammo == _pistol.magazine_size, "reload fills the magazine")
	_expect(_pistol.position.is_equal_approx(rest) and not _pistol.loading_hand.visible,
			"the pistol is back in place after a reload")
	_expect(not _hud.get_node("%ReloadHint").visible and _hud_ammo() == str(_pistol.magazine_size),
			"the screen shows a full magazine")
	_expect(_pistol.shoot(), "the pistol fires again")
	await _press_reload()
	_expect(_pistol.reloading, "can reload before the magazine is empty")
	await _seconds(_pistol.reload_time + 0.1)
	_expect(_pistol.ammo == _pistol.magazine_size, "and it is full again")


func _hud_ammo() -> String:
	return (_hud.get_node("%Ammo") as Label).text


func _press_reload() -> void:
	_press_key(KEY_R, true)
	await _seconds(0.05)
	_press_key(KEY_R, false)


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


func _check_snow_start() -> void:
	await _pick_team(Team.BLUE)
	var spawns := get_nodes_in_group("west_spawns")
	var on_spawn := spawns.any(func(spawn: Node3D) -> bool:
		return spawn.global_position.distance_to(_player.global_position) < 0.1)
	_expect(spawns.size() == 8 and get_nodes_in_group("east_spawns").size() == 8, "each base has 8 start spots")
	_expect(on_spawn and _player.is_on_floor(), "player starts in the west base, standing on the snow")


func _check_bases_are_hidden() -> void:
	var seen := 0
	for west: Node3D in get_nodes_in_group("west_spawns"):
		for east: Node3D in get_nodes_in_group("east_spawns"):
			if not _is_blocked(west.global_position + EYE, east.global_position + EYE):
				seen += 1
	_expect(seen == 0, "no start spot can see into the other base (%d can)" % seen)


## The routes are the ones drawn in design/fy_snow, turned into meters.
func _check_lanes() -> void:
	var north: Array[Vector2] = [Vector2(-16, -5.6), Vector2(-12.4, -6.8), Vector2(-9.2, -11.6), Vector2(-6.4, -13.2),
			Vector2(10.8, -8.4), Vector2(16, -5.6), Vector2(18.8, 1.2)]
	var south: Array[Vector2] = [Vector2(-16, 5.6), Vector2(-14, 6.8), Vector2(-6.4, 13.2),
			Vector2(9.2, 5.6), Vector2(16, 5.6), Vector2(18.8, 1.2)]
	for lane: Array in [["north", north], ["south", south]]:
		_put_player(Vector3(-18.8, 0.0, -1.2))
		var time := await _walk(lane[1])
		_expect(time > 0.0, "the %s lane leads to the other base (%.0f s)" % [lane[0], time])


func _check_berm() -> void:
	_put_player(Vector3(-11.0, 0.0, 1.0))
	_player.rotation.y = -PI / 2.0
	Input.action_press("move_forward")
	await _seconds(0.8)
	_expect(_player.global_position.x < -8.5, "the snow berm stops a walking player")
	_put_player(Vector3(-10.4, 0.0, 1.0))
	await _seconds(0.1)
	Input.action_press("jump")
	await _seconds(1.2)
	Input.action_release("jump")
	Input.action_release("move_forward")
	_expect(_player.global_position.x > -7.4, "but you can jump over it")


func _check_crates() -> void:
	var start := Vector3(-8.6, 0.0, 8.0)
	await _jump_east(start, false)
	_expect(_player.global_position.y < 0.1, "a normal jump doesn't reach the low crate")
	await _jump_east(start, true)
	_expect(absf(_player.global_position.y - 1.4) < 0.05, "a crouch-jump gets onto the low crate")
	await _jump_east(Vector3(-6.7, 1.4, 8.0), true)
	_expect(absf(_player.global_position.y - 2.8) < 0.05, "and from there onto the tall crate")


## Walks east, jumps, and lets go of everything after landing.
func _jump_east(from: Vector3, crouch: bool) -> void:
	_put_player(from)
	_player.rotation.y = -PI / 2.0
	await _seconds(0.3)
	Input.action_press("move_forward")
	await _seconds(0.1)
	Input.action_press("jump")
	await _seconds(0.15)
	if crouch:
		Input.action_press("crouch")
	await _seconds(0.45)
	Input.action_release("move_forward")
	Input.action_release("jump")
	await _seconds(0.5)
	Input.action_release("crouch")
	await _seconds(0.4)


func _check_snow_walls() -> void:
	for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		_put_player(Vector3(19.0 * way.x, 0.0, 14.0 * way.z))
		_player.rotation.y = atan2(-way.x, -way.z)
		Input.action_press("move_forward")
		Input.action_press("jump")
		await _seconds(2.0)
		Input.action_release("move_forward")
		Input.action_release("jump")
		await _seconds(0.5)
		var at := _player.global_position
		_expect(absf(at.x) < 22.4 and absf(at.z) < 16.0 and absf(at.y) < 0.1, "can't leave the yard at %.1v" % at)


func _check_shooting_past_cover() -> void:
	_target = load("res://scenes/target.tscn").instantiate()
	_target.position = Vector3(-5.5, 0.0, 0.0)
	_main.add_child(_target)
	_put_player(Vector3(-11.2, 0.0, 0.0))
	await _shoot_at(_target.global_position + HEAD)
	_expect(_target.is_down, "a target can be hit from behind the snow berm")
	await _seconds(4.0)
	_put_player(Vector3(-17.0, 0.0, 0.0))
	await _shoot_at(_target.global_position + HEAD)
	_expect(_target.health == _target.max_health, "but not through the palisade")


func _check_enemy_start() -> void:
	var near_base := get_nodes_in_group("east_spawns").any(func(home: Node3D) -> bool:
		return home.global_position.distance_to(_enemy.global_position) < 4.0)
	_expect(near_base, "the enemy starts in the east base")
	_expect(is_equal_approx(_enemy.move_speed, _player.move_speed), "it is as fast as the player")
	# It must not knock the player down in the middle of the other checks.
	_enemy.damage = 0
	await _pick_team(Team.BLUE)


## Follows the enemy for three minutes while it patrols.
func _check_patrol() -> void:
	_put_player(Vector3(-21.5, 0.0, 15.0))
	_enemy.sight_range = 0.0
	var steps: AudioStreamPlayer3D = _enemy.get_node("FootstepSound")
	var visited := {}
	var fastest := 0.0
	var walked := 0.0
	var idle := 0.0
	var longest_idle := 0.0
	var heard := 0
	var in_cover := 0
	var outside := 0
	var before := _enemy.global_position
	for i in 60 * 180:
		await physics_frame
		var at := _enemy.global_position
		# Along the ground only: brushing the edge of a snow berm lifts it a little.
		var moved := Vector2(at.x - before.x, at.z - before.z).length()
		before = at
		walked += moved
		fastest = maxf(fastest, moved * 60.0)
		idle = 0.0 if moved > 0.01 else idle + 1.0 / 60.0
		longest_idle = maxf(longest_idle, idle)
		if steps.playing:
			heard += 1
			steps.stop()
		if absf(at.x) > 22.4 or absf(at.z) > 16.0 or absf(at.y) > 0.1:
			outside += 1
		if i % 10 == 0 and _is_in_cover(at):
			in_cover += 1
		if _enemy.state == Enemy.State.LOOKING and _enemy.spot and at.distance_to(_enemy.spot.global_position) < 1.0:
			visited[_enemy.spot] = true
	_expect(visited.size() >= 8, "it patrols the map (%d of %d spots in 3 minutes, %d m)" % [
			visited.size(), get_nodes_in_group("patrol_spots").size(), walked])
	_expect(fastest <= _player.move_speed + 0.05, "it never runs faster than the player (%.1f m/s)" % fastest)
	_expect(longest_idle < _enemy.longest_stop + 1.0, "it never gets stuck (longest stop %.1f s)" % longest_idle)
	_expect(outside == 0 and in_cover == 0, "it stays on the ground, inside the yard and out of the cover")
	_expect(absf(heard - walked / _enemy.step_length) < 5.0, "its footsteps can be heard (%d)" % heard)


## Stands right in its way.
func _check_enemy_blocked() -> void:
	var ahead := Vector3.ZERO
	while _enemy.state != Enemy.State.WALKING or _enemy.velocity.length() < 4.9 or _is_in_cover(ahead):
		await physics_frame
		ahead = _enemy.global_position + _enemy.velocity.normalized()
	_put_player(ahead)
	var player_at := _player.global_position
	await _seconds(0.3)
	var gap := Vector2(_enemy.global_position.x, _enemy.global_position.z).distance_to(
			Vector2(_player.global_position.x, _player.global_position.z))
	_expect(gap > 0.6, "it can't walk through the player")
	_expect(_player.global_position.distance_to(player_at) < 0.1, "and doesn't push the player away")
	var from := _enemy.global_position
	await _seconds(6.0)
	_expect(_enemy.global_position.distance_to(from) > 2.0, "it finds another way when the player blocks it")


func _check_enemy_down() -> void:
	var knockdowns := _hud.knockdowns
	var figure: Node3D = _enemy.get_node("Sway")
	_enemy.set_physics_process(false)
	_enemy.global_position = Vector3(-5.5, 0.0, 0.0)
	_put_player(Vector3(-11.2, 0.0, 0.0))
	await _seconds(0.3)
	await _shoot_at(_enemy.global_position + BODY)
	_enemy.set_physics_process(true)
	_expect(_enemy.state != Enemy.State.DOWN, "one body shot doesn't stop it")
	_enemy.set_physics_process(false)
	_enemy.global_position = Vector3(-5.5, 0.0, 0.0)
	await _shoot_at(_enemy.global_position + HEAD)
	_enemy.set_physics_process(true)
	_expect(_enemy.state == Enemy.State.DOWN and _hud.knockdowns == knockdowns + 1, "a headshot knocks it down and counts")
	var fell_at := _enemy.global_position
	await _seconds(1.0)
	_expect(_enemy.global_position.distance_to(fell_at) < 0.1 and figure.visible, "it stays where it fell")
	await _seconds(2.5)
	_expect(not figure.visible, "then it is gone")
	await _seconds(2.0)
	_expect(figure.visible and _enemy.state != Enemy.State.DOWN and _enemy.global_position.x > 17.0,
			"after 5 seconds it is back in its own base")
	await _seconds(4.0)
	_expect(_enemy.global_position.x < 17.0 or _enemy.velocity.length() > 1.0, "and goes on patrol again")
	_enemy.sight_range = 25.0


## Puts the enemy on the pond, or somewhere else, facing west. And the player where it's told.
func _face_off(player_at: Vector3, enemy_at := Vector3(-5.5, 0.0, 0.0)) -> void:
	_enemy.sight_range = 0.0
	_enemy.global_position = enemy_at
	_enemy.velocity = Vector3.ZERO
	_enemy.rotation.y = PI / 2.0
	_enemy.spot = null
	_enemy._look_around()
	_put_player(player_at)
	await physics_frame
	await physics_frame
	_enemy.rotation.y = PI / 2.0
	_enemy._look_around()
	_enemy.sight_range = 25.0


func _check_enemy_sight() -> void:
	await _face_off(Vector3(-12.0, 0.0, 2.0))
	await _seconds(0.6)
	var facing := -_enemy.global_basis.z
	var to_player := (_player.global_position - _enemy.global_position).normalized()
	_expect(_enemy.state == Enemy.State.WATCHING and facing.dot(to_player) > 0.99, "it sees a player in front of it and faces them")

	# Step out of sight, behind the palisade.
	var last_seen := _player.global_position
	_put_player(Vector3(-17.5, 0.0, 0.0))
	await _seconds(0.1)
	_expect(_enemy.state == Enemy.State.WALKING, "it can't see through the palisade")
	var closest := 99.0
	for i in 60 * 4:
		await physics_frame
		closest = minf(closest, _enemy.global_position.distance_to(last_seen))
	_expect(closest < 1.0, "it goes to where it last saw the player")

	await _face_off(Vector3(0.0, 0.0, 8.0))
	await _seconds(0.5)
	_expect(_enemy.state != Enemy.State.WATCHING, "it doesn't see a player behind it")

	Input.action_press("crouch")
	await _seconds(0.6)
	# From across the pond. A bot right next to the berm can look over it.
	await _face_off(Vector3(-9.3, 0.0, 0.6), Vector3(-3.0, 0.0, 0.0))
	await _seconds(0.5)
	_expect(_enemy.state != Enemy.State.WATCHING, "it doesn't see a player crouching behind the snow berm")
	Input.action_release("crouch")
	await _seconds(0.5)
	_expect(_enemy.state == Enemy.State.WATCHING, "but it does when the player stands up")


func _check_enemy_hearing() -> void:
	# On the far side of the crates, out of its sight.
	var hidden := Vector3(-4.8, 0.0, 9.6)
	await _face_off(hidden)
	_player.rotation.y = 0.0
	_aim_at(Vector3(-4.8, 3.0, 15.0))
	_enemy.shortest_stop = 9.0
	_enemy.longest_stop = 9.0
	_enemy._look_around()
	await _seconds(0.3)
	_expect(_enemy.state == Enemy.State.LOOKING, "it doesn't notice a quiet player behind cover")
	if _pistol.ammo == 0:
		_pistol.reload()
		await _seconds(2.0)
	_pistol.shoot()
	_expect(_enemy.state == Enemy.State.WALKING and _enemy.spot == null, "it goes to look when it hears a shot")

	for crouched: bool in [true, false]:
		if crouched:
			Input.action_press("crouch")
			await _seconds(0.4)
		await _face_off(hidden, Vector3(-5.0, 0.0, 3.0))
		_player.rotation.y = -PI / 2.0
		Input.action_press("move_right")
		await _seconds(0.9)
		var noticed := _enemy.state != Enemy.State.LOOKING
		Input.action_release("move_right")
		Input.action_release("crouch")
		await _seconds(0.3)
		if crouched:
			_expect(not noticed, "it doesn't hear a crouching player")
		else:
			_expect(noticed, "it hears nearby footsteps")


func _check_enemy_shoots() -> void:
	var hits := [0]
	var count := func(_direction: float) -> void: hits[0] += 1
	_player.hurt.connect(count)
	_enemy.damage = 1
	_player.max_health = 500
	_player.health = 500
	# 12 m apart in the open north lane.
	await _face_off(Vector3(0.0, 0.0, -14.0), Vector3(12.0, 0.0, -14.4))
	await _seconds(_enemy.reaction_time - 0.1)
	_expect(_enemy.state == Enemy.State.WATCHING and hits[0] == 0, "it needs a moment before the first shot")
	await _seconds(30.0)
	_expect(hits[0] > 4 and hits[0] < 32, "it hits a player who stands still some of the time (%d times in 30 s)" % hits[0])
	_expect(_player.health == 500 - hits[0], "every hit costs health")

	_player.playing = false
	hits[0] = 0
	await _seconds(3.0)
	_expect(hits[0] == 0 and _enemy.state != Enemy.State.WATCHING, "it leaves the player alone while the game is paused")
	_player.playing = true

	Input.action_press("crouch")
	await _face_off(Vector3(-9.3, 0.0, 0.6), Vector3(-3.0, 0.0, 0.0))
	hits[0] = 0
	_enemy.set_physics_process(false)
	await physics_frame
	for i in 60:
		_enemy._shoot((_player.get_chest() - _enemy.global_position - Enemy.EYES).normalized())
	_expect(hits[0] == 0, "its shots don't go through the snow berm")
	_enemy.set_physics_process(true)
	Input.action_release("crouch")
	_player.hurt.disconnect(count)


func _check_hurt() -> void:
	var directions: Array[float] = []
	var note := func(direction: float) -> void: directions.append(direction)
	_player.hurt.connect(note)
	_player.take_hit(15, false)
	_expect(_player.health == 100, "the player can't be hurt before the game starts")
	await _pick_team(Team.BLUE)
	_put_player(Vector3(-11.0, 0.0, 4.0))
	_player.rotation.y = 0.0
	var at := _player.global_position
	var shooter := Node3D.new()
	shooter.set_script(load("res://tests/dummy_shooter.gd"))
	_main.add_child(shooter)
	for side: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		shooter.global_position = at + side * 5.0
		_player.take_hit(15, false, shooter)
	shooter.free()
	_expect(_player.health == 55 and (_hud.get_node("%Health") as Label).text == "55", "hits cost health and the screen shows it")
	_expect(is_zero_approx(directions[0]) and is_equal_approx(directions[1], PI / 2.0)
			and is_equal_approx(directions[2], -PI / 2.0), "the arrow points to where the shot came from")
	_expect((_hud.get_node("%HurtFrame") as Control).modulate.a > 0.9, "the edges of the screen turn red")
	await _seconds(1.5)
	_expect((_hud.get_node("%HurtFrame") as Control).modulate.a < 0.01, "and clear up again")
	_player.hurt.disconnect(note)

	# Straight down, past the player's own body.
	_player.look_pitch = -PI / 2.0
	await _seconds(0.2)
	_pistol.shoot()
	_expect(_player.health == 55, "the player can't shoot themselves")
	_player.look_pitch = 0.0


## What a shot from the side would hit at different heights.
func _check_hit_areas() -> void:
	await _seconds(0.3)
	_expect(_area_at(0.3) == "BodyArea" and _area_at(1.2) == "BodyArea" and _area_at(1.62) == "HeadArea",
			"others can hit the player's body and head")
	Input.action_press("crouch")
	await _seconds(0.7)
	_expect(_area_at(0.3) == "BodyArea" and _area_at(0.82) == "HeadArea" and _area_at(1.2) == "",
			"crouching makes the player a smaller target")
	Input.action_release("crouch")
	await _seconds(0.5)


func _area_at(height: float) -> String:
	var at := _player.global_position + Vector3.UP * height
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.RIGHT * 2.0, at, SHOT_LAYERS)
	ray.collide_with_areas = true
	var result := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	return (result.collider as Node).name if result else ""


func _check_knocked_down() -> void:
	var down_screen: Control = _hud.get_node("%DownScreen")
	_pistol.shoot()
	await _seconds(0.3)
	_pistol.reload()
	await _seconds(0.3)
	_player.take_hit(34, true)
	_expect(_player.is_down and _player.health == 0 and down_screen.visible, "a headshot knocks the player down")
	_expect(not (_hud.get_node("%HurtFrom") as Control).visible, "the arrow doesn't cover the countdown")
	await _seconds(0.5)
	var at := _player.global_position
	Input.action_press("move_forward")
	await _click()
	await _seconds(0.5)
	Input.action_release("move_forward")
	_expect(_player.global_position.distance_to(at) < 0.1 and _pistol.ammo == _pistol.magazine_size and _area_at(0.3) == "",
			"while down, the player can't move, shoot or be hit")
	await _seconds(_player.return_time - 0.6)
	var home := get_nodes_in_group("west_spawns").any(func(spot: Node3D) -> bool:
		return spot.global_position.distance_to(_player.global_position) < 0.2)
	_expect(not _player.is_down and home and not down_screen.visible, "after 3 seconds the player is back in the west base")
	_expect(_player.health == 100 and _pistol.ammo == _pistol.magazine_size and not _pistol.reloading and _pistol.visible,
			"with full health and a full magazine")
	at = _player.global_position
	Input.action_press("move_right")
	await _seconds(0.5)
	Input.action_release("move_right")
	_expect(_player.global_position.distance_to(at) > 1.0 and _pistol.shoot(), "and can move and shoot again")
	_expect(_area_at(0.3) == "BodyArea", "and can be hit again")


func _check_team_screen() -> void:
	var team_screen: Control = _hud.get_node("%TeamScreen")
	var pause_screen: Control = _hud.get_node("%StartScreen")
	var health: Control = _hud.get_node("%Health")
	_expect(team_screen.visible and not pause_screen.visible and not health.is_visible_in_tree() and not _pistol.visible,
			"the game opens on the team screen")
	# The hardest case: the only start spot is the one a bot is standing on.
	var spots := get_nodes_in_group("east_spawns")
	for spot: Node in spots.slice(1):
		spot.remove_from_group("east_spawns")
	_enemy.set_physics_process(false)
	_enemy.global_position = spots[0].global_position
	await _seconds(0.1)
	await _pick_team(Team.ORANGE)
	_expect(_player.team == Team.ORANGE and not team_screen.visible and health.is_visible_in_tree(),
			"clicking Team Orange joins it")
	_expect(_is_at_base(_player, "east_spawns"), "Orange starts in the east base, also where a bot just stood")
	_enemy.set_physics_process(true)
	for spot: Node in spots.slice(1):
		spot.add_to_group("east_spawns")
	_expect(_pistol.visible and _glove_color() == Team.COLORS[Team.ORANGE], "with orange gloves")
	_expect(_enemy.team == Team.BLUE and _is_at_base(_enemy, "west_spawns") and _bot_color() == Team.COLORS[Team.BLUE],
			"the bots become blue and start in the west base")

	var at := _player.global_position
	_press_key(KEY_ESCAPE, true)
	_press_key(KEY_ESCAPE, false)
	await _seconds(0.1)
	_expect(not _player.playing and pause_screen.visible and not team_screen.visible, "Esc pauses without asking for a team again")
	var ammo := _pistol.ammo
	await _click()
	_expect(_player.playing and _player.team == Team.ORANGE and _pistol.ammo == ammo
			and _player.global_position.distance_to(at) < 0.1, "and a click continues where the player was")


func _check_teammates() -> void:
	var figure: Target = _enemy.get_node("Sway/Figure")
	var marks := [0]
	var count := func(_is_head: bool) -> void: marks[0] += 1
	_enemy.hit.connect(count)
	for teammates: bool in [true, false]:
		_enemy.join(Team.ORANGE if teammates else Team.BLUE)
		_enemy.shortest_stop = 20.0
		_enemy.longest_stop = 20.0
		await _face_off(Vector3(-12.0, 0.0, 0.0))
		_player.health = 100
		await _seconds(0.4)
		_expect((_enemy.state == Enemy.State.WATCHING) != teammates,
				"a bot ignores its teammates" if teammates else "but goes after the other team")
		_enemy.set_physics_process(false)
		_enemy._shoot((_player.get_chest() - _enemy.global_position - Enemy.EYES).normalized())
		_expect(_player.health == (100 if teammates else 100 - _enemy.damage),
				"a teammate's shot doesn't hurt the player" if teammates else "a shot from the other team does")
		await _shoot_at(_enemy.global_position + BODY)
		_expect(figure.health == (100 if teammates else 66) and marks[0] == (0 if teammates else 1),
				"the player can't hurt a teammate" if teammates else "but can hurt the other team")
		_enemy.set_physics_process(true)
	_enemy.hit.disconnect(count)


func _check_team_bases() -> void:
	(_enemy.get_node("Sway/Figure") as Target).take_hit(100, true, _player)
	_player.take_hit(100, true, _enemy)
	await _seconds(_player.return_time + 0.2)
	_expect(not _player.is_down and _is_at_base(_player, "east_spawns"), "a knocked-down orange player comes back in the east")
	await _seconds(_enemy.return_time - _player.return_time + 0.4)
	_expect(_enemy.state != Enemy.State.DOWN and _is_at_base(_enemy, "west_spawns"), "a knocked-down blue bot comes back in the west")


func _is_at_base(who: Node3D, base: StringName) -> bool:
	return get_nodes_in_group(base).any(func(spot: Node3D) -> bool:
		return spot.global_position.distance_to(who.global_position) < 0.3)


func _glove_color() -> Color:
	return ((_pistol.get_node("Hand") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color


func _bot_color() -> Color:
	var body: MeshInstance3D = _enemy.get_node("Sway/Figure/Pivot/Body")
	return (body.get_surface_override_material(0) as StandardMaterial3D).albedo_color


## All three at once, for a minute.
func _check_group() -> void:
	var bots := get_nodes_in_group("enemies")
	_expect(bots.size() == 3, "there are three enemies")
	_put_player(Vector3(-21.5, 0.0, 15.0))
	var walked := {}
	var before := {}
	var same_spot := 0
	for bot: Enemy in bots:
		bot.sight_range = 0.0
		bot.damage = 0
		walked[bot] = 0.0
		before[bot] = bot.global_position
	for i in 60 * 60:
		await physics_frame
		for bot: Enemy in bots:
			walked[bot] += bot.global_position.distance_to(before[bot])
			before[bot] = bot.global_position
			for other: Enemy in bots:
				if bot != other and bot.spot != null and bot.spot == other.spot:
					same_spot += 1
	_expect(walked.values().min() > 100.0, "all of them keep patrolling (%d, %d and %d m in a minute)" % walked.values())
	_expect(same_spot == 0, "they spread out over different spots")
	var knockdowns := _hud.knockdowns
	for bot: Enemy in bots:
		(bot.get_node("Sway/Figure") as Target).take_hit(_pistol.damage, true)
	_expect(_hud.knockdowns == knockdowns + 3, "knocking down any of them counts")
	await _seconds(6.0)
	var homes := bots.map(func(bot: Enemy) -> Vector3: return bot.global_position)
	_expect(homes[0].distance_to(homes[1]) > 0.7 and homes[0].distance_to(homes[2]) > 0.7
			and homes[1].distance_to(homes[2]) > 0.7, "they come back without standing in each other")


## Whether someone standing there would overlap a piece of cover or a wall.
func _is_in_cover(at: Vector3) -> bool:
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.transform.origin = at + Vector3.UP * 0.95
	query.collision_mask = 1 | 16
	return not _player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _put_player(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO


## Walks from point to point. Returns the time it took, or -1 if the player got stuck.
func _walk(points: Array[Vector2]) -> float:
	var frames := 0
	Input.action_press("move_forward")
	for point in points:
		var limit := frames + 60 * 10
		while true:
			var to := point - Vector2(_player.global_position.x, _player.global_position.z)
			if to.length() < 0.15:
				break
			if frames > limit:
				Input.action_release("move_forward")
				return -1.0
			_player.rotation.y = atan2(-to.x, -to.y)
			await physics_frame
			frames += 1
	Input.action_release("move_forward")
	return frames / 60.0


func _is_blocked(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, SHOT_LAYERS)
	return not _player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _press_key(key: Key, pressed: bool, with_ctrl := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	event.ctrl_pressed = with_ctrl
	Input.parse_input_event(event)


## Clicks the team's button, where it is on the screen.
func _pick_team(team: int) -> void:
	var button: Button = _hud.get_node("%OrangeButton" if team == Team.ORANGE else "%BlueButton")
	await _click(root.get_final_transform() * button.get_global_rect().get_center())
	await _seconds(0.1)


func _click(at := Vector2.ZERO) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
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
