class_name Hud
extends CanvasLayer
## Crosshair, hit marker, kills, ammo, weapons, health, money, the round clock, the score table and the "dead" screen.
## Only listens: the connections are set up in main.tscn.

@export var body_hit_color := Color.WHITE
@export var head_hit_color := Color(1.0, 0.78, 0.25)
## The ammo count turns this color when it reaches low_ammo.
@export var low_ammo_color := Color(1.0, 0.45, 0.35)
@export_range(0, 50) var low_ammo: int = 3
## The health number turns low_ammo_color when it reaches this.
@export_range(0, 500) var low_health: int = 30
## The clock has this color while it counts down to the start of a round.
@export var freeze_time_color := Color(1.0, 0.78, 0.25)
## In the list of weapons, the ones that aren't in the player's hands.
@export var other_weapon_color := Color(0.66, 0.71, 0.78)

var _playing := false
var _is_down := false
var _is_buying := false
var _marker_tween: Tween
var _hurt_tween: Tween
var _banner_tween: Tween

@onready var _crosshair: Control = %Crosshair
@onready var _hit_marker: Control = %HitMarker
@onready var _count: Label = %Count
@onready var _ammo: Label = %Ammo
@onready var _reload_hint: Label = %ReloadHint
@onready var _health: Label = %Health
@onready var _hurt_frame: Control = %HurtFrame
@onready var _hurt_from: Control = %HurtFrom
@onready var _down_screen: Control = %DownScreen
@onready var _down_hint: Label = %DownHint
@onready var _clock: Label = %Clock
@onready var _banner: PanelContainer = %Banner
@onready var _score_table: ScoreTable = %ScoreTable


func _ready() -> void:
	_hit_marker.modulate.a = 0.0
	_hurt_frame.modulate.a = 0.0
	_hurt_from.modulate.a = 0.0
	_down_screen.hide()
	_banner.hide()
	_score_table.hide()
	for team: int in [Team.ORANGE, Team.BLUE]:
		_paint_box(%OrangeWinsBox if team == Team.ORANGE else %BlueWinsBox, Team.COLORS[team].darkened(0.12))
	_on_player_team_changed(Team.NONE)
	_on_player_playing_changed(false)


## Asks every frame, so the table can't stay open when the window loses focus while Tab is down.
func _process(_delta: float) -> void:
	_score_table.visible = _playing and Input.is_action_pressed("show_scores")
	# This text would shine through the table and the menu.
	(_down_screen.get_node("Center") as Control).visible = _playing and not _score_table.visible


func _on_player_team_changed(team: int) -> void:
	for part: Control in get_tree().get_nodes_in_group("in_game_hud"):
		part.visible = team != Team.NONE


func _on_player_playing_changed(playing: bool) -> void:
	_playing = playing
	_update_crosshair()


func _update_crosshair() -> void:
	_crosshair.visible = _playing and not _is_down and not _is_buying


## The buy menu covers the middle of the screen.
func _on_buy_menu_opened_changed(is_open: bool) -> void:
	_is_buying = is_open
	_update_crosshair()


## Each with its number key.
func _on_player_weapons_changed(titles: Array[String], in_hand: int) -> void:
	for slot in titles.size():
		var line: Label = %Weapons.get_child(slot)
		line.visible = titles[slot] != ""
		line.text = "%d  %s" % [slot + 1, titles[slot]]
		line.modulate = Color.WHITE if slot == in_hand else other_weapon_color


func _on_player_ammo_changed(ammo: int, reloading: bool) -> void:
	for part: Control in _ammo.get_parent().get_children():
		part.visible = ammo != Player.NO_AMMO
	_ammo.text = str(ammo)
	_ammo.modulate = low_ammo_color if ammo <= low_ammo else Color.WHITE
	_reload_hint.visible = reloading or ammo == 0
	_reload_hint.text = "Reloading" if reloading else "Press R to reload"


func _on_player_health_changed(health: int) -> void:
	_health.text = str(health)
	_health.modulate = low_ammo_color if health <= low_health else Color.WHITE


## Red edges, and a small arrow on the side the shot came from.
func _on_player_hurt(direction: float) -> void:
	if _hurt_tween:
		_hurt_tween.kill()
	_hurt_frame.modulate.a = 1.0
	_hurt_from.modulate.a = 1.0
	_hurt_from.rotation = direction
	_hurt_tween = create_tween().set_parallel()
	_hurt_tween.tween_property(_hurt_frame, "modulate:a", 0.0, 0.5)
	_hurt_tween.tween_property(_hurt_from, "modulate:a", 0.0, 0.4).set_delay(0.8)


func _on_player_knocked_down(_shooter: Node3D) -> void:
	_is_down = true
	# The arrow would sit on top of the text.
	_hurt_from.hide()
	_reload_hint.hide()
	_down_screen.show()
	_update_crosshair()


func _on_player_came_back() -> void:
	_is_down = false
	_hurt_from.show()
	_down_screen.hide()
	_update_crosshair()


## One of the player's own shots landed.
func show_hit(is_head: bool) -> void:
	if _marker_tween:
		_marker_tween.kill()
	_hit_marker.modulate = head_hit_color if is_head else body_hit_color
	_hit_marker.scale = Vector2.ONE * (1.5 if is_head else 1.2)
	_marker_tween = create_tween().set_parallel()
	_marker_tween.tween_property(_hit_marker, "scale", Vector2.ONE, 0.1)
	_marker_tween.tween_property(_hit_marker, "modulate:a", 0.0, 0.25).set_delay(0.1)


func show_scores(scores: Array, rounds_won: Dictionary[int, int]) -> void:
	for score: Score in scores:
		if score.is_you:
			_count.text = str(score.kills)
	(%OrangeWins as Label).text = str(rounds_won[Team.ORANGE])
	(%BlueWins as Label).text = str(rounds_won[Team.BLUE])
	_score_table.fill(scores, rounds_won)


## The time left in the round. It turns red when the round is about to end.
func show_time(seconds: float, is_ending: bool) -> void:
	_set_clock(seconds, low_ammo_color if is_ending else Color.WHITE)


## The time until the round begins.
func show_freeze_time(seconds: float) -> void:
	_set_clock(seconds, freeze_time_color)


func _set_clock(seconds: float, color: Color) -> void:
	var left := ceili(seconds)
	_clock.text = "%d:%02d" % [left / 60, left % 60]
	_clock.modulate = color


func show_money(amount: int) -> void:
	(%Money as Label).text = Money.write(amount)


## A line below the clock. It stays until it is hidden, or for this many seconds.
func show_banner(text: String, color: Color, seconds := 0.0) -> void:
	hide_banner()
	(%BannerText as Label).text = text
	_paint_box(_banner, color)
	_banner.show()
	if seconds > 0.0:
		_banner_tween = create_tween()
		_banner_tween.tween_callback(_banner.hide).set_delay(seconds)


func hide_banner() -> void:
	if _banner_tween:
		_banner_tween.kill()
	_banner.hide()


## Only promises the dead a next round when there surely is one.
func set_next_round_is_sure(value: bool) -> void:
	_down_hint.visible = value


func _paint_box(box: PanelContainer, color: Color) -> void:
	(box.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = color
