extends SceneTree
## Checks the basic rules of the game without opening a window. Run with:
##   godot --headless --fixed-fps 60 --path . --script tests/smoke_test.gd

const BODY := Vector3(0.0, 0.9, 0.0)
const HEAD := Vector3(0.0, 1.6, 0.0)
const EYE := Vector3(0.0, 1.62, 0.0)
## Everything that stops a shot: the world and the exact shapes of cover.
const SHOT_LAYERS := 5
## The weapon, how many shots to the body and to the head it takes, shots per minute, and whether
## it keeps firing while the button is held.
const WEAPON_TABLE: Array[Array] = [
	[Weapons.GLOCK, "Glock", 4, 2, 400, false],
	[Weapons.TECH_9, "Tech-9", 3, 2, 600, false],
	[Weapons.DEAGLE, "Deagle", 2, 1, 150, false],
	[Weapons.M4, "M4", 4, 2, 700, true],
	[Weapons.AK_47, "AK-47", 3, 1, 600, true],
]

var _failures := 0
var _main: Node
var _player: Player
## The gun the player is holding right now.
var _pistol: Gun:
	get:
		return _player.weapon as Gun
var _target: Target
var _bot: Bot
var _hud: Hud
var _shop: BuyMenu
var _menu: Menu


func _initialize() -> void:
	# Away from the player's own settings, and from other checks running at the same time.
	Settings.path = OS.get_temp_dir().path_join("fps_game_checks_%d.cfg" % OS.get_process_id())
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

	print("-- Weapons")
	await _open_game(true)
	await _pick_team(Team.BLUE)
	await _check_weapon_damage()
	await _check_fire_rates()
	await _check_holding_the_button()
	await _check_weapon_kick()
	await _check_weapon_reloads()
	await _check_switching_weapons()
	await _close_game()

	print("-- Rifle, pistol and knife")
	await _open_game(true)
	await _pick_team(Team.BLUE)
	await _check_weapon_keys()
	await _check_remembering_ammo()
	await _check_switching_time()
	await _check_knife_damage()
	await _check_knife_swings()
	await _check_knife_speed()
	await _check_losing_weapons()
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

	print("-- One bot")
	await _open_game(false, 1)
	await _check_bot_start()
	await _check_patrol()
	await _check_bot_blocked()
	await _check_bot_down()
	await _check_bot_sight()
	await _check_bot_hearing()
	await _check_bot_shoots()
	await _close_game()

	print("-- Player health")
	await _open_game(false)
	await _check_hurt()
	await _check_hit_areas()
	await _check_body_pose()
	await _check_body_moves()
	await _check_knocked_down()
	await _check_body_falls()
	await _close_game()

	print("-- Teams")
	await _open_game(false, 1)
	await _check_first_menu()
	await _check_team_choice()
	await _check_menu_while_playing()
	await _check_questions()
	await _check_teammates()
	await _check_team_bases()
	await _close_game()

	print("-- Settings")
	_forget_settings()
	await _open_game(false, 1)
	await _check_settings_page()
	await _check_sound_setting()
	await _check_sensitivity_setting()
	await _check_full_screen_setting()
	await _close_game()
	await _check_settings_are_remembered()

	print("-- Your name")
	_forget_settings()
	await _open_game(false, 5)
	await _check_name_question()
	await _check_name_in_table()
	await _check_name_setting()
	await _close_game()
	await _check_name_is_remembered()
	await _check_without_name()

	print("-- 5 against 5")
	await _open_game(false, 5)
	await _check_full_teams()
	await _check_score_table()
	await _check_round()
	await _check_bots_fight()
	await _check_match()
	await _check_new_game()
	await _close_game()

	print("-- Ending a round and a match")
	await _open_game(false, 2, true)
	await _check_clock()
	await _check_everyone_is_visible()
	await _check_draw()
	await _check_match_point()
	await _check_end_screen()
	await _check_golden_round()
	await _check_leaving_the_match()
	await _check_end_behind_menu()
	await _check_test_keys()
	await _close_game()

	print("-- Money and buying")
	await _open_game(false, 2, true, true)
	_check_prices()
	await _check_freeze_time()
	await _check_buy_menu()
	await _check_buying()
	await _check_buying_during_the_round()
	await _check_buying_with_the_mouse()
	await _check_buying_ends()
	await _check_earning()
	await _check_losing()
	await _check_most_money()
	await _check_buying_and_the_menu()
	await _check_buying_test_keys()
	await _close_game()

	_forget_settings()
	print("ALL PASSED" if _failures == 0 else "%d FAILED" % _failures)
	quit(1 if _failures else 0)


## Without bots, unless there is a team size. With 1, there is one bot on the other team.
## Rounds and matches only end by themselves with `real_rules`. Rounds begin at once, unless there
## is `buying` first.
func _open_game(practice: bool, team_size := 0, real_rules := false, buying := false) -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	_main.team_size = team_size
	if not real_rules:
		_main.round_time = 3600.0
		_main.rounds_to_win = 1000
	if not buying:
		_main.freeze_time = 0.0
		_main.buy_time = 0.0
	_player = _main.get_node("Player")
	_bot = null
	_hud = _main.get_node("HUD")
	_shop = _main.get_node("BuyMenu")
	_menu = _main.get_node("Menu")
	if practice:
		_main.get_node("Map").free()
		var room: Node = load("res://scenes/maps/practice_room.tscn").instantiate()
		room.name = "Map"
		_main.add_child(room)
		_player.transform = Transform3D(Basis(), Vector3(0.0, 0.0, 3.5))
		_target = room.get_node("Target")
		_target.hit.connect(_main._on_character_hit)
		_target.knocked_down.connect(_main._on_character_knocked_down.bind(_target))
	root.add_child(_main)
	await _seconds(0.5)


func _close_game() -> void:
	# Let the last sounds stop before closing, or Godot warns about them.
	_main.queue_free()
	await process_frame
	OS.delay_msec(100)
	await process_frame


func _check_start_click() -> void:
	var shots := func() -> int: return _pistol.magazine_size - _pistol.ammo
	await _click()
	_expect(not _player.playing and shots.call() == 0, "game waits until a team is picked")
	await _pick_team(Team.BLUE)
	_expect(_player.playing and shots.call() == 0, "picking a team starts the game without firing")
	_aim_at(Vector3(-5.0, 2.5, -9.0))
	await _seconds(0.6)
	await _click()
	_expect(shots.call() == 1, "next click fires one shot")
	_pistol.shoot()
	_expect(shots.call() == 1, "fire rate limits how fast shots go off")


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
	for i in 3:
		await _shoot_at(_target.global_position + BODY)
	_expect(not _target.is_down and _target.health == 19, "three body shots leave the target standing")
	await _shoot_at(_target.global_position + BODY)
	_expect(_target.is_down, "the fourth body shot knocks it down")
	_expect(_kills_on_screen() == 1, "the kill is counted")
	await _seconds(2.0)
	_expect(_target.is_down, "target is still down after 2 seconds")
	await _seconds(1.5)
	_expect(not _target.is_down and _target.health == _target.max_health,
			"target is back up with full health after 3 seconds")


func _check_headshot() -> void:
	await _shoot_at(_target.global_position + HEAD)
	_expect(not _target.is_down and _target.health == 40, "a headshot hurts more")
	await _shoot_at(_target.global_position + HEAD)
	_expect(_target.is_down, "and a second one knocks it down")
	_expect(_kills_on_screen() == 2, "the second kill is counted")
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
	var time := 0.0
	for i in 60:
		await physics_frame
		highest = maxf(highest, _player.global_position.y)
		time += 1.0 / 60.0 if _player.global_position.y > 0.001 else 0.0
	Input.action_release("jump")
	await _seconds(0.5)
	_expect(absf(highest - 1.07) < 0.03 and absf(time - 0.7) < 0.04 and _player.is_on_floor(),
			"player jumps %.2f m high and lands after %.2f s" % [highest, time])


func _check_crouch() -> void:
	var camera: Camera3D = _player.get_node("Head/Camera")
	_put_player(Vector3(1.0, 0.0, 6.0))
	_player.rotation.y = 0.0
	await _seconds(0.3)
	var standing := camera.global_position.y
	_press_key(KEY_CTRL, true)
	await _seconds(0.6)
	_expect(_player.crouching and absf(standing - camera.global_position.y - 0.6) < 0.02,
			"Ctrl crouches, one and a half heads lower (eyes from %.2f to %.2f m)" % [standing, camera.global_position.y])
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
	_expect(not _player.playing and _menu.visible, "Esc opens the menu")


func _check_weapon_damage() -> void:
	# It would get up again in the middle of a count.
	_target.reset_time = 0.0
	for row in WEAPON_TABLE:
		_player.carry(row[0])
		var shots: Array[int] = []
		for part: Vector3 in [BODY, HEAD]:
			_target.revive()
			await _seconds(0.1)
			shots.append(0)
			while not _target.is_down and shots[-1] < 9:
				await _shoot_at(_target.global_position + part)
				shots[-1] += 1
		_expect(shots == [row[2], row[3]], "%s kills with %d body shots or %d headshots" % [row[1], shots[0], shots[1]])
	_target.revive()


## Clicks faster than any weapon can follow.
func _check_fire_rates() -> void:
	_aim_at(Vector3(-5.0, 2.5, -9.0))
	for row in WEAPON_TABLE:
		_player.carry(row[0])
		await _seconds(0.6)
		var shots := 0
		for i in 90:
			await physics_frame
			shots += int(_pistol.shoot())
		var expected: float = row[4] / 60.0 * 1.5
		_expect(absf(shots - expected) <= 1.0, "%s fires at most %d shots in 1.5 seconds" % [row[1], shots])


func _check_holding_the_button() -> void:
	for row in WEAPON_TABLE:
		_player.carry(row[0])
		await _seconds(0.6)
		var full := _pistol.ammo
		await _hold_shoot(true)
		await _seconds(1.0)
		await _hold_shoot(false)
		var shots := full - _pistol.ammo
		if row[5]:
			_expect(absf(shots - row[4] / 60.0) <= 2.0, "%s keeps firing while the button is held (%d shots)" % [row[1], shots])
		else:
			_expect(shots == 1, "%s fires once per click" % row[1])
		await _seconds(0.5)
		_expect(full - _pistol.ammo == shots, "and stops when it is let go")
	# The AK-47, all the way.
	await _hold_shoot(true)
	await _seconds(4.0)
	_expect(_pistol.ammo == 0 and _hud.get_node("%ReloadHint").visible, "it stops when it is empty")
	await _hold_shoot(false)
	_player.carry(Weapons.AK_47)
	await _seconds(0.6)
	await _hold_shoot(true)
	await _tap_escape()
	var ammo := _pistol.ammo
	await _seconds(0.5)
	_expect(ammo < 30 and _pistol.ammo == ammo, "it stops when the menu opens")
	await _tap_escape()
	await _seconds(0.3)
	_expect(_player.playing and _pistol.ammo == ammo, "and doesn't start again by itself")
	await _hold_shoot(false)


func _check_weapon_kick() -> void:
	# The same shake every time, so the check can't be lucky or unlucky.
	seed(7)
	var rise := {}
	var shake := {}
	for row in WEAPON_TABLE:
		_player.carry(row[0])
		_player.look_pitch = 0.0
		await _seconds(0.6)
		var highest := 0.0
		var farthest := 0.0
		if row[5]:
			await _hold_shoot(true)
		else:
			_pistol.shoot()
		for i in 60:
			await physics_frame
			var view := (_player.get_node("Head") as Node3D).rotation
			highest = maxf(highest, rad_to_deg(view.x))
			farthest = maxf(farthest, rad_to_deg(absf(view.y)))
		await _hold_shoot(false)
		rise[row[0]] = highest
		shake[row[0]] = farthest
		await _seconds(1.5)
		_expect((_player.get_node("Head") as Node3D).rotation.length() < 0.002, "%s kicks the view up %.1f degrees, and it settles again" % [row[1], highest])
	_expect(rise[Weapons.AK_47] > rise[Weapons.M4] and shake[Weapons.AK_47] > shake[Weapons.M4] * 2.0,
			"the M4 is much steadier than the AK-47")
	_expect(rise[Weapons.DEAGLE] > rise[Weapons.GLOCK] * 2.0, "the Deagle kicks much harder than the Glock")


