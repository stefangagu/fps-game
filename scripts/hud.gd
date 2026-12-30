class_name Hud
extends CanvasLayer
## Crosshair, hit marker, kills, ammo, health, the score table, and the team, pause and "dead" screens.
## Only listens: the connections are set up in main.tscn.

## Sent when the player clicks one of the two teams.
signal team_picked(team: int)

@export var body_hit_color := Color.WHITE
@export var head_hit_color := Color(1.0, 0.78, 0.25)
## The ammo count turns this color when it reaches low_ammo.
@export var low_ammo_color := Color(1.0, 0.45, 0.35)
@export_range(0, 50) var low_ammo: int = 3
## The health number turns low_ammo_color when it reaches this.
@export_range(0, 500) var low_health: int = 30

var _playing := false
var _has_team := false
var _is_down := false
var _marker_tween: Tween
var _hurt_tween: Tween

@onready var _crosshair: Control = %Crosshair
@onready var _hit_marker: Control = %HitMarker
@onready var _count: Label = %Count
@onready var _ammo: Label = %Ammo
@onready var _reload_hint: Label = %ReloadHint
@onready var _health: Label = %Health
@onready var _hurt_frame: Control = %HurtFrame
@onready var _hurt_from: Control = %HurtFrom
@onready var _down_screen: Control = %DownScreen
@onready var _round_result: Control = %RoundResult
@onready var _round_banner: PanelContainer = %RoundBanner
@onready var _round_score: Label = %RoundScore
@onready var _score_table: ScoreTable = %ScoreTable
@onready var _team_screen: Control = %TeamScreen
@onready var _start_screen: Control = %StartScreen


func _ready() -> void:
	_hit_marker.modulate.a = 0.0
	_hurt_frame.modulate.a = 0.0
	_hurt_from.modulate.a = 0.0
	_down_screen.hide()
	_round_result.hide()
	_score_table.hide()
	(%OrangeButton as Button).pressed.connect(team_picked.emit.bind(Team.ORANGE))
	(%BlueButton as Button).pressed.connect(team_picked.emit.bind(Team.BLUE))
	_on_player_team_changed(Team.NONE)
	_on_player_playing_changed(false)


## Asks every frame, so the table can't stay open when the window loses focus while Tab is down.
func _process(_delta: float) -> void:
	_score_table.visible = _has_team and Input.is_action_pressed("show_scores")
	# These texts would shine through the table.
	(_down_screen.get_node("Center") as Control).visible = not _score_table.visible
	(_start_screen.get_node("Center") as Control).visible = not _score_table.visible


func _on_player_team_changed(team: int) -> void:
	_has_team = team != Team.NONE
	_team_screen.visible = not _has_team
	for part: Control in get_tree().get_nodes_in_group("in_game_hud"):
		part.visible = _has_team


func _on_player_playing_changed(playing: bool) -> void:
	_playing = playing
	_start_screen.visible = _has_team and not playing
	_update_crosshair()


func _update_crosshair() -> void:
	_crosshair.visible = _playing and not _is_down


func _on_player_ammo_changed(ammo: int, reloading: bool) -> void:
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
	_score_table.fill(scores, rounds_won)


func show_round_result(winner: int, rounds_won: Dictionary[int, int]) -> void:
	(_round_banner.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Team.COLORS[winner].darkened(0.12)
	(%RoundWinner as Label).text = "%s wins the round" % Team.NAMES[winner]
	_round_score.text = "Orange %d - %d Blue" % [rounds_won[Team.ORANGE], rounds_won[Team.BLUE]]
	_round_result.show()


func hide_round_result() -> void:
	_round_result.hide()
