class_name Game
extends Node3D
## Runs the match. The player joins the picked team, and bots fill both teams up.
##
## It is played in rounds: whoever dies stays dead until everyone on one team is dead. The other
## team then gets a point, and after a short pause everyone starts again at their own base.

## How many are on each team, the player included.
@export_range(1, 8) var team_size: int = 5
## Seconds between the end of a round and the start of the next.
@export_range(0.5, 15.0, 0.5) var round_pause: float = 3.0

const BOT := preload("res://scenes/bot.tscn")

var rounds_won: Dictionary[int, int] = {Team.ORANGE: 0, Team.BLUE: 0}
## Everyone who takes part, in the order of the table.
var scores: Dictionary[Node3D, Score] = {}
var round_is_on := false

@onready var _player: Player = $Player
@onready var _hud: Hud = $HUD


func _on_hud_team_picked(team: int) -> void:
	_add_to_team(_player, team)
	for side: int in [Team.ORANGE, Team.BLUE]:
		for i in team_size - (1 if side == team else 0):
			var bot: Bot = BOT.instantiate()
			bot.hit.connect(_on_character_hit)
			add_child(bot)
			_add_to_team(bot, side)
	_start_round()


func _add_to_team(who: Node3D, team: int) -> void:
	var teammates := scores.values().filter(func(other: Score) -> bool: return other.team == team)
	var score := Score.new()
	score.name = "Player %d" % (teammates.size() + 1)
	score.team = team
	score.is_you = who == _player
	scores[who] = score
	who.knocked_down.connect(_on_character_knocked_down.bind(who))
	who.join(team)


func _start_round() -> void:
	for who in scores:
		who.prepare_round()
		scores[who].is_dead = false
	_hud.hide_round_result()
	_hud.show_scores(scores.values(), rounds_won)
	# Until the next physics step, everyone still blocks the place they just left. Someone who
	# could already bump into that would be thrown across the map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	for who in scores:
		who.begin_round()
	round_is_on = true


func _end_round(winner: int) -> void:
	round_is_on = false
	rounds_won[winner] += 1
	_hud.show_round_result(winner, rounds_won)
	var tween := create_tween()
	tween.tween_interval(round_pause)
	tween.tween_callback(_start_round)


## Only the player's own hits show on the screen.
func _on_character_hit(is_head: bool, shooter: Node3D) -> void:
	if shooter == _player:
		_hud.show_hit(is_head)


func _on_character_knocked_down(shooter: Node3D, victim: Node3D) -> void:
	if scores.has(shooter):
		scores[shooter].kills += 1
	if scores.has(victim):
		scores[victim].deaths += 1
		scores[victim].is_dead = true
		if round_is_on and _is_beaten(victim.team):
			_end_round(Team.other(victim.team))
	_hud.show_scores(scores.values(), rounds_won)


func _is_beaten(team: int) -> bool:
	return scores.values().all(func(score: Score) -> bool: return score.team != team or score.is_dead)