func _check_weapon_reloads() -> void:
	for row in WEAPON_TABLE:
		_player.carry(row[0])
		await _seconds(0.6)
		var rest := _pistol.position
		var hand: Node3D = _pistol.support_hand
		var hand_rest := hand.position if hand else Vector3.ZERO
		_pistol.shoot()
		await _seconds(0.5)
		await _press_reload()
		await _seconds(_pistol.reload_time * 0.5)
		var blocked := _pistol.reloading and not _pistol.shoot() and _pistol.loading_hand.visible and (hand == null or not hand.visible)
		await _seconds(_pistol.reload_time * 0.5 + 0.1)
		_expect(blocked and not _pistol.reloading and _hud_ammo() == str(_pistol.magazine_size) and _pistol.position.is_equal_approx(rest)
				and not _pistol.loading_hand.visible and (hand == null or (hand.visible and hand.position.is_equal_approx(hand_rest))),
				"%s reloads %d shots, with both hands back in place" % [row[1], _pistol.magazine_size])


func _check_switching_weapons() -> void:
	for i in 5:
		_player.carry(i)
		await _seconds(0.1)
		_expect(_pistol.title == WEAPON_TABLE[i][1] and _pistol.visible and _hud_ammo() == str(_pistol.magazine_size)
				and _glove_color() == Team.COLORS[Team.BLUE], "the %s shows, in the team's gloves" % _pistol.title)
		var gun: Node3D = _player.get_node("Body")._gun
		var hands := ["Right", "Left"].all(func(side: String) -> bool:
			return (gun.get_node(side + "Hand") as Node3D).global_position.is_equal_approx(_arm_part("Hand" + side).global_position))
		_expect(gun.scene_file_path == (Weapons.SEEN_BY_OTHERS[i] as PackedScene).resource_path and hands, "others see it in both hands")
		_expect(gun.find_children("*", "MeshInstance3D").all(func(part: MeshInstance3D) -> bool:
				return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY), "but the player only sees its shadow")
	_expect(_player.get_node("Head/Camera").get_children().filter(func(part: Node) -> bool: return part is Gun).size() == 2,
			"there is only one rifle and one pistol at a time")
	await _seconds(0.6)
	_pistol.shoot()
	await _press_reload()
	_player.carry(Weapons.M4)
	await _seconds(0.1)
	_expect(not _pistol.reloading and not _hud.get_node("%ReloadHint").visible and _hud_ammo() == "30", "switching ends a reload")
	_player.take_hit(100, false)
	_expect(not _pistol.visible, "a dead player holds nothing")
	await _seconds(_main.round_pause + 0.2)
	_expect(_pistol.title == "Glock" and _pistol.visible, "and is back to the Glock in the next round")
	_player.carry(Weapons.M4)
	await _tap_escape()
	await _pick_team(Team.ORANGE)
	_expect(_pistol.title == "Glock" and _glove_color() == Team.COLORS[Team.ORANGE], "a new match starts with the Glock")


func _check_weapon_keys() -> void:
	_expect(_weapon_list() == ["2  Glock", "3  Knife"] and _in_hand() == "2  Glock", "everyone starts with a Glock and a knife")
	await _tap(KEY_1)
	_expect(_in_hand() == "2  Glock" and _pistol.visible, "1 does nothing without a rifle")
	await _tap(KEY_3)
	var knife := _player.weapon
	_expect(knife is Knife and knife.visible and _in_hand() == "3  Knife" and _shown_weapons() == [knife], "3 takes the knife")
	_expect(knife.gloves.all(func(part: MeshInstance3D) -> bool:
			return (part.material_override as StandardMaterial3D).albedo_color == Team.COLORS[Team.BLUE]), "in the team's gloves")
	_expect(not (_hud.get_node("%Ammo") as Control).is_visible_in_tree() and not _hud.get_node("%ReloadHint").visible, "the knife has no ammo to show")
	await _press_reload()
	_expect(knife.position.is_equal_approx(knife._rest_position) or knife._move_tween.is_running(), "and R does nothing")
	var held: Node3D = _player.get_node("Body")._gun
	_expect(held.scene_file_path == "res://scenes/weapons/knife_held.tscn" and ["Right", "Left"].all(func(side: String) -> bool:
			return (held.get_node(side + "Hand") as Node3D).global_position.is_equal_approx(_arm_part("Hand" + side).global_position)),
			"others see it in the right hand")
	_expect(held.find_children("*", "MeshInstance3D", true, false).all(func(part: MeshInstance3D) -> bool:
			return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY), "but the player only sees its shadow")
	await _tap(KEY_2)
	_expect(_in_hand() == "2  Glock" and _shown_weapons() == [_pistol] and (_hud.get_node("%Ammo") as Control).is_visible_in_tree(), "2 takes the pistol")
	_player.carry(Weapons.M4)
	await _seconds(0.1)
	_expect(_weapon_list() == ["1  M4", "2  Glock", "3  Knife"] and _in_hand() == "1  M4" and _hud_ammo() == "30", "a rifle comes on top of the pistol")
	await _tap(KEY_2)
	await _tap(KEY_1)
	_expect(_in_hand() == "1  M4" and _shown_weapons() == [_pistol] and _pistol.title == "M4", "1 takes the rifle")
	_player.carry(Weapons.AK_47)
	_player.carry(Weapons.DEAGLE)
	await _seconds(0.1)
	_expect(_weapon_list() == ["1  AK-47", "2  Deagle", "3  Knife"] and _in_hand() == "2  Deagle", "a new rifle or pistol replaces the old one")


func _check_remembering_ammo() -> void:
	_player.carry(Weapons.GLOCK)
	_player.carry(Weapons.M4)
	_aim_at(Vector3(-5.0, 2.5, -9.0))
	await _seconds(0.6)
	await _hold_shoot(true)
	await _seconds(0.5)
	await _hold_shoot(false)
	var left := _pistol.ammo
	await _tap(KEY_2)
	_expect(_hud_ammo() == "15", "every gun has its own ammo")
	await _seconds(0.5)
	await _click()
	await _tap(KEY_1)
	_expect(left < 30 and _pistol.ammo == left and _hud_ammo() == str(left), "the rifle still has its %d shots" % left)
	await _tap(KEY_2)
	_expect(_hud_ammo() == "14", "and the pistol its 14")
	await _tap(KEY_1)
	await _press_reload()
	var hand := _pistol.support_hand.position
	await _seconds(_pistol.reload_time * 0.5)
	_expect(_pistol.reloading and _hud.get_node("%ReloadHint").visible, "in the middle of a reload")
	await _tap(KEY_3)
	_expect(not _hud.get_node("%ReloadHint").visible, "switching away")
	await _seconds(_player.weapons[Weapons.Slot.RIFLE].reload_time)
	await _tap(KEY_1)
	await _seconds(0.6)
	_expect(not _pistol.reloading and _pistol.ammo == left and not _pistol.loading_hand.visible and _pistol.support_hand.visible
			and _pistol.magazine.position.is_equal_approx(_pistol._magazine_rest) and _pistol.position.is_equal_approx(_pistol._rest_position)
			and _pistol.support_hand.position.is_equal_approx(_pistol._support_rest) and hand != null, "ends it, without new ammo")
	_expect(_pistol.shoot(), "and the rifle is ready to fire")


func _check_switching_time() -> void:
	for row: Array in [[KEY_1, "rifle"], [KEY_2, "pistol"]]:
		await _tap(KEY_3)
		_press_key(row[0], true)
		await process_frame
		await process_frame
		_press_key(row[0], false)
		var ammo := _pistol.ammo
		var time := 0.0
		while not _pistol.shoot() and time < 2.0:
			await physics_frame
			time += 1.0 / 60.0
		_expect(absf(time - 0.5) < 0.05 and _pistol.ammo == ammo - 1, "from the knife to the %s takes %.2f s" % [row[1], time])
	await _tap(KEY_1)
	await _hold_shoot(true)
	await _tap(KEY_2)
	await _tap(KEY_1)
	var left := _pistol.ammo
	await _seconds(1.0)
	_expect(_pistol.ammo == left, "a held button doesn't shoot with the next weapon")
	await _hold_shoot(false)


func _check_knife_damage() -> void:
	_target.reset_time = 0.0
	await _tap(KEY_3)
	for part: Array in [[BODY, "body"], [HEAD, "head"]]:
		var health: Array[int] = []
		_target.revive()
		_put_player(_target.global_position + Vector3(0.0, 0.0, 1.3))
		await _seconds(0.4)
		for i in 2:
			await _swing_at(_target.global_position + part[0])
			health.append(_target.health)
		_expect(health == [50, 0] and _target.is_down, "two swings at the %s kill" % part[1])
	_target.revive()
	var sound: AudioStreamPlayer3D = _target.get_node("BodyHitSound")
	sound.stop()
	await _swing_at(_target.global_position + BODY + Vector3(0.45, 0.0, 0.0))
	_expect(_target.health == 50 and sound.playing, "a swing also hits a little next to the crosshair")
	_put_player(_target.global_position + Vector3(0.0, 0.0, 2.4))
	await _seconds(0.3)
	await _swing_at(_target.global_position + BODY)
	_expect(_target.health == 50, "but not farther away than an arm's reach")
	_put_player(_target.global_position + Vector3(0.0, 0.0, 1.3))
	await _seconds(0.3)
	_aim_at(_target.global_position + Vector3(-9.0, 1.6, 1.3))
	await _swing()
	_expect(_target.health == 50, "or to the side")
	_expect(is_equal_approx(_player.weapon.aim_ray.target_position.length(), 100.0), "and the guns reach as far as before")
	_target.revive()
	var marks := _marks_on_everything()
	_put_player(Vector3(-5.0, 0.0, -8.3))
	await _seconds(0.3)
	_aim_at(Vector3(-5.0, 1.62, -20.0))
	var wall_sound: AudioStreamPlayer = _player.weapon.get_node("WallSound")
	await _swing()
	_expect(wall_sound.playing and _marks_on_everything() == marks, "a wall only makes a sound")


func _check_knife_swings() -> void:
	_put_player(Vector3(0.0, 0.0, 6.0))
	var knife: Knife = _player.weapon
	var rest := knife._rest_position
	await _seconds(0.6)
	var sound: AudioStreamPlayer = knife.get_node("SwingSound")
	var swings := 0
	var moved := 0.0
	sound.stop()
	await _hold_shoot(true)
	for i in 120:
		await physics_frame
		moved = maxf(moved, knife.position.distance_to(rest))
		if sound.playing:
			swings += 1
			sound.stop()
	await _hold_shoot(false)
	_expect(absi(swings - 4) <= 1 and moved > 0.1, "holding the button swings twice per second (%d in 2 s)" % swings)
	await _seconds(0.6)
	_expect(knife.position.is_equal_approx(rest) and knife.rotation.is_equal_approx(knife._rest_rotation), "and it ends where it began")
	await _seconds(0.5)
	_expect(knife.shoot() and not knife.shoot(), "clicking faster doesn't help")
	await _tap(KEY_2)
	await _tap(KEY_3)
	_expect(not knife.shoot(), "and neither does switching back and forth")
	await _seconds(0.6)


func _check_knife_speed() -> void:
	var speeds := {}
	for key: Key in [KEY_3, KEY_2, KEY_1]:
		await _tap(key)
		_put_player(Vector3(1.0, 0.0, 8.0))
		_player.rotation.y = 0.0
		Input.action_press("move_forward")
		await _seconds(0.5)
		speeds[key] = Vector2(_player.velocity.x, _player.velocity.z).length()
		Input.action_release("move_forward")
		await _seconds(0.4)
	_expect(absf(speeds[KEY_3] - 6.5) < 0.1 and absf(speeds[KEY_2] - 5.0) < 0.1 and absf(speeds[KEY_1] - 5.0) < 0.1,
			"running with the knife is 30%% faster (%.1f instead of %.1f m/s)" % [speeds[KEY_3], speeds[KEY_2]])


func _check_losing_weapons() -> void:
	_player.carry(Weapons.DEAGLE)
	_pistol.ammo = 0
	_pistol._tell_ammo()
	var showed: bool = _hud.get_node("%ReloadHint").visible
	_player.take_hit(100, false)
	_expect(showed and not _hud.get_node("%ReloadHint").visible, "the dead aren't told to reload")
	await _seconds(_main.round_pause + 0.2)
	_player.carry(Weapons.AK_47)
	await _tap(KEY_3)
	_player.take_hit(100, false)
	await _tap(KEY_1)
	_expect(_player.weapon is Knife and _shown_weapons().is_empty(), "the dead can't switch")
	await _seconds(_main.round_pause + 0.2)
	_expect(_weapon_list() == ["2  Glock", "3  Knife"] and _in_hand() == "2  Glock" and _shown_weapons() == [_pistol],
			"after dying, the player has a Glock and a knife again")
	_player.carry(Weapons.AK_47)
	await _tap_escape()
	await _pick_team(Team.ORANGE)
	await _seconds(0.1)
	_expect(_weapon_list() == ["2  Glock", "3  Knife"] and _in_hand() == "2  Glock", "and so does everyone in a new match")


