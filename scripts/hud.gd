class_name Hud
extends CanvasLayer
## Crosshair, hit marker, knockdown and ammo counts, and the "click to play" screen.
## Only listens: the connections are set up in main.tscn.

@export var body_hit_color := Color.WHITE
@export var head_hit_color := Color(1.0, 0.78, 0.25)
## The ammo count turns this color when it reaches low_ammo.
@export var low_ammo_color := Color(1.0, 0.45, 0.35)
@export_range(0, 50) var low_ammo: int = 3

var knockdowns := 0

var _marker_tween: Tween

@onready var _crosshair: Control = %Crosshair
@onready var _hit_marker: Control = %HitMarker
@onready var _count: Label = %Count
@onready var _ammo: Label = %Ammo
@onready var _reload_hint: Label = %ReloadHint
@onready var _start_screen: Control = %StartScreen


func _ready() -> void:
	_hit_marker.modulate.a = 0.0
	_on_player_playing_changed(false)


func _on_player_playing_changed(playing: bool) -> void:
	_start_screen.visible = not playing
	_crosshair.visible = playing


func _on_player_ammo_changed(ammo: int, reloading: bool) -> void:
	_ammo.text = str(ammo)
	_ammo.modulate = low_ammo_color if ammo <= low_ammo else Color.WHITE
	_reload_hint.visible = reloading or ammo == 0
	_reload_hint.text = "Reloading" if reloading else "Press R to reload"


func _on_target_hit(is_head: bool) -> void:
	if _marker_tween:
		_marker_tween.kill()
	_hit_marker.modulate = head_hit_color if is_head else body_hit_color
	_hit_marker.scale = Vector2.ONE * (1.5 if is_head else 1.2)
	_marker_tween = create_tween().set_parallel()
	_marker_tween.tween_property(_hit_marker, "scale", Vector2.ONE, 0.1)
	_marker_tween.tween_property(_hit_marker, "modulate:a", 0.0, 0.25).set_delay(0.1)


func _on_target_knocked_down() -> void:
	knockdowns += 1
	_count.text = str(knockdowns)
