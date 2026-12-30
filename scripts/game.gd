class_name Game
extends Node3D
## Runs the match. The player joins the picked team, and bots fill both teams up.
##
## It is played in rounds: whoever dies stays dead until everyone on one team is dead. The other
## team then gets a point, and after a short pause everyone starts again at their own base. When
## the time runs out first, nobody gets a point. The first team with enough points wins the match.
## When both are one point short, the next one decides: the golden round.
## Picking a team always starts a new match, also when there is one already.

## How many are on each team, the player included.
@export_range(1, 8) var team_size: int = 5
## Seconds between the end of a round and the start of the next.
@export_range(0.5, 15.0, 0.5) var round_pause: float = 3.0
@export_range(1, 50) var rounds_to_win: int = 11
## The longest a round can take, in seconds.
@export_range(10.0, 600.0, 5.0) var round_time: float = 60.0
## For this many seconds at the end of a round, everyone can be seen through walls. That way,
## nobody can save the round by hiding.
@export_range(0.0, 60.0, 1.0) var reveal_time: float = 15.0

const BOT := preload("res://scenes/bot.tscn")
## How long a message at the start of a round, or about being visible, stays on the screen.
const MESSAGE_TIME := 3.0
const GOLD := Color(0.74, 0.52, 0.08)
const PLAIN := Color(0.17, 0.25, 0.33)

var rounds_won: Dictionary[int, int] = {Team.ORANGE: 0, Team.BLUE: 0}
## Everyone who takes part, in the order of the table.
var scores: Dictionary[Node3D, Score] = {}
var round_is_on := false
var time_left := 0.0

## Goes up whenever a match or round is cut short, so nothing left over from it can act later.
var _match := 0
var _pause_tween: Tween
var _everyone_is_visible := false

@onready var _player: Player = $Player
@onready var _hud: Hud = $HUD
@onready var _menu: Menu = $Menu


func _ready() -> void:
	_player.knocked_down.connect(_on_character_knocked_down.bind(_player))


func _physics_process(delta: float) -> void:
	if not round_is_on:
		return
	var second := ceili(time_left)
	time_left = maxf(time_left - delta, 0.0)
	_hud.show_time(time_left, time_left <= reveal_time)
	if time_left == 0.0:
		_end_round(Team.NONE)
	elif time_left <= reveal_time and ceili(time_left) != second:
		if not _everyone_is_visible:
			_hud.show_banner("Everyone is visible", PLAIN, MESSAGE_TIME)
			_set_everyone_visible(true)
		_send_bots_to_opponents()


func _on_menu_quit_picked() -> void:
	get_tree().quit()


func _on_menu_name_changed() -> void:
	if scores.has(_player):
		scores[_player].name = Settings.get_shown_name()
		_show_scores()


## The same teams again, from zero.
func _on_menu_play_again_picked() -> void:
	_on_menu_team_picked(_player.team)


func _on_menu_match_left() -> void:
	_clear_match()
	_player.leave_team()


func _on_menu_team_picked(team: int) -> void:
	_clear_match()
	_hud.show()
	_add_to_team(_player, team)
	for side: int in [Team.ORANGE, Team.BLUE]:
		for i in team_size - (1 if side == team else 0):
			var bot: Bot = BOT.instantiate()
			bot.hit.connect(_on_character_hit)
			bot.knocked_down.connect(_on_character_knocked_down.bind(bot))
			add_child(bot)
			_add_to_team(bot, side)
	_start_round()


## Goes on from this score, with a new round right away. For the test keys.
func skip_to_score(new_rounds_won: Dictionary[int, int]) -> void:
	_stop_round()
	rounds_won = new_rounds_won
	_start_round()


## For the test keys.
func skip_to_time(seconds: float) -> void:
	if round_is_on:
		_set_everyone_visible(false)
		time_left = seconds


## Also when the round is just about to begin, or already over.
func _stop_round() -> void:
	_match += 1
	round_is_on = false
	_set_everyone_visible(false)
	if _pause_tween:
		_pause_tween.kill()


func _clear_match() -> void:
	_stop_round()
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
	time_left = round_time
	_hud.show_time(time_left, false)
	_announce_round()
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


func _announce_round() -> void:
	var one_short := rounds_won.keys().filter(func(team: int) -> bool: return rounds_won[team] == rounds_to_win - 1)
	_hud.set_next_round_is_sure(one_short.is_empty())
	_hud.hide_banner()
	if one_short.size() == 2:
		_hud.show_banner("Golden round", GOLD, MESSAGE_TIME)
	elif one_short.size() == 1:
		_hud.show_banner("Match point for %s" % Team.NAMES[one_short[0]], Team.COLORS[one_short[0]].darkened(0.12), MESSAGE_TIME)


## Without a winner it is a draw, and nobody gets a point.
func _end_round(winner: int) -> void:
	round_is_on = false
	_set_everyone_visible(false)
	var is_last := false
	if winner == Team.NONE:
		_hud.show_banner("Time's up: it's a draw", PLAIN)
	else:
		rounds_won[winner] += 1
		is_last = rounds_won[winner] == rounds_to_win
		_hud.show_banner("%s wins the %s" % [Team.NAMES[winner], "match" if is_last else "round"], Team.COLORS[winner].darkened(0.12))
	_pause_tween = create_tween()
	_pause_tween.tween_interval(round_pause)
	_pause_tween.tween_callback(_end_match.bind(winner) if is_last else _start_round)


## The menu takes over from here. Whoever is still alive just walks around behind it.
func _end_match(winner: int) -> void:
	_hud.hide()
	_player.set_playing(false)
	_menu.show_match_result(winner, scores.values(), rounds_won)


## The player's own body isn't on their screen, so there is nothing to show through walls either.
func _set_everyone_visible(value: bool) -> void:
	_everyone_is_visible = value
	for who in scores:
		who.set_visible_through_walls(value and who != _player and not scores[who].is_dead)


## Bots know where everyone is as well, or hiding from them would still work.
func _send_bots_to_opponents() -> void:
	for bot: Node3D in scores:
		if bot is not Bot:
			continue
		var nearest: Node3D = null
		for who in scores:
			if scores[who].team != scores[bot].team and who.is_in_play() and (nearest == null
					or bot.global_position.distance_to(who.global_position) < bot.global_position.distance_to(nearest.global_position)):
				nearest = who
		if nearest:
			bot.hear(nearest.global_position)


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
		victim.set_visible_through_walls(false)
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