## The lines of the list on the screen.
func _weapon_list() -> Array:
	return _hud.get_node("%Weapons").get_children().filter(func(line: Label) -> bool: return line.visible) \
			.map(func(line: Label) -> String: return line.text)


## The line that lights up.
func _in_hand() -> String:
	return " and ".join(_hud.get_node("%Weapons").get_children().filter(func(line: Label) -> bool:
		return line.visible and line.modulate == Color.WHITE).map(func(line: Label) -> String: return line.text))


func _shown_weapons() -> Array:
	return _player.weapons.values().filter(func(weapon: Weapon) -> bool: return weapon.visible)


func _swing_at(point: Vector3) -> void:
	_aim_at(point)
	await _swing()


func _swing() -> void:
	await _seconds(0.6)
	await _click()
	await _seconds(0.05)


func _marks_on_everything() -> int:
	return _main.find_children("BulletMark*", "", true, false).size()


func _arm_part(path: String) -> Node3D:
	return _player.get_node("Body/Sway/Figure/Pivot/Arms/" + path)


func _hold_shoot(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	await physics_frame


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
	_expect(_target.health == 40, "a target can be hit from behind the snow berm")
	_put_player(Vector3(-17.0, 0.0, 0.0))
	await _shoot_at(_target.global_position + HEAD)
	_expect(_target.health == 40, "but not through the palisade")


func _check_bot_start() -> void:
	await _pick_team(Team.BLUE)
	# It must not knock the player down in the middle of the other checks.
	_bot.damage = 0
	_expect(_is_at_base(_bot, "east_spawns"), "the bot starts in the east base")
	_expect(is_equal_approx(_bot.move_speed, _player.move_speed), "it is as fast as the player")


## Follows the bot for three minutes while it patrols.
func _check_patrol() -> void:
	_put_player(Vector3(-21.5, 0.0, 15.0))
	_bot.sight_range = 0.0
	var steps: AudioStreamPlayer3D = _bot.get_node("FootstepSound")
	var visited := {}
	var fastest := 0.0
	var walked := 0.0
	var idle := 0.0
	var longest_idle := 0.0
	var heard := 0
	var in_cover := 0
	var outside := 0
	var before := _bot.global_position
	for i in 60 * 180:
		await physics_frame
		var at := _bot.global_position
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
		if _bot.state == Bot.State.LOOKING and _bot.spot and at.distance_to(_bot.spot.global_position) < 1.0:
			visited[_bot.spot] = true
	_expect(visited.size() >= 8, "it patrols the map (%d of %d spots in 3 minutes, %d m)" % [
			visited.size(), get_nodes_in_group("patrol_spots").size(), walked])
	_expect(fastest <= _player.move_speed + 0.05, "it never runs faster than the player (%.1f m/s)" % fastest)
	_expect(longest_idle < _bot.longest_stop + 1.0, "it never gets stuck (longest stop %.1f s)" % longest_idle)
	_expect(outside == 0 and in_cover == 0, "it stays on the ground, inside the yard and out of the cover")
	_expect(absf(heard - walked / _bot.step_length) < 5.0, "its footsteps can be heard (%d)" % heard)


## Stands right in its way.
func _check_bot_blocked() -> void:
	var ahead := Vector3.ZERO
	while _bot.state != Bot.State.WALKING or _bot.velocity.length() < 4.9 or _is_in_cover(ahead):
		await physics_frame
		ahead = _bot.global_position + _bot.velocity.normalized()
	_put_player(ahead)
	var player_at := _player.global_position
	await _seconds(0.3)
	var gap := Vector2(_bot.global_position.x, _bot.global_position.z).distance_to(
			Vector2(_player.global_position.x, _player.global_position.z))
	_expect(gap > 0.6, "it can't walk through the player")
	_expect(_player.global_position.distance_to(player_at) < 0.1, "and doesn't push the player away")
	var from := _bot.global_position
	# Mostly within 2 seconds, but in a narrow spot it can take a few tries.
	var free := false
	for i in 60 * 15:
		await physics_frame
		free = _bot.global_position.distance_to(from) > 2.0
		if free:
			break
	_expect(free, "it finds another way when the player blocks it")


func _check_bot_down() -> void:
	var kills := _kills_on_screen()
	_player.carry(Weapons.DEAGLE)
	_bot.set_physics_process(false)
	_bot.global_position = Vector3(-5.5, 0.0, 0.0)
	_put_player(Vector3(-11.2, 0.0, 0.0))
	await _seconds(0.3)
	await _shoot_at(_bot.global_position + BODY)
	_bot.set_physics_process(true)
	_expect(_bot.state != Bot.State.DOWN, "one body shot doesn't stop it")
	_bot.set_physics_process(false)
	_bot.global_position = Vector3(-5.5, 0.0, 0.0)
	await _shoot_at(_bot.global_position + HEAD)
	_bot.set_physics_process(true)
	_expect(_bot.state == Bot.State.DOWN and _kills_on_screen() == kills + 1, "a headshot kills it and counts")
	_player.carry(Weapons.GLOCK)
	var fell_at := _bot.global_position
	await _seconds(_main.round_pause - 0.5)
	_expect(_bot.state == Bot.State.DOWN and _bot.global_position.distance_to(fell_at) < 0.1, "it stays where it fell")
	await _seconds(0.8)
	_expect(_bot.state != Bot.State.DOWN and _is_at_base(_bot, "east_spawns"), "in the next round it is back in its own base")
	await _seconds(4.0)
	_expect(_bot.global_position.x < 17.0 or _bot.velocity.length() > 1.0, "and goes on patrol again")
	_bot.sight_range = 25.0


## Puts the bot on the pond, or somewhere else, facing west. And the player where it's told.
func _face_off(player_at: Vector3, bot_at := Vector3(-5.5, 0.0, 0.0)) -> void:
	_bot.sight_range = 0.0
	_bot.global_position = bot_at
	_bot.velocity = Vector3.ZERO
	_bot.rotation.y = PI / 2.0
	_bot.spot = null
	_bot._look_around()
	_put_player(player_at)
	await physics_frame
	await physics_frame
	_bot.rotation.y = PI / 2.0
	_bot._look_around()
	_bot.sight_range = 25.0


func _check_bot_sight() -> void:
	await _face_off(Vector3(-12.0, 0.0, 2.0))
	await _seconds(0.6)
	var facing := -_bot.global_basis.z
	var to_player := (_player.global_position - _bot.global_position).normalized()
	_expect(_bot.state == Bot.State.WATCHING and facing.dot(to_player) > 0.99, "it sees a player in front of it and faces them")

	# Step out of sight, behind the palisade.
	var last_seen := _player.global_position
	_put_player(Vector3(-17.5, 0.0, 0.0))
	await _seconds(0.1)
	_expect(_bot.state == Bot.State.WALKING, "it can't see through the palisade")
	var closest := 99.0
	for i in 60 * 4:
		await physics_frame
		closest = minf(closest, _bot.global_position.distance_to(last_seen))
	_expect(closest < 1.0, "it goes to where it last saw the player")

	await _face_off(Vector3(0.0, 0.0, 8.0))
	await _seconds(0.5)
	_expect(_bot.state != Bot.State.WATCHING, "it doesn't see a player behind it")

	Input.action_press("crouch")
	await _seconds(0.6)
	# From across the pond.
	await _face_off(Vector3(-9.3, 0.0, 0.6), Vector3(-3.0, 0.0, 0.0))
	_expect(_bot._is_clear_to(_player.get_eyes()) and not _bot._is_clear_to(_player.get_chest()),
			"only the head of a crouching player sticks out above the snow berm")
	await _face_off(Vector3(-6.4, 0.0, 9.2), Vector3(-6.4, 0.0, 4.0))
	# Straight at the player.
	_bot.rotation.y = PI
	_bot._look_around()
	await _seconds(0.5)
	_expect(_bot.state != Bot.State.WATCHING and not _bot._is_clear_to(_player.get_eyes()), "it doesn't see a player crouching behind the low crate")
	Input.action_release("crouch")
	await _seconds(0.5)
	_expect(_bot.state == Bot.State.WATCHING, "but it does when the player stands up")


func _check_bot_hearing() -> void:
	# On the far side of the crates, out of its sight.
	var hidden := Vector3(-4.8, 0.0, 9.6)
	await _face_off(hidden)
	_player.rotation.y = 0.0
	_aim_at(Vector3(-4.8, 3.0, 15.0))
	_bot.shortest_stop = 9.0
	_bot.longest_stop = 9.0
	_bot._look_around()
	await _seconds(0.3)
	_expect(_bot.state == Bot.State.LOOKING, "it doesn't notice a quiet player behind cover")
	await _tap(KEY_3)
	await _seconds(0.5)
	var swung := _player.weapon.shoot()
	_expect(swung and _bot.state == Bot.State.LOOKING, "or a knife")
	await _tap(KEY_2)
	await _seconds(0.6)
	if _pistol.ammo == 0:
		_pistol.reload()
		await _seconds(2.0)
	_pistol.shoot()
	_expect(_bot.state == Bot.State.WALKING and _bot.spot == null, "it goes to look when it hears a shot")

	for crouched: bool in [true, false]:
		if crouched:
			Input.action_press("crouch")
			await _seconds(0.4)
		await _face_off(hidden, Vector3(-5.0, 0.0, 3.0))
		_player.rotation.y = -PI / 2.0
		Input.action_press("move_right")
		await _seconds(0.9)
		var noticed := _bot.state != Bot.State.LOOKING
		Input.action_release("move_right")
		Input.action_release("crouch")
		await _seconds(0.3)
		if crouched:
			_expect(not noticed, "it doesn't hear a crouching player")
		else:
			_expect(noticed, "it hears nearby footsteps")


func _check_bot_shoots() -> void:
	var hits := [0]
	var count := func(_direction: float) -> void: hits[0] += 1
	_player.hurt.connect(count)
	_bot.damage = 1
	_player.max_health = 500
	_player.health = 500
	# 12 m apart in the open north lane.
	await _face_off(Vector3(0.0, 0.0, -14.0), Vector3(12.0, 0.0, -14.4))
	await _seconds(_bot.reaction_time - 0.1)
	_expect(_bot.state == Bot.State.WATCHING and hits[0] == 0, "it needs a moment before the first shot")
	await _seconds(30.0)
	_expect(hits[0] > 4 and hits[0] < 32, "it hits a player who stands still some of the time (%d times in 30 s)" % hits[0])
	_expect(_player.health == 500 - hits[0], "every hit costs health")

	_player.playing = false
	hits[0] = 0
	await _seconds(3.0)
	_expect(hits[0] == 0 and _bot.state != Bot.State.WATCHING, "it leaves the player alone while the game is paused")
	_player.playing = true

	Input.action_press("crouch")
	await _face_off(Vector3(-9.3, 0.0, 0.6), Vector3(-3.0, 0.0, 0.0))
	hits[0] = 0
	_bot.set_physics_process(false)
	await physics_frame
	for i in 60:
		_bot._shoot((_player.get_chest() - _bot.global_position - Bot.EYES).normalized())
	_expect(hits[0] == 0, "its shots don't go through the snow berm")
	_bot.set_physics_process(true)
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
	_expect(_area_at(0.3) == "BodyArea" and _area_at(1.0) == "HeadArea" and _area_at(1.3) == "",
			"crouching makes the player a smaller target")
	Input.action_release("crouch")
	await _seconds(0.5)


func _area_at(height: float) -> String:
	var at := _player.global_position + Vector3.UP * height
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.RIGHT * 2.0, at, SHOT_LAYERS)
	ray.collide_with_areas = true
	var result := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	return (result.collider as Node).name if result else ""


func _check_body_pose() -> void:
	# Also the parts of the weapon, which is added later.
	var parts := _player.get_node("Body").find_children("*", "MeshInstance3D", true, false)
	_expect(parts.size() >= 10 and parts.all(func(part: MeshInstance3D) -> bool:
			return part.is_visible_in_tree() and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY),
			"the player has a body, but only sees its shadow")
	_expect((_body_part("Body").material_override as StandardMaterial3D).albedo_color == Team.COLORS[Team.BLUE], "in the team's color")
	_expect(_body_matches_hit_areas(), "others can hit exactly what they see")
	var standing := _body_part("Head/Face").global_position.y
	Input.action_press("crouch")
	await _seconds(0.7)
	_expect(absf(standing - _body_part("Head/Face").global_position.y - 0.6) < 0.02 and _body_matches_hit_areas(), "also while crouching, when the body is lower")
	Input.action_release("crouch")
	await _seconds(0.7)
	_expect(absf(_body_part("Head/Face").global_position.y - standing) < 0.02, "and it stands up again")
	for pitch: float in [0.6, -0.6, 0.0]:
		_player.look_pitch = pitch
		await _seconds(0.2)
		var looking := -(_player.get_node("Head/Camera") as Node3D).global_basis.z
		var pointing := (_player.get_node("Body/Sway/Figure/Pivot/Arms") as Node3D).global_basis.z
		_expect(looking.angle_to(pointing) < 0.03, "the gun points where the player looks (%s)" % ["up" if pitch > 0.0 else "down" if pitch < 0.0 else "ahead"])


