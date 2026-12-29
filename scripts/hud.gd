class_name Hud
extends CanvasLayer
## Crosshair, hit marker, knockdown count and the "click to play" screen.
## Only listens: the connections are set up in main.tscn.

@export var body_hit_color := Color.WHITE
@export var head_hit_color := Color(1.0, 0.78, 0.25)

var knockdowns := 0

var _marker_tween: Tween

@onready var _crosshair: Control = %Crosshair
@onready var _hit_marker: Control = %HitMarker
@onready var _count: Label = %Count
@onready var _start_screen: Control = %StartScreen


func _ready() -> void:
	_hit_marker.modulate.a = 0.0
	_on_player_playing_changed(false)


func _on_player_playing_changed(playing: bool) -> void:
	_start_screen.visible = not playing
	_crosshair.visible = playing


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
