class_name Game
extends Node3D
## Runs the match. The player joins the picked team, and bots fill both teams up.
##
## It is played in rounds: whoever dies stays dead until everyone on one team is dead. The other
## team then gets a point, and after a short pause everyone starts again at their own base.
## Picking a team always starts a new match, also when there is one already.

## How many are on each team, the player included.
@export_range(1, 8) var team_size: int = 5
## Seconds between the end of a round and the start of the next.
@export_range(0.5, 15.0, 0.5) var round_pause: float = 3.0

const BOT := preload("res://scenes/bot.tscn")

var rounds_won: Dictionary[int, int] = {Team.ORANGE: 0, Team.BLUE: 0}
## Everyone who takes part, in the order of the table.
var scores: Dictionary[Node3D, Score] = {}
var round_is_on := false

## Goes up with every match, so nothing left over from the last one can act in the new one.
var _match := 0
var _pause_tween: Tween

@onready var _player: Player = $Player
@onready var _hud: Hud = $HUD


func _ready() -> void:
	_player.knocked_down.connect(_on_character_knocked_down.bind(_player))


func _on_menu_quit_picked() -> void:
	get_tree().quit()


func _on_menu_name_changed() -> void:
	if scores.has(_player):
		scores[_player].name = Settings.get_shown_name()
		_show_scores()


func _on_menu_team_picked(team: int) -> void:
	_clear_match()
	_add_to_team(_player, team)
	for side: int in [Team.ORANGE, Team.BLUE]:
		for i in team_size - (1 if side == team else 0):
			var bot: Bot = BOT.instantiate()
			bot.hit.connect(_on_character_hit)
			bot.knocked_down.connect(_on_character_knocked_down.bind(bot))
			add_child(bot)
			_add_to_team(bot, side)
	_start_round()


func _clear_match() -> void:
	_match += 1
	round_is_on = false
	if _pause_tween:
		_pause_tween.kill()
	for who in scores:
		if who != _player:
			# Out of the way at once, so nobody has to start around it.
			remove_child(who)
			who.queue_free()
	scores.clear()
	rounds_won = {Team.ORANGE: 0, Team.BLUE: 0}


func _add_to_team(who: Node3D, team: int) -> void:
	var teammates := scores.values().filter(func(other: Score) -> bool: return other.team == team)
	var score := Score.new()
	score.team = team
	score.is_you = who == _player
	score.name = Settings.get_shown_name() if score.is_you else "Player %d" % (teammates.size() + 1)
	scores[who] = score
	who.join(team)


func _start_round() -> void:
	for who in scores:
		who.prepare_round()
		scores[who].is_dead = false
	_hud.hide_round_result()
	_show_scores()
	# Until the next physics step, everyone still blocks the place they just left. Someone who
	# could already bump into that would be thrown across the map.
	var this_match := _match
	await get_tree().physics_frame
	await get_tree().physics_frame
	if this_match != _match:
		return
	for who in scores:
		who.begin_round()
	round_is_on = true


func _end_round(winner: int) -> void:
	round_is_on = false
	rounds_won[winner] += 1
	_hud.show_round_result(winner, rounds_won)
	_pause_tween = create_tween()
	_pause_tween.tween_interval(round_pause)
	_pause_tween.tween_callback(_start_round)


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
	_show_scores()


func _is_beaten(team: int) -> bool:
	return scores.values().all(func(score: Score) -> bool: return score.team != team or score.is_dead)


## In the table, and as names above teammates' heads. Above an opponent, a name would give away
## where they hide.
func _show_scores() -> void:
	_hud.show_scores(scores.values(), rounds_won)
	for who in scores:
		who.name_tag.text = scores[who].name
		who.name_tag.visible = who != _player and Team.are_teammates(who, _player) and not scores[who].is_dead