func _check_body_moves() -> void:
	var sway: Node3D = _player.get_node("Body/Sway")
	var home := _player.global_position
	var matches := true
	for key: Array in [[KEY_W, "forward"], [KEY_D, "to the right"]]:
		_player.global_position = home
		await _seconds(0.3)
		_press_key(key[0], true)
		for i in 24:
			await physics_frame
			matches = matches and _body_matches_hit_areas()
		var lean := sway.basis.y
		_press_key(key[0], false)
		_expect(-lean.z > 0.03 if key[0] == KEY_W else lean.x > 0.02, "the body leans %s when walking that way" % key[1])
	await _seconds(0.8)
	_expect(matches, "and can still be hit exactly where it is seen")
	_expect(sway.basis.y.angle_to(Vector3.UP) < 0.01 and sway.position.length() < 0.01, "standing still, it is upright")
	_player.global_position = home


func _check_body_falls() -> void:
	var pivot: Node3D = _player.get_node("Body/Sway/Figure/Pivot")
	_player.take_hit(100, true)
	await _seconds(0.7)
	_expect(absf(pivot.global_basis.y.y) < 0.05, "a dead player's body lies on the ground")
	await _seconds(_main.round_pause)
	_expect(pivot.global_basis.y.y > 0.99 and _body_matches_hit_areas() and _area_at(1.62) == "HeadArea", "and stands in the next round")


func _body_part(path: String) -> MeshInstance3D:
	return _player.get_node("Body/Sway/Figure/Pivot/" + path)


## Whether the shapes that stop shots sit where the body and head are drawn, in the same size.
func _body_matches_hit_areas() -> bool:
	var body := _body_part("Body")
	var head := _body_part("Head/Face")
	var body_shape: CollisionShape3D = _player.get_node("Body/Sway/Figure/Pivot/BodyArea/Shape")
	var head_shape: CollisionShape3D = _player.get_node("Body/Sway/Figure/Pivot/Head/HeadArea/Shape")
	return body.global_transform.is_equal_approx(body_shape.global_transform) \
			and head.global_position.is_equal_approx(head_shape.global_position) \
			and is_equal_approx((body.mesh as CapsuleMesh).height, (body_shape.shape as CapsuleShape3D).height) \
			and is_equal_approx((body.mesh as CapsuleMesh).radius, (body_shape.shape as CapsuleShape3D).radius) \
			and absf((head.mesh as SphereMesh).radius - (head_shape.shape as SphereShape3D).radius) < 0.02


func _check_knocked_down() -> void:
	var down_screen: Control = _hud.get_node("%DownScreen")
	_pistol.shoot()
	await _seconds(0.3)
	_pistol.reload()
	await _seconds(0.3)
	_player.take_hit(100, true)
	_expect(_player.is_down and _player.health == 0 and down_screen.visible, "a headshot kills the player")
	_expect(not (_hud.get_node("%HurtFrom") as Control).visible, "the arrow doesn't cover the text")
	await _seconds(0.5)
	var at := _player.global_position
	var ammo := _pistol.ammo
	Input.action_press("move_forward")
	await _click()
	await _seconds(0.5)
	Input.action_release("move_forward")
	_expect(_player.global_position.distance_to(at) < 0.1 and _pistol.ammo == ammo and _area_at(0.3) == "",
			"a dead player can't move, shoot or be hit")
	await _seconds(_main.round_pause - 0.6)
	var home := get_nodes_in_group("west_spawns").any(func(spot: Node3D) -> bool:
		return spot.global_position.distance_to(_player.global_position) < 0.2)
	_expect(not _player.is_down and home and not down_screen.visible, "in the next round the player is back in the west base")
	_expect(_player.health == 100 and _pistol.ammo == _pistol.magazine_size and not _pistol.reloading and _pistol.visible,
			"with full health and a full magazine")
	at = _player.global_position
	Input.action_press("move_right")
	await _seconds(0.5)
	Input.action_release("move_right")
	_expect(_player.global_position.distance_to(at) > 1.0 and _pistol.shoot(), "and can move and shoot again")
	_expect(_area_at(0.3) == "BodyArea", "and can be hit again")


func _check_first_menu() -> void:
	_expect(_menu.visible and _shows("MainPage") and _shows("NewGameButton") and _shows("QuitButton"), "the game opens on the menu")
	_expect(not _shows("ResumeButton"), "without Resume, because there is nothing to go back to")
	_expect(not (_hud.get_node("%Health") as Control).is_visible_in_tree() and not _pistol.visible
			and get_nodes_in_group("bots").is_empty(), "with no health, pistol or bots yet")
	await _tap_escape()
	_expect(_shows("MainPage") and not _player.playing, "Esc does nothing there")
	await _click_button("NewGameButton")
	_expect(_shows("TeamPage") and not _shows("MainPage") and not _shows("Question"), "New game goes straight to the teams")
	await _click_button("BackButton")
	_expect(_shows("MainPage") and not _shows("TeamPage"), "Back returns to the menu")
	await _click_button("NewGameButton")
	await _tap_escape()
	_expect(_shows("MainPage") and not _shows("TeamPage"), "and so does Esc")


func _check_team_choice() -> void:
	await _pick_team(Team.ORANGE)
	_expect(_player.team == Team.ORANGE and not _menu.visible and (_hud.get_node("%Health") as Control).is_visible_in_tree(),
			"clicking Team Orange joins it")
	_expect(_is_at_base(_player, "east_spawns"), "Orange starts in the east base")
	_expect(_pistol.visible and _glove_color() == Team.COLORS[Team.ORANGE], "with orange gloves")
	_expect(_bot.team == Team.BLUE and _is_at_base(_bot, "west_spawns") and _bot_color() == Team.COLORS[Team.BLUE],
			"the other team is blue and starts in the west base")


func _check_menu_while_playing() -> void:
	var at := _player.global_position
	var ammo := _pistol.ammo
	await _tap_escape()
	_expect(not _player.playing and _shows("MainPage") and _shows("ResumeButton") and _shows("NewGameButton") and _shows("QuitButton"),
			"Esc opens the menu, now with Resume")
	await _click()
	_expect(not _player.playing and _menu.visible, "a click next to the buttons does nothing")
	_press_key(KEY_TAB, true)
	await _seconds(0.1)
	_expect(not (_hud.get_node("%ScoreTable") as Control).visible, "and neither does Tab")
	_press_key(KEY_TAB, false)
	await _tap_escape()
	_expect(_player.playing and not _menu.visible, "Esc again resumes")
	await _tap_escape()
	await _click_button("ResumeButton")
	_expect(_player.playing and not _menu.visible, "and so does Resume")
	_expect(_player.team == Team.ORANGE and _pistol.ammo == ammo and _player.global_position.distance_to(at) < 0.1,
			"where the player was, without firing")


func _check_questions() -> void:
	var quits := [0]
	_menu.quit_picked.disconnect(_main._on_menu_quit_picked)
	_menu.quit_picked.connect(func() -> void: quits[0] += 1)
	var bot := _bot
	await _tap_escape()
	await _click_button("NewGameButton")
	_expect(_shows("Question") and not _shows("TeamPage") and not _shows("MainPage"), "New game asks first during a match")
	await _click_button("NoButton")
	_expect(not _shows("Question") and _shows("MainPage") and is_instance_valid(bot), "No goes back to the menu and keeps the match")
	await _click_button("NewGameButton")
	await _click_button("YesButton")
	_expect(_shows("TeamPage") and not _shows("Question"), "Yes goes to the teams")
	await _tap_escape()
	_expect(_shows("ResumeButton") and is_instance_valid(bot), "where there is still a way back to the match")
	await _click_button("QuitButton")
	_expect(_shows("Question") and quits[0] == 0, "Quit game asks too")
	await _tap_escape()
	_expect(not _shows("Question") and _shows("MainPage") and quits[0] == 0, "Esc means No")
	await _click_button("QuitButton")
	await _click_button("YesButton")
	_expect(quits[0] == 1, "and Yes quits")
	_menu.quit_picked.connect(_main._on_menu_quit_picked)
	await _click_button("ResumeButton")


func _check_settings_page() -> void:
	_expect(_shows("SettingsButton"), "the menu has Settings")
	await _click_button("SettingsButton")
	_expect(_shows("SettingsPage") and not _shows("MainPage"), "which opens the settings")
	_expect(_menu_text("SoundNumber") == "100" and _menu_text("SensitivityNumber") == "5" and _full_screen_choice() == "No",
			"starting with sound 100, sensitivity 5 and no full screen")
	_expect(not FileAccess.file_exists(Settings.path), "and nothing is saved before something changes")
	await _click_button("SettingsBackButton")
	_expect(_shows("MainPage") and not _shows("SettingsPage"), "Back returns to the menu")
	await _click_button("SettingsButton")
	await _tap_escape()
	_expect(_shows("MainPage") and not _shows("SettingsPage"), "and so does Esc")
	await _pick_team(Team.BLUE)
	await _tap_escape()
	await _click_button("SettingsButton")
	_expect(_shows("SettingsPage"), "the settings open during a match too")


func _check_sound_setting() -> void:
	var test_sound: AudioStreamPlayer = _menu.get_node("%SettingsPage/TestSound")
	_expect(is_equal_approx(AudioServer.get_bus_volume_linear(0), 1.0) and not test_sound.playing, "the sound starts at its normal level")
	await _click_slider("SoundSlider", 0.5)
	_expect(Settings.sound == 50 and _menu_text("SoundNumber") == "50", "the middle of the slider is 50")
	_expect(is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.25) and test_sound.playing, "which is quieter, and plays a sound to hear it")
	await _click_slider("SoundSlider", 0.0)
	_expect(Settings.sound == 0 and AudioServer.is_bus_mute(0), "0 is silent")
	await _click_slider("SoundSlider", 1.0)
	_expect(Settings.sound == 100 and not AudioServer.is_bus_mute(0) and is_equal_approx(AudioServer.get_bus_volume_linear(0), 1.0),
			"and 100 is the normal level again")
	await _click_slider("SoundSlider", 0.3)


func _check_sensitivity_setting() -> void:
	var numbers: Array[int] = []
	for i in 10:
		await _click_slider("SensitivitySlider", i / 9.0)
		numbers.append(_menu_text("SensitivityNumber").to_int())
	_expect(numbers == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "the sensitivity goes from 1 to 10")
	await _click_slider("SensitivitySlider", 0.4)
	_expect(_menu_text("SensitivityNumber") in ["4", "5"] and is_equal_approx(fmod(_slider("SensitivitySlider").value, 1.0), 0.0),
			"in whole steps")
	var turns: Array[float] = []
	for step: int in [1, 5, 10]:
		await _click_slider("SensitivitySlider", (step - 1) / 9.0)
		await _click_button("SettingsBackButton")
		await _click_button("ResumeButton")
		turns.append(await _turn_by_mouse(100.0))
		await _tap_escape()
		await _click_button("SettingsButton")
	_expect(is_equal_approx(turns[1], 0.098), "5 is the normal speed")
	_expect(is_equal_approx(turns[0], turns[1] / 5.0) and is_equal_approx(turns[2], turns[1] * 2.0), "1 is five times slower, and 10 twice as fast")
	await _click_slider("SensitivitySlider", 6.0 / 9.0)


func _check_full_screen_setting() -> void:
	await _click_button("FullScreenYes")
	_expect(Settings.full_screen and _full_screen_choice() == "Yes", "full screen can be switched on")
	await _click_button("FullScreenYes")
	_expect(Settings.full_screen and _full_screen_choice() == "Yes", "clicking Yes again keeps it on")
	await _click_button("FullScreenNo")
	_expect(not Settings.full_screen and _full_screen_choice() == "No", "No switches it off")
	await _click_button("FullScreenYes")


## The checks before this left sound 30, sensitivity 7 and full screen on.
func _check_settings_are_remembered() -> void:
	# As if the game had just been started.
	Settings.sound = 100
	Settings.sensitivity = 5
	Settings.full_screen = false
	AudioServer.set_bus_volume_linear(0, 1.0)
	await _open_game(false)
	_expect(is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.09), "the next start has the chosen sound level right away")
	await _click_button("SettingsButton")
	_expect(_menu_text("SoundNumber") == "30" and _slider("SoundSlider").value == 30.0
			and _menu_text("SensitivityNumber") == "7" and _slider("SensitivitySlider").value == 7.0
			and _full_screen_choice() == "Yes", "and remembers all three choices")
	await _close_game()

	var file := FileAccess.open(Settings.path, FileAccess.WRITE)
	file.store_string("[settings]\nsound=900\nsensitivity=-3\n")
	file.close()
	await _open_game(false)
	_expect(Settings.sound == 100 and Settings.sensitivity == 1 and not Settings.full_screen, "numbers that make no sense are corrected")
	await _close_game()
	_forget_settings()


