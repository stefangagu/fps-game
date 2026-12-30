class_name TestKeys
extends Node
## Shortcuts for trying things out while making the game. They aren't in the version for others.
##   F9   10-9 for the other team, in a new round
##   F10  20 seconds left on the clock
##   1-5  Glock, Tech-9, Deagle, M4, AK-47

const SECONDS_LEFT := 20.0

@onready var _game: Game = get_parent()
@onready var _player: Player = $"../Player"


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()


## Not in the menu, so there is always a match to change.
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not _player.playing or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F9:
			_game.skip_to_score({
				_player.team: _game.rounds_to_win - 2,
				Team.other(_player.team): _game.rounds_to_win - 1,
			})
		KEY_F10:
			_game.skip_to_time(SECONDS_LEFT)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if not _player.is_down:
				_player.carry(key.keycode - KEY_1)
