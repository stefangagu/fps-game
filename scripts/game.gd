class_name Game
extends Node3D
## Sets up a game: the player joins the picked team, and bots fill both teams up.
## Also tells the screen when one of the player's own shots lands.

## How many are on each team, the player included.
@export_range(1, 8) var team_size: int = 5

const BOT := preload("res://scenes/bot.tscn")

@onready var _player: Player = $Player
@onready var _hud: Hud = $HUD


func _on_hud_team_picked(team: int) -> void:
	for side: int in [Team.ORANGE, Team.BLUE]:
		for i in team_size - (1 if side == team else 0):
			_add_bot(side)
	_player.join(team)


func _add_bot(team: int) -> void:
	var bot: Bot = BOT.instantiate()
	bot.hit.connect(_on_character_hit)
	bot.knocked_down.connect(_on_character_knocked_down)
	add_child(bot)
	bot.join(team)


func _on_character_hit(is_head: bool, shooter: Node3D) -> void:
	if shooter == _player:
		_hud.show_hit(is_head)


func _on_character_knocked_down(shooter: Node3D) -> void:
	if shooter == _player:
		_hud.count_knockdown()