func _check_name_question() -> void:
	await _click_button("NewGameButton")
	_expect(_shows("NamePage") and not _shows("TeamPage"), "the first New game asks for a name")
	await _tap_escape()
	_expect(_shows("MainPage") and not _shows("NamePage"), "one Esc goes back")
	await _click_button("NewGameButton")
	await _click_button("NameBackButton")
	_expect(_shows("MainPage"), "and so does Back")
	await _click_button("NewGameButton")
	_expect(_shows("NamePage"), "without an answer, it asks again")
	# With the letters that also walk, and a space at the end.
	await _type("Wasda Drew ")
	_expect((_menu.get_node("%NameField") as LineEdit).text == "Wasda Drew ", "typing works right away, without clicking the field")
	await _tap_enter()
	_expect(_shows("TeamPage") and Settings.player_name == "Wasda Drew", "Enter goes on to the teams")
	await _click_button("BlueButton")
	await _seconds(0.1)


func _check_name_in_table() -> void:
	_player.playing = false
	var names := _table().map(func(row: Array) -> String: return row[0])
	_expect(names.slice(1, 6) == ["Player 1", "Player 2", "Player 3", "Player 4", "Player 5"]
			and names.slice(7) == ["Wasda Drew", "Player 2", "Player 3", "Player 4", "Player 5"], "the table shows the name instead of Player 1")
	_player.playing = true
	await _tap_escape()
	await _click_button("NewGameButton")
	await _click_button("YesButton")
	_expect(_shows("TeamPage") and not _shows("NamePage"), "the next New game doesn't ask for a name")
	await _click_button("OrangeButton")
	await _seconds(0.1)
	_expect(_table()[1][0] == "Wasda Drew" and _table()[7][0] == "Player 1", "and keeps the name on the other team")


func _check_name_setting() -> void:
	await _tap_escape()
	await _click_button("SettingsButton")
	var field: LineEdit = _menu.get_node("%NameSetting")
	_expect(field.text == "Wasda Drew", "Settings has the name too")
	await _click(root.get_final_transform() * field.get_global_rect().get_center())
	field.select_all()
	await _type("Maria")
	_expect(_table()[1][0] == "Maria" and Settings.player_name == "Maria", "changing it there changes the table at once")
	field.select_all()
	await _type("WWWWWWWWWWWWWWWWWWWW")
	_expect(Settings.player_name.length() == 16 and _table()[1][0].length() == 16, "a name has 16 letters at most")
	_press_key(KEY_TAB, true)
	_press_key(KEY_TAB, false)
	await _tap_escape()
	_expect(_shows("MainPage"), "one Esc leaves the settings, also while typing")
	await _tap_escape()
	var at := _player.global_position
	await _check_table_columns()
	_press_key(KEY_S, true)
	await _seconds(0.4)
	_press_key(KEY_S, false)
	_expect(_player.playing and _player.global_position.distance_to(at) > 0.5 and Settings.player_name == "WWWWWWWWWWWWWWWW",
			"back in the game, the keys walk again")


func _check_table_columns() -> void:
	_press_key(KEY_TAB, true)
	await _seconds(0.2)
	var lefts := {}
	for row: Node in _table_rows():
		lefts[roundi((row.get_child(0).get_child(2) as Control).global_position.x)] = true
	var name_cell: Label = _table_rows()[1].get_child(0).get_child(0)
	var font := name_cell.get_theme_font("font")
	var width := font.get_string_size(name_cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_cell.get_theme_font_size("font_size")).x
	_expect(lefts.size() == 1 and width <= name_cell.size.x, "the widest name fits, and the columns stay straight")
	_press_key(KEY_TAB, false)
	await _seconds(0.1)


## As if the game had just been started.
func _check_name_is_remembered() -> void:
	Settings.player_name = ""
	Settings.has_answered_name = false
	await _open_game(false, 1)
	await _click_button("NewGameButton")
	_expect(_shows("TeamPage") and Settings.player_name == "WWWWWWWWWWWWWWWW", "the next start remembers the name and doesn't ask")
	await _close_game()


func _check_without_name() -> void:
	_forget_settings()
	await _open_game(false, 1)
	await _click_button("NewGameButton")
	await _click_button("NameContinueButton")
	_expect(_shows("TeamPage"), "a name isn't needed")
	await _click_button("BlueButton")
	await _seconds(0.1)
	_expect(_table()[3][0] == "Player 1" and _main.scores[_player].name == "Player 1", "without one, the player is Player 1")
	await _close_game()
	Settings.has_answered_name = false
	await _open_game(false, 1)
	await _click_button("NewGameButton")
	_expect(_shows("TeamPage"), "and isn't asked again either")
	await _close_game()
	_forget_settings()


## Back to a computer where the game was never played.
func _forget_settings() -> void:
	DirAccess.remove_absolute(Settings.path)


func _type(text: String) -> void:
	for letter in text:
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = OS.find_keycode_from_string(letter.to_upper()) if letter != " " else KEY_SPACE
			event.physical_keycode = event.keycode
			event.unicode = letter.unicode_at(0)
			event.pressed = pressed
			Input.parse_input_event(event)
		await process_frame
	await _seconds(0.1)


func _tap_enter() -> void:
	_press_key(KEY_ENTER, true)
	_press_key(KEY_ENTER, false)
	await _seconds(0.1)


func _menu_text(label_name: String) -> String:
	return (_menu.get_node("%" + label_name) as Label).text


func _slider(slider_name: String) -> Slider:
	return _menu.get_node("%" + slider_name)


## Clicks a slider: 0 is its left end, 1 its right end.
func _click_slider(slider_name: String, share: float) -> void:
	var slider := _slider(slider_name)
	var area := slider.get_global_rect()
	var knob := slider.get_theme_icon("grabber").get_size().x
	await _click(root.get_final_transform() * Vector2(area.position.x + knob / 2.0 + share * (area.size.x - knob), area.get_center().y))


## "Yes", "No", or something else when both or neither are lit.
func _full_screen_choice() -> String:
	var lit := ""
	for button_name: String in ["FullScreenYes", "FullScreenNo"]:
		var button: Button = _menu.get_node("%" + button_name)
		lit += button.text if button.button_pressed else ""
	return lit


## Moves the mouse to the right, and returns how far the view turned.
func _turn_by_mouse(pixels: float) -> float:
	_player.rotation.y = 0.0
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(pixels, 0.0)
	motion.screen_relative = motion.relative
	Input.parse_input_event(motion)
	await _seconds(0.1)
	return -_player.rotation.y


func _check_teammates() -> void:
	var figure: Target = _bot.get_node("Sway/Figure")
	var marks := [0]
	var count := func(_is_head: bool, _shooter: Node3D) -> void: marks[0] += 1
	_bot.hit.connect(count)
	for teammates: bool in [true, false]:
		_bot.join(Team.ORANGE if teammates else Team.BLUE)
		_bot.shortest_stop = 20.0
		_bot.longest_stop = 20.0
		await _face_off(Vector3(-12.0, 0.0, 0.0))
		_player.health = 100
		await _seconds(0.4)
		_expect((_bot.state == Bot.State.WATCHING) != teammates,
				"a bot ignores its teammates" if teammates else "but goes after the other team")
		_bot.set_physics_process(false)
		_bot._shoot((_player.get_chest() - _bot.global_position - Bot.EYES).normalized())
		_expect(_player.health == (100 if teammates else 100 - _bot.damage),
				"a teammate's shot doesn't hurt the player" if teammates else "a shot from the other team does")
		await _shoot_at(_bot.global_position + BODY)
		_expect(figure.health == (100 if teammates else 73) and marks[0] == (0 if teammates else 1),
				"the player can't hurt a teammate" if teammates else "but can hurt the other team")
		_bot.set_physics_process(true)
	_bot.hit.disconnect(count)


func _check_team_bases() -> void:
	(_bot.get_node("Sway/Figure") as Target).take_hit(100, true, _player)
	_player.take_hit(100, true, _bot)
	await _seconds(_main.round_pause + 0.3)
	_expect(not _player.is_down and _is_at_base(_player, "east_spawns"), "a dead orange player comes back in the east")
	_expect(_bot.state != Bot.State.DOWN and _is_at_base(_bot, "west_spawns"), "a dead blue bot comes back in the west")


func _is_at_base(who: Node3D, base: StringName) -> bool:
	return get_nodes_in_group(base).any(func(spot: Node3D) -> bool:
		return spot.global_position.distance_to(who.global_position) < 0.3)


func _glove_color() -> Color:
	return ((_pistol.get_node("Hand") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color


func _bot_color() -> Color:
	var body: MeshInstance3D = _bot.get_node("Sway/Figure/Pivot/Body")
	return (body.get_surface_override_material(0) as StandardMaterial3D).albedo_color


func _check_full_teams() -> void:
	await _pick_team(Team.BLUE)
	var everyone := get_nodes_in_group("characters")
	var on_team := func(team: int) -> Array: return everyone.filter(func(who: Node3D) -> bool: return who.team == team)
	_expect(on_team.call(Team.ORANGE).size() == 5 and on_team.call(Team.BLUE).size() == 5 and _player in everyone,
			"both teams have five, the player included")
	_expect(everyone.all(func(who: Node3D) -> bool: return _is_at_base(who, Team.BASES[who.team])),
			"everyone starts in their own base")
	_expect(_closest_pair(everyone) > 0.7, "and nobody stands in someone else (closest %.1f m)" % _closest_pair(everyone))


## The texts in the score table, line by line.
func _table() -> Array:
	return _table_rows().map(func(row: Node) -> Array:
		return row.get_child(0).get_children().map(func(cell: Label) -> String: return cell.text))


func _table_rows() -> Array:
	return _hud.get_node("%ScoreTable/Rows").get_children().filter(func(row: Node) -> bool: return row is PanelContainer)


## The line below the clock, or nothing when it is hidden.
func _banner_text() -> String:
	return (_hud.get_node("%BannerText") as Label).text if (_hud.get_node("%Banner") as Control).is_visible_in_tree() else ""


func _kills_on_screen() -> int:
	return (_hud.get_node("%Count") as Label).text.to_int()


## The names that float above someone of this team.
func _names_of(team: int) -> Array:
	return get_nodes_in_group("characters").filter(func(who: Node3D) -> bool: return who.team == team and who.name_tag.is_visible_in_tree()) \
			.map(func(who: Node3D) -> String: return who.name_tag.text)


func _bots_of(team: int) -> Array:
	return get_nodes_in_group("bots").filter(func(bot: Bot) -> bool: return bot.team == team)


func _kill(bot: Bot, shooter: Node3D) -> void:
	(bot.get_node("Sway/Figure") as Target).take_hit(100, true, shooter)


func _check_score_table() -> void:
	# Nobody shoots or walks during this check and the next.
	for bot: Bot in get_nodes_in_group("bots"):
		bot.sight_range = 0.0
		bot.shortest_stop = 60.0
		bot.longest_stop = 60.0
		bot._look_around()
	var table: Control = _hud.get_node("%ScoreTable")
	_expect(not table.visible, "the score table is hidden while playing")
	_press_key(KEY_TAB, true)
	await _seconds(0.1)
	_expect(table.visible, "holding Tab shows it")
	var rows := _table()
	_expect(rows.size() == 12 and rows[0] == ["Team Orange - 0", "", "Kills", "Deaths"] and rows[6][0] == "Team Blue - 0"
			and rows[1] == ["Player 1", "", "0", "0"] and rows[11] == ["Player 5", "", "0", "0"],
			"with Team Orange above Team Blue, five players each")
	var lit := _table_rows().filter(func(row: PanelContainer) -> bool:
		return (row.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == table.your_line_color)
	_expect(lit.size() == 1 and _table_rows().find(lit[0]) == 7, "only the player's own line is highlighted")

	_expect(_names_of(Team.BLUE) == ["Player 2", "Player 3", "Player 4", "Player 5"], "teammates have their name above their head")
	_expect(_names_of(Team.ORANGE).is_empty(), "opponents don't, because it would give them away")

	_kill(_bots_of(Team.ORANGE)[1], _player)
	_kill(_bots_of(Team.BLUE)[0], _bots_of(Team.ORANGE)[0])
	await _seconds(0.1)
	rows = _table()
	_expect(rows[7] == ["Player 1", "", "1", "0"] and rows[2] == ["Player 2", "DEAD", "0", "1"], "a kill counts for the player, and the victim is DEAD")
	_expect(rows[1] == ["Player 1", "", "1", "0"] and rows[8] == ["Player 2", "DEAD", "0", "1"], "bots score the same way")
	_expect(_names_of(Team.BLUE) == ["Player 3", "Player 4", "Player 5"], "and a dead teammate's name is gone")
	_expect(_kills_on_screen() == 1, "the corner shows only the player's own kills")
	_press_key(KEY_TAB, false)
	await _seconds(0.1)
	_expect(not table.visible, "letting go of Tab hides it")


## Goes on where the last check stopped: one dead on each team.
func _check_round() -> void:
	var banner: Control = _hud.get_node("%Banner")
	_player.take_hit(100, true, _bots_of(Team.ORANGE)[0])
	_press_key(KEY_TAB, true)
	await _seconds(0.1)
	_expect((_hud.get_node("%ScoreTable") as Control).visible and _table()[7] == ["Player 1", "DEAD", "1", "1"],
			"a dead player can see the table, and is DEAD in it")
	var dead_text: Control = _hud.get_node("%DownScreen/Center")
	_expect(not dead_text.is_visible_in_tree(), "without other text showing through")
	_press_key(KEY_TAB, false)
	await _seconds(0.1)
	_expect(dead_text.is_visible_in_tree(), "which comes back after letting go")
	await _seconds(6.0)
	_expect(_player.is_down and _bots_of(Team.ORANGE)[1].state == Bot.State.DOWN and _bots_of(Team.BLUE)[0].state == Bot.State.DOWN,
			"the dead stay dead during the round")
	var blue_shooter: Bot = _bots_of(Team.BLUE)[1]
	for i in [0, 2, 3]:
		_kill(_bots_of(Team.ORANGE)[i], blue_shooter)
	_expect(_main.rounds_won == {Team.ORANGE: 0, Team.BLUE: 0} and not banner.visible, "the round goes on while one of a team is alive")
	_kill(_bots_of(Team.ORANGE)[4], blue_shooter)
	_expect(_main.rounds_won == {Team.ORANGE: 0, Team.BLUE: 1} and banner.visible
			and _banner_text() == "Team Blue wins the round", "when a whole team is dead, the other team gets a point")
	_expect(_table()[6][0] == "Team Blue - 1" and _table()[9][2] == "4", "and the table shows it")
	await _seconds(_main.round_pause + 0.3)
	var everyone := get_nodes_in_group("characters")
	_expect(everyone.all(func(who: Node3D) -> bool: return who.is_in_play() and _is_at_base(who, Team.BASES[who.team]))
			and not banner.visible, "then everyone starts again in their own base")
	_expect(_closest_pair(everyone) > 0.7 and _player.health == 100, "with room for each and full health")
	_expect(_names_of(Team.BLUE).size() == 4, "all teammates have their name back")
	_expect(_table().all(func(row: Array) -> bool: return row[1] == "") and _table()[7][2] == "1", "nobody is DEAD anymore, and the scores stay")
	for bot: Bot in get_nodes_in_group("bots"):
		bot.sight_range = 25.0
		bot.shortest_stop = 0.8
		bot.longest_stop = 2.5
		bot._look_around()


func _closest_pair(everyone: Array) -> float:
	var closest := 99.0
	for who: Node3D in everyone:
		for other: Node3D in everyone:
			if who != other:
				closest = minf(closest, who.global_position.distance_to(other.global_position))
	return closest


## Two bots across from each other in the open north lane, the others out of the way.
func _check_bots_fight() -> void:
	_player.playing = false
	var bots := get_nodes_in_group("bots")
	var orange: Bot = bots.filter(func(bot: Bot) -> bool: return bot.team == Team.ORANGE)[0]
	var blue: Bot = bots.filter(func(bot: Bot) -> bool: return bot.team == Team.BLUE)[0]
	for bot: Bot in bots:
		bot.set_physics_process(bot == orange or bot == blue)
	orange.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(6.0, 0.0, -14.4))
	blue.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-2.0, 0.0, -14.4))
	orange._look_around()
	blue._look_around()
	var kills := _kills_on_screen()
	var shooters: Array[Node3D] = []
	var note := func(shooter: Node3D) -> void: shooters.append(shooter)
	orange.knocked_down.connect(note)
	blue.knocked_down.connect(note)
	await _seconds(0.4)
	_expect(orange.state == Bot.State.WATCHING and blue.state == Bot.State.WATCHING, "bots from both teams face each other")
	for i in 60 * 40:
		await physics_frame
		if not shooters.is_empty():
			break
	_expect(shooters.size() > 0 and shooters[0] in [orange, blue], "and shoot until one is knocked down")
	_expect(_kills_on_screen() == kills and (_hud.get_node("%HitMarker") as Control).modulate.a < 0.01,
			"which doesn't count for the player")
	orange.knocked_down.disconnect(note)
	blue.knocked_down.disconnect(note)
	for bot: Bot in bots:
		bot.set_physics_process(true)


## Lets the bots play for three minutes. The player dies at the start of every round.
func _check_match() -> void:
	_player.playing = true
	var bots := get_nodes_in_group("bots")
	var points := func() -> int: return _main.rounds_won[Team.ORANGE] + _main.rounds_won[Team.BLUE]
	var points_before: int = points.call()
	var kills_before := [_team_total(Team.ORANGE, "kills"), _team_total(Team.BLUE, "kills")]
	var by_teammates := [0]
	var before := {}
	var stuck := {}
	var still := {}
	var dead := {}
	for bot: Bot in bots:
		stuck[bot] = 0.0
		still[bot] = 0.0
		before[bot] = bot.global_position
		bot.hit.connect(func(_is_head: bool, shooter: Node3D) -> void: by_teammates[0] += int(shooter.team == bot.team))
	var longest_stuck := 0.0
	var longest_still := 0.0
	var same_spot := 0
	var outside := 0
	var revived := 0
	var not_home := 0
	var was_on: bool = _main.round_is_on
	for i in 60 * 180:
		await physics_frame
		if _main.round_is_on and not _player.is_down:
			_player.take_hit(100, true)
		if _main.round_is_on and not was_on:
			dead.clear()
			for bot: Bot in bots:
				not_home += int(not bot.is_in_play() or not _is_at_base(bot, Team.BASES[bot.team]))
		was_on = _main.round_is_on
		for bot: Bot in bots:
			var at := bot.global_position
			if bot.state == Bot.State.DOWN:
				dead[bot] = true
			elif _main.round_is_on and dead.has(bot):
				revived += 1
			var idle: bool = bot.state == Bot.State.WALKING and at.distance_to(before[bot]) < 0.01
			stuck[bot] = stuck[bot] + 1.0 / 60.0 if idle else 0.0
			longest_stuck = maxf(longest_stuck, stuck[bot])
			var waits: bool = bot.state in [Bot.State.WALKING, Bot.State.LOOKING] and at.distance_to(before[bot]) < 0.01
			still[bot] = still[bot] + 1.0 / 60.0 if waits else 0.0
			longest_still = maxf(longest_still, still[bot])
			before[bot] = at
			if absf(at.x) > 22.4 or absf(at.z) > 16.0 or absf(at.y) > 0.3:
				outside += 1
			for other: Bot in bots:
				if bot != other and bot.team == other.team and bot.spot != null and bot.spot == other.spot:
					same_spot += 1
	var rounds: int = points.call() - points_before
	_expect(rounds >= 2, "rounds come to an end (%d in 3 minutes)" % rounds)
	_expect(revived == 0, "nobody comes back in the middle of a round")
	_expect(not_home == 0, "every round starts with everyone in their own base")
	_expect(_team_total(Team.ORANGE, "kills") > kills_before[0] and _team_total(Team.BLUE, "kills") > kills_before[1], "both teams score")
	_expect(by_teammates[0] == 0, "nobody hurts a teammate")
	_expect(longest_stuck < 3.0, "nobody gets stuck (longest %.1f s)" % longest_stuck)
	_expect(longest_still < 8.0, "nobody stands around for long without a fight (longest %.1f s)" % longest_still)
	_expect(outside == 0, "everyone stays on the ground, inside the yard")
	_expect(same_spot == 0, "teammates patrol different spots")


## Starts a new game on the other team at the worst moments: with everyone dead or dying, and
## while the next round is about to begin.
func _check_new_game() -> void:
	for team: int in [Team.ORANGE, Team.BLUE]:
		while not _main.round_is_on:
			await physics_frame
		_player.take_hit(100, true)
		for bot: Bot in _bots_of(Team.BLUE):
			_kill(bot, _bots_of(Team.ORANGE)[0])
		for bot: Bot in _bots_of(Team.ORANGE).slice(1):
			_kill(bot, _player)
		await _seconds(1.0)
		var old_bots := get_nodes_in_group("bots")
		await _tap_escape()
		await _pick_team(team)
		var everyone := get_nodes_in_group("characters")
		var side := "Orange" if team == Team.ORANGE else "Blue"
		_expect(everyone.size() == 10 and _bots_of(team).size() == 4 and old_bots.all(func(bot: Variant) -> bool: return not is_instance_valid(bot)),
				"New game as %s: ten new places, the old bots are gone" % side)
		_expect(everyone.all(func(who: Node3D) -> bool: return who.is_in_play() and _is_at_base(who, Team.BASES[who.team]))
				and _closest_pair(everyone) > 0.7 and _player.health == 100, "everyone starts in their own base, alive")
		_expect(_table()[0][0] == "Team Orange - 0" and _table()[6][0] == "Team Blue - 0"
				and _table().all(func(row: Array) -> bool: return row[1] == "" and row[2] in ["", "0", "Kills"] and row[3] in ["", "0", "Deaths"])
				and _kills_on_screen() == 0, "all scores are back to zero")
		_expect(not (_hud.get_node("%Banner") as Control).visible and not (_hud.get_node("%DownScreen") as Control).visible,
				"nothing of the last round is left on the screen")
		_expect(_names_of(team).size() == 4 and _names_of(Team.other(team)).is_empty(), "the names are above the new teammates")
		# The last match's next round would have started by now, and moved the player back.
		_player.playing = false
		_put_player(Vector3(0.0, 0.0, 15.0))
		await _seconds(_main.round_pause + 0.5)
		_expect(_player.global_position.distance_to(Vector3(0.0, 0.0, 15.0)) < 0.5, "and the last match doesn't start another round")
		_player.playing = true
		_player.take_hit(100, true)
		_expect(_main.scores[_player].deaths == 1, "one death counts once")


func _check_clock() -> void:
	_expect(not (_hud.get_node("%Clock") as Control).is_visible_in_tree(), "there is no clock before the game starts")
	await _pick_team(Team.BLUE)
	_calm_bots()
	_expect(_clock() == "1:00" and _wins() == ["0", "0"], "a round starts at 1:00, with 0 and 0 next to the clock")
	await _seconds(3.0)
	_expect(_clock() == "0:57", "the clock counts down (%s)" % _clock())


func _check_everyone_is_visible() -> void:
	var clock: Label = _hud.get_node("%Clock")
	var mate: Bot = _bots_of(Team.BLUE)[0]
	var opponents := _bots_of(Team.ORANGE)
	_kill(opponents[0], _player)
	# Or it would walk off as well, away from where the opponent was sent.
	mate.set_physics_process(false)
	_main.time_left = 15.5
	await _seconds(0.3)
	_expect(_clock() == "0:16" and clock.modulate == Color.WHITE and _seen_through_walls().is_empty(),
			"until the last 15 seconds, nobody can be seen through walls")
	await _seconds(0.4)
	_expect(_clock() == "0:15" and clock.modulate == _hud.low_ammo_color, "then the clock turns red")
	var seen := _seen_through_walls()
	_expect(seen.size() == 2 and mate in seen and opponents[1] in seen and _banner_text() == "Everyone is visible",
			"and everyone else alive can be seen through walls (%s)" % ", ".join(seen.map(func(who: Node3D) -> String: return "%s %s" % [Team.NAMES[who.team], who.name_tag.text])))
	_expect(_goal_of(opponents[1]).distance_to(_player.global_position) < 0.5 or _goal_of(opponents[1]).distance_to(mate.global_position) < 0.5,
			"also by the bots, who come after the player's team")
	_kill(opponents[1], _player)
	_expect(_seen_through_walls().is_empty() and _wins() == ["0", "1"], "which ends with the round")
	await _next_round()
	_expect(_clock() == "1:00" and clock.modulate == Color.WHITE and _banner_text() == "", "the next one starts at 1:00 again")


func _check_draw() -> void:
	_kill(_bots_of(Team.ORANGE)[0], _player)
	_main.time_left = 0.2
	await _seconds(0.4)
	_expect(_clock() == "0:00" and _banner_text() == "Time's up: it's a draw" and not _main.round_is_on, "when the time is up, it's a draw")
	_expect(_wins() == ["0", "1"], "and nobody gets a point, not even the team with more players alive")
	_kill(_bots_of(Team.ORANGE)[1], _player)
	_expect(_wins() == ["0", "1"], "a kill after that is too late")
	await _next_round()
	_expect(get_nodes_in_group("characters").all(func(who: Node3D) -> bool: return who.is_in_play()) and _clock() == "1:00",
			"then the next round starts")


func _check_match_point() -> void:
	var hint: Control = _hud.get_node("%DownHint")
	_expect(hint.visible, "the dead are promised a next round")
	_main.rounds_won = {Team.ORANGE: 8, Team.BLUE: 9} as Dictionary[int, int]
	_win_round(Team.BLUE)
	_expect(_banner_text() == "Team Blue wins the round", "with 10 rounds, the match goes on")
	await _next_round()
	_expect(_banner_text() == "Match point for Team Blue" and _wins() == ["8", "10"], "but the next one is match point")
	_expect(not hint.visible, "so the dead aren't promised another")
	await _seconds(3.0)
	_expect(_banner_text() == "" and _main.round_is_on, "the message goes away after a moment")
	_win_round(Team.BLUE)
	_expect(_banner_text() == "Team Blue wins the match" and _wins() == ["8", "11"], "11 rounds win the match")


func _check_end_screen() -> void:
	_expect(not _shows("EndPage"), "there is a moment to see the last kill")
	await _seconds(_main.round_pause + 0.2)
	_expect(_shows("EndPage") and _menu_text("EndTitle") == "Team Blue wins 11 - 8" and not _player.playing, "then the result shows")
	var rows := (_menu.get_node("%EndTable/Rows") as Node).get_children().filter(func(row: Node) -> bool: return row is PanelContainer)
	var texts := rows.map(func(row: Node) -> Array: return row.get_child(0).get_children().map(func(cell: Label) -> String: return cell.text))
	_expect(texts.size() == 6 and texts[0][0] == "Team Orange - 8" and texts[3][0] == "Team Blue - 11"
			and texts[4][2] == str(_main.scores[_player].kills) and texts.all(func(row: Array) -> bool: return row[1] == ""),
			"with everyone's kills and deaths, and without DEAD")
	_expect(not _hud.visible and not (_menu.get_node("%Controls") as Control).visible, "and nothing else in the way")
	await _seconds(_main.round_pause + 1.0)
	_expect(not _main.round_is_on and _shows("EndPage"), "no other round starts behind it")
	var old_bots := get_nodes_in_group("bots")
	await _click_button("PlayAgainButton")
	await _seconds(0.1)
	_calm_bots()
	_expect(_player.playing and _player.team == Team.BLUE and _hud.visible and not _menu.visible and _main.round_is_on, "Play again starts at once, on the same team")
	_expect(_wins() == ["0", "0"] and _clock() == "1:00" and _kills_on_screen() == 0
			and old_bots.all(func(bot: Variant) -> bool: return not is_instance_valid(bot)), "from zero")


func _check_golden_round() -> void:
	_main.rounds_won = {Team.ORANGE: 10, Team.BLUE: 9} as Dictionary[int, int]
	_win_round(Team.BLUE)
	await _next_round()
	_expect(_banner_text() == "Golden round" and _wins() == ["10", "10"], "10 - 10 leads to a golden round")
	_main.time_left = 0.1
	await _seconds(0.3)
	await _next_round()
	_expect(_banner_text() == "Golden round" and _wins() == ["10", "10"], "which is played again after a draw")
	_win_round(Team.ORANGE)
	_expect(_banner_text() == "Team Orange wins the match", "whoever wins it wins the match")
	await _seconds(_main.round_pause + 0.2)
	_expect(_shows("EndPage") and _menu_text("EndTitle") == "Team Orange wins 11 - 10", "with 11 - 10")


func _check_leaving_the_match() -> void:
	await _click_button("MainMenuButton")
	await _seconds(0.1)
	_expect(_shows("MainPage") and not _shows("EndPage") and not _shows("ResumeButton"), "Main menu goes to the first page, without Resume")
	_expect(get_nodes_in_group("bots").is_empty() and not _pistol.visible and _player.team == Team.NONE and not _player.is_down,
			"and the match is gone")
	await _click_button("NewGameButton")
	_expect(_shows("TeamPage") and not _shows("Question"), "New game doesn't ask, because there is nothing to lose")
	await _click_button("BackButton")


## The match goes on behind the menu, so it can also end there.
func _check_end_behind_menu() -> void:
	await _pick_team(Team.ORANGE)
	_calm_bots()
	_expect(_player.playing and _hud.visible and _is_at_base(_player, "east_spawns") and _main.round_is_on, "a new game works as before")
	_main.rounds_won = {Team.ORANGE: 10, Team.BLUE: 0} as Dictionary[int, int]
	await _tap_escape()
	await _click_button("SettingsButton")
	_win_round(Team.ORANGE)
	await _seconds(_main.round_pause + 0.2)
	_expect(_shows("EndPage") and not _shows("SettingsPage"), "a match that ends behind the menu shows its result there")
	await _tap_escape()
	_expect(_shows("MainPage") and not _shows("EndPage") and not _shows("ResumeButton") and get_nodes_in_group("bots").is_empty(),
			"Esc leaves it, like Main menu")


func _check_test_keys() -> void:
	await _tap(KEY_F9)
	await _tap(KEY_F10)
	_expect(_shows("MainPage") and get_nodes_in_group("bots").is_empty() and not _main.round_is_on, "the test keys do nothing in the menu")
	await _pick_team(Team.BLUE)
	_calm_bots()
	_player.take_hit(100, true)
	await _tap(KEY_F9)
	_calm_bots()
	_expect(_wins() == ["10", "9"] and _banner_text() == "Match point for Team Orange" and _clock() == "1:00",
			"F9 goes to 10 - 9 for the other team")
	_expect(_main.round_is_on and get_nodes_in_group("characters").all(func(who: Node3D) -> bool:
			return who.is_in_play() and _is_at_base(who, Team.BASES[who.team])), "in a new round with everyone alive")
	_win_round(Team.BLUE)
	_expect(_wins() == ["10", "10"], "winning it makes it 10 - 10")
	await _seconds(1.0)
	await _tap(KEY_F9)
	_calm_bots()
	await _seconds(_main.round_pause)
	_expect(_wins() == ["10", "9"] and _clock() == "0:57", "F9 also works between rounds, and only starts one")
	await _tap(KEY_F10)
	_expect(_clock() == "0:20" and _seen_through_walls().is_empty(), "F10 leaves 20 seconds")
	await _seconds(5.5)
	_expect(_clock() == "0:15" and _seen_through_walls().size() == 3, "so everyone is visible soon after")
	await _tap(KEY_F10)
	_expect(_clock() == "0:20" and _seen_through_walls().is_empty(), "and it can be pressed again")
	_win_round(Team.ORANGE)
	await _seconds(_main.round_pause + 0.2)
	_expect(_shows("EndPage") and _menu_text("EndTitle") == "Team Orange wins 11 - 9", "losing at 10 - 9 ends the match")
	await _tap(KEY_F9)
	_expect(_shows("EndPage") and not _main.round_is_on, "where F9 does nothing")


func _check_prices() -> void:
	var numbers := range(5).map(func(which: int) -> Array:
		return [Weapons.look_up(which, "title"), Weapons.look_up(which, "price"), Weapons.look_up(which, "kill_money")])
	_expect(numbers == [["Glock", 0, 400], ["Tech-9", 500, 350], ["Deagle", 1000, 300], ["M4", 2800, 200], ["AK-47", 3000, 200]],
			"every weapon has its price, and its money per kill")
	_expect(not _shows_hint() and not _shows_shop(), "there is nothing to buy before the game starts")


func _check_freeze_time() -> void:
	await _pick_team(Team.BLUE)
	_expect(_clock() == "0:05" and (_hud.get_node("%Clock") as Label).modulate == _hud.freeze_time_color and _money() == "$1,000",
			"a match starts with $1,000, and 5 seconds of standing still")
	_expect(_shows_hint(), "that's enough for a Deagle, so there is a hint")
	_set_money(900)
	await _seconds(0.1)
	_expect(not _shows_hint(), "without enough money for anything, there is none")
	_set_money(1300)
	await _seconds(0.1)
	_expect(_shows_hint() and (_shop.get_node("%Hint") as Label).text == "Press B to buy", "with enough money, the hint says how to buy")
	var everyone := get_nodes_in_group("characters")
	var places := everyone.map(func(who: Node3D) -> Vector3: return who.global_position)
	var ammo := _pistol.ammo
	_press_key(KEY_W, true)
	_press_key(KEY_SPACE, true)
	await _click()
	await _seconds(1.5)
	_press_key(KEY_SPACE, false)
	_press_key(KEY_W, false)
	_expect(range(everyone.size()).all(func(i: int) -> bool: return everyone[i].global_position == places[i]) and everyone.size() == 4,
			"nobody can move yet")
	_expect(_pistol.ammo == ammo, "or shoot")
	_expect(await _turn_by_mouse(100.0) > 0.01, "but the player can look around")


func _check_buy_menu() -> void:
	await _tap(KEY_B)
	_expect(_shows_shop() and not _shows_hint() and not (_hud.get_node("%Crosshair") as Control).visible, "B opens the buy menu, in place of the hint")
	_expect(_offers() == [["1", "Glock", "+$400 per kill", "You have it"], ["2", "Deagle", "+$300 per kill", "$1,000"],
			["3", "M4", "+$200 per kill", "$2,800"], ["4", "AK-47", "+$200 per kill", "$3,000"]], "with four weapons and their prices")
	_expect((_shop.get_node("%BuyMoney") as Label).text == "$1,300" and _grays() == [true, false, true, true],
			"too expensive ones are gray, and so is what the player has")
	await _tap(KEY_1)
	await _tap(KEY_3)
	await _tap(KEY_4)
	await _tap(KEY_5)
	_expect(_shows_shop() and _weapon_list() == ["2  Glock", "3  Knife"] and _in_hand() == "2  Glock" and _money() == "$1,300",
			"and can't be bought, and the numbers don't switch weapons")
	_press_key(KEY_TAB, true)
	await _seconds(0.1)
	_expect(not _shows_shop() and not _shows_hint(), "the score table goes first")
	_press_key(KEY_TAB, false)
	await _tap(KEY_B)
	_expect(not _shows_shop() and _shows_hint() and (_hud.get_node("%Crosshair") as Control).visible, "B closes it again")
	await _tap(KEY_3)
	_expect(_in_hand() == "3  Knife" and _money() == "$1,300", "while it is closed, the numbers switch weapons")
	await _tap(KEY_2)
	await _tap(KEY_B)
	await _tap_escape()
	_expect(not _shows_shop() and _player.playing and not _menu.visible, "Esc only closes the buy menu")


func _check_buying() -> void:
	await _tap(KEY_3)
	await _tap(KEY_B)
	await _tap(KEY_2)
	_expect(_pistol.title == "Deagle" and _pistol.visible and _hud_ammo() == "7" and _money() == "$300" and not _shows_shop(),
			"2 buys the Deagle, puts it in the hands and closes the menu")
	_expect(_weapon_list() == ["2  Deagle", "3  Knife"], "it replaces the Glock")
	_expect(not _shows_hint() and (_hud.get_node("%Crosshair") as Control).visible, "the hint doesn't come back")
	await _tap(KEY_B)
	_expect(_offers()[1][3] == "You have it" and _offers()[0][3] == "Free" and _grays() == [false, true, true, true],
			"the menu shows what the player has, and that the Glock is free")
	await _tap(KEY_2)
	_expect(_money() == "$300" and _shows_shop(), "which can't be bought twice")
	await _tap(KEY_1)
	_expect(_weapon_list() == ["2  Glock", "3  Knife"] and _money() == "$300", "the Glock can be taken back for nothing")
	_expect(not _shows_hint(), "the hint isn't there for that")
	_expect(_main.buy_time_left > 0.0 and not _main.round_is_on, "all that before the round begins")


## The menu is still open when the round begins.
func _check_buying_during_the_round() -> void:
	_player.carry(Weapons.M4)
	await _tap(KEY_B)
	_expect(is_equal_approx(_main.buy_time_left - _main.freeze_time_left, 5.0), "there are 10 seconds to buy, and 5 of those everyone stands still")
	await _begin_round()
	_expect(_main.round_is_on and _clock() == "1:00" and _shows_shop(), "the round begins, and the menu stays open")
	_expect((_shop.get_node("%TimeLeft") as Label).text == "5 s left", "it says how long it will")
	var turned: float = await _turn_by_mouse(100.0)
	await _click(Vector2(20.0, 400.0))
	_expect(_shows_shop() and _pistol.ammo == 30 and turned == 0.0, "the mouse is for the menu now, not for aiming or shooting")
	var from := _player.global_position
	_press_key(KEY_W, true)
	await _seconds(0.5)
	_press_key(KEY_W, false)
	_expect(_player.global_position.distance_to(from) > 1.0, "but the player can walk")
	await _tap(KEY_B)
	_expect(not _shows_shop() and not _shows_hint(), "after closing it, no hint is in the way")
	turned = await _turn_by_mouse(100.0)
	await _click()
	_expect(_pistol.ammo < 30 and turned > 0.01, "and the mouse aims and shoots again")


func _check_buying_with_the_mouse() -> void:
	_main.buy_time_left = _main.buy_time
	_set_money(1300)
	await _tap(KEY_B)
	_point_at(_line_center(1))
	await _seconds(0.1)
	_expect(_line(1).is_hovered() and not _line(2).is_hovered(), "the weapon under the cursor lights up")
	await _click(_line_center(2))
	await _click(_line_center(3))
	_expect(_shows_shop() and _pistol.title == "M4" and _money() == "$1,300", "gray ones can't be clicked")
	await _click((_shop.get_node("%Title") as Control).get_global_rect().get_center())
	_expect(_shows_shop() and _money() == "$1,300", "neither can the title, where the cursor starts")
	await _tap(KEY_SPACE)
	await _tap(KEY_ENTER)
	_expect(_shows_shop() and _money() == "$1,300", "Space and Enter don't buy anything")
	await _click(_line_center(1))
	_expect(not _shows_shop() and _pistol.title == "Deagle" and _money() == "$300", "a click buys the weapon and closes the menu")
	_expect(_weapon_list() == ["1  M4", "2  Deagle", "3  Knife"], "a pistol doesn't replace the rifle")
	_expect(_pistol.ammo == 7, "without firing it")


func _check_buying_ends() -> void:
	await _tap(KEY_B)
	_main.buy_time_left = 0.1
	await _seconds(0.2)
	_expect(not _shows_shop() and _main.round_is_on, "when the time to buy is up, the menu closes")
	await _click()
	_expect(_pistol.ammo == 7, "a click that came too late doesn't fire")
	await _seconds(0.6)
	await _click()
	_expect(_pistol.ammo == 6, "the next one does")
	await _tap(KEY_B)
	_expect(not _shows_shop(), "B does nothing anymore")
	_set_money(8000)
	_main._on_buy_menu_weapon_picked(Weapons.AK_47)
	_expect(_pistol.title == "Deagle" and not _player.has_weapon(Weapons.AK_47), "and nothing can be bought")
	_set_money(300)


func _check_earning() -> void:
	var opponents := _bots_of(Team.ORANGE)
	_kill(opponents[0], _player)
	_expect(_money() == "$600", "a kill with the Deagle earns $300")
	_kill(_bots_of(Team.BLUE)[0], opponents[1])
	_expect(_money() == "$600", "someone else's kill earns the player nothing")
	_player.carry(Weapons.AK_47)
	await _seconds(0.6)
	_pistol.shoot()
	_kill(opponents[1], _player)
	_expect(_money() == "$2,100", "a kill with the AK-47 earns $200, and winning the round $1,300")
	_set_money(2800)
	await _tap(KEY_3)
	await _next_round()
	_expect(_weapon_list() == ["1  AK-47", "2  Deagle", "3  Knife"] and _clock() == "0:05" and _shows_hint(), "whoever survives keeps their weapons")
	_expect(_pistol.title == "AK-47" and _hud_ammo() == "30" and _player.weapons[Weapons.Slot.PISTOL].ammo == 7,
			"full again, and with the rifle in their hands")
	await _tap(KEY_B)
	_expect(_grays() == [false, true, false, true] and _offers()[3][3] == "You have it" and _offers()[1][3] == "You have it", "and can still buy another")
	await _tap(KEY_3)
	_expect(_weapon_list() == ["1  M4", "2  Deagle", "3  Knife"] and _pistol.title == "M4" and _money() == "$0", "a new rifle takes the place of the old one")
	await _seconds(0.6)
	await _hold_shoot(true)
	await _seconds(0.3)
	_expect(_pistol.ammo == 30, "holding the button doesn't shoot yet")
	await _begin_round()
	_expect(_pistol.ammo < 30, "but it does as soon as the round begins")
	await _hold_shoot(false)


func _check_losing() -> void:
	await _tap(KEY_B)
	_expect(_shows_shop(), "the menu also opens during the round")
	_player.take_hit(100, true, _bots_of(Team.ORANGE)[0])
	await _seconds(0.1)
	_expect(not _shows_shop() and _main.buy_time_left > 0.0, "dying closes it")
	await _tap(KEY_B)
	_main._on_buy_menu_weapon_picked(Weapons.GLOCK)
	_expect(not _shows_shop() and _pistol.title == "M4" and not _player.has_weapon(Weapons.GLOCK), "and the dead can't buy")
	_win_round(Team.ORANGE)
	_expect(_money() == "$1,000", "losing a round earns $1,000")
	await _next_round()
	_expect(_weapon_list() == ["2  Glock", "3  Knife"] and _pistol.title == "Glock" and _pistol.visible,
			"whoever dies starts with the Glock and the knife again")
	_expect(_offers().map(func(offer: Array) -> String: return offer[3]) == ["You have it", "$1,000", "$2,800", "$3,000"],
			"and can buy the lost weapons again")
	await _begin_round()
	_kill(_bots_of(Team.ORANGE)[0], _player)
	_expect(_money() == "$1,400", "a kill with the Glock earns $400")
	_main.time_left = 0.1
	await _seconds(0.3)
	_expect(_money() == "$2,400", "a draw earns $1,000")
	_expect(_main.scores.values().filter(func(score: Score) -> bool: return score.team == Team.ORANGE)
			.all(func(score: Score) -> bool: return score.money == 1000 + 1000 + 1300 + 1000), "also for the other team")
	await _next_round()
	await _begin_round()
	await _tap(KEY_3)
	_kill(_bots_of(Team.ORANGE)[0], _player)
	_expect(_money() == "$3,900", "a kill with the knife earns $1,500")
	_kill(_bots_of(Team.ORANGE)[1], _bots_of(Team.BLUE)[0])
	await _next_round()


func _check_most_money() -> void:
	await _begin_round()
	_main.scores[_player].money = 7500
	_win_round(Team.BLUE)
	_expect(_money() == "$8,000", "nobody can have more than $8,000")
	await _next_round()
	await _begin_round()
	_main.scores[_player].money = 0
	_main.rounds_won = {Team.ORANGE: 9, Team.BLUE: 10} as Dictionary[int, int]
	_win_round(Team.ORANGE)
	_expect(_money() == "$1,000", "before the golden round, money works as always")
	await _next_round()
	_expect(_banner_text() == "Golden round" and _money() == "$8,000"
			and _main.scores.values().all(func(score: Score) -> bool: return score.money == 8000), "in the golden round everyone has $8,000")


func _check_buying_and_the_menu() -> void:
	await _tap(KEY_B)
	await _tap(KEY_4)
	_expect(_pistol.title == "AK-47" and _money() == "$5,000", "enough for anything")
	await _tap(KEY_B)
	_player.set_playing(false)
	await _seconds(0.1)
	_expect(_menu.visible and not _shows_shop() and not _shows_hint(), "the menu closes the buy menu")
	await _tap(KEY_B)
	await _tap(KEY_2)
	_expect(not _shows_shop() and _pistol.title == "AK-47" and _player.has_weapon(Weapons.GLOCK), "and nothing is bought or switched behind it")
	await _tap_escape()
	_expect(_player.playing and not _shows_shop() and _main.buy_time_left > 0.0, "back in the game, it stays closed")
	await _pick_team_again(Team.ORANGE)
	_expect(_money() == "$1,000" and _pistol.title == "Glock" and _shows_hint() and _clock() == "0:05", "a new match starts from $1,000 and the Glock")
	await _tap(KEY_B)
	await _tap(KEY_2)
	_expect(_pistol.title == "Deagle" and _money() == "$0", "which buys a Deagle in the first round")


func _check_buying_test_keys() -> void:
	await _tap(KEY_F8)
	_expect(_money() == "$8,000" and _clock() == "0:05" and _shows_hint(), "F8 gives $8,000, and time to spend it")
	await _tap(KEY_4)
	_expect(_weapon_list() == ["2  Deagle", "3  Knife"] and _money() == "$8,000", "numbers alone don't give weapons")
	await _tap(KEY_F10)
	_expect(_main.round_is_on and _clock() == "0:20" and not _shows_hint() and _main.buy_time_left == 0.0, "F10 also skips the time to buy")
	_calm_bots()
	await _tap(KEY_F9)
	_expect(_wins() == ["9", "10"] and _clock() == "0:05" and not _main.round_is_on, "F9 starts with time to buy")


## Through the menu, from the middle of a match.
func _pick_team_again(team: int) -> void:
	await _tap_escape()
	await _pick_team(team)


## Waits until everyone can move.
func _begin_round() -> void:
	await _seconds(_main.freeze_time_left + 0.05)
	_calm_bots()


func _set_money(amount: int) -> void:
	_main.scores[_player].money = amount
	_main._show_money()


func _line(i: int) -> Button:
	return _shop.get_node("%Lines").get_child(i)


## Where a line of the buy menu is on the screen.
func _line_center(i: int) -> Vector2:
	return root.get_final_transform() * _line(i).get_global_rect().get_center()


func _point_at(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	Input.parse_input_event(event)


func _money() -> String:
	return (_hud.get_node("%Money") as Label).text


func _shows_hint() -> bool:
	return (_shop.get_node("%Hint") as Control).visible


func _shows_shop() -> bool:
	return (_shop.get_node("%Panel") as Control).visible


## The texts of every line of the buy menu.
func _offers() -> Array:
	return _shop.get_node("%Lines").get_children().map(func(line: Node) -> Array:
		return line.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text))


func _grays() -> Array:
	return _shop.get_node("%Lines").get_children().map(func(line: Control) -> bool: return line.modulate.a < 1.0)


func _tap(key: Key) -> void:
	_press_key(key, true)
	_press_key(key, false)
	await _seconds(0.1)


func _clock() -> String:
	return (_hud.get_node("%Clock") as Label).text


## The rounds won on the screen: Orange, then Blue.
func _wins() -> Array:
	return [(_hud.get_node("%OrangeWins") as Label).text, (_hud.get_node("%BlueWins") as Label).text]


func _seen_through_walls() -> Array:
	return get_nodes_in_group("characters").filter(Silhouette.is_shown)


func _goal_of(bot: Bot) -> Vector3:
	return (bot.get_node("Agent") as NavigationAgent3D).target_position


## They stay where they are and don't shoot.
func _calm_bots() -> void:
	for bot: Bot in get_nodes_in_group("bots"):
		bot.sight_range = 0.0
		bot.shortest_stop = 60.0
		bot.longest_stop = 60.0
		bot._look_around()


## Kills everyone on the other team.
func _win_round(team: int) -> void:
	for bot: Bot in _bots_of(Team.other(team)):
		_kill(bot, _bots_of(team)[0])
	if _player.team != team:
		_player.take_hit(100, true, _bots_of(team)[0])


func _next_round() -> void:
	await _seconds(_main.round_pause + 0.2)
	_calm_bots()


func _team_total(team: int, what: String) -> int:
	return _main.scores.values().reduce(func(sum: int, score: Score) -> int:
		return sum + (score.get(what) if score.team == team else 0), 0)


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
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.ctrl_pressed = with_ctrl
	Input.parse_input_event(event)


## Starts a new game from the menu's first page.
func _pick_team(team: int) -> void:
	await _click_button("NewGameButton")
	if _shows("Question"):
		await _click_button("YesButton")
	if _shows("NamePage"):
		await _click_button("NameContinueButton")
	await _click_button("OrangeButton" if team == Team.ORANGE else "BlueButton")
	await _seconds(0.1)
	_bot = get_first_node_in_group("bots")


## Whether this part of the menu can be seen.
func _shows(part: String) -> bool:
	return _menu.visible and (_menu.get_node("%" + part) as Control).is_visible_in_tree()


## Clicks a button of the menu, where it is on the screen.
func _click_button(button_name: String) -> void:
	var button: Button = _menu.get_node("%" + button_name)
	await _click(root.get_final_transform() * button.get_global_rect().get_center())


func _tap_escape() -> void:
	_press_key(KEY_ESCAPE, true)
	_press_key(KEY_ESCAPE, false)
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
