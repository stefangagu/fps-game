class_name Game
extends Node3D
## Runs the match. The player joins the picked team, and bots fill both teams up.
##
## It is played in rounds: whoever dies stays dead until everyone on one team is dead. The other
## team then gets a point, and after a short pause everyone starts again at their own base. When
## the time runs out first, nobody gets a point. The first team with enough points wins the match.
## When both are one point short, the next one decides: the golden round.
## A round starts with a few seconds of standing still. Weapons can be bought then, and for a while
## after. Kills and rounds earn the money for it.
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
## Seconds before a round begins. Until then nobody can move or shoot.
@export_range(0.0, 30.0, 1.0) var freeze_time: float = 5.0
## Seconds to buy something, counted from the start of the freeze time.
@export_range(0.0, 60.0, 1.0) var buy_time: float = 20.0

@export_group("Money")
@export_range(0, 20000, 50) var start_money: int = 1000
@export_range(0, 20000, 50) var win_money: int = 2000
@export_range(0, 20000, 50) var loss_money: int = 1500
## For both teams.
@export_range(0, 20000, 50) var draw_money: int = 1500
## Nobody can have more than this. In the golden round, everyone gets it.
@export_range(0, 20000, 50) var most_money: int = 8000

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
## Above zero while everyone waits for the round to begin.
var freeze_time_left := 0.0
## Above zero while there is time to buy.
var buy_time_left := 0.0

## Goes up whenever a match or round is cut short, so nothing left over from it can act later.
var _match := 0
var _pause_tween: Tween
var _everyone_is_visible := false

@onready var _player: Player = $Player
@onready var _hud: Hud = $HUD
@onready var _buy_menu: BuyMenu = $BuyMenu
@onready var _menu: Menu = $Menu


func _ready() -> void:
	_player.knocked_down.connect(_on_character_knocked_down.bind(_player))


func _physics_process(delta: float) -> void:
	if buy_time_left > 0.0:
		buy_time_left = maxf(buy_time_left - delta, 0.0)
		_buy_menu.show_time_left(buy_time_left)
		if buy_time_left == 0.0:
			_end_buying()
	if freeze_time_left > 0.0:
		freeze_time_left = maxf(freeze_time_left - delta, 0.0)
		_hud.show_freeze_time(freeze_time_left)
		if freeze_time_left == 0.0:
			_begin_round()
	elif round_is_on:
		_run_clock(delta)


func _run_clock(delta: float) -> void:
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


## Everyone has all the money they can have, with a new round to spend it in. For the test keys.
func skip_to_most_money() -> void:
	_stop_round()
	_give_everyone_most_money()
	_start_round()


## For the test keys.
func skip_to_time(seconds: float) -> void:
	if freeze_time_left > 0.0:
		_begin_round()
	if round_is_on:
		_end_buying()
		_set_everyone_visible(false)
		time_left = seconds


## Also when the round is just about to begin, or already over.
func _stop_round() -> void:
	_match += 1
	round_is_on = false
	freeze_time_left = 0.0
	_end_buying()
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
	score.money = start_money
	score.name = Settings.get_shown_name() if score.is_you else "Player %d" % (teammates.size() + 1)
	scores[who] = score
	who.join(team)


func _start_round() -> void:
	for who in scores:
		who.prepare_round()
		scores[who].is_dead = false
	time_left = round_time
	if freeze_time > 0.0:
		_hud.show_freeze_time(freeze_time)
	else:
		_hud.show_time(time_left, false)
	if _teams_at_match_point().size() == 2:
		_give_everyone_most_money()
	_announce_round()
	_show_scores()
	_show_money()
	# Until the next physics step, everyone still blocks the place they just left. Someone who
	# could already bump into that would be thrown across the map.
	var this_match := _match
	await get_tree().physics_frame
	await get_tree().physics_frame
	if this_match != _match:
		return
	if buy_time > 0.0:
		buy_time_left = buy_time
		_buy_menu.start_buying(buy_time)
	if freeze_time > 0.0:
		freeze_time_left = freeze_time
	else:
		_begin_round()


## From here on everyone can move and shoot.
func _begin_round() -> void:
	freeze_time_left = 0.0
	_buy_menu.dismiss_hint()
	_hud.show_time(time_left, false)
	for who in scores:
		who.begin_round()
	round_is_on = true


func _end_buying() -> void:
	buy_time_left = 0.0
	_buy_menu.end_buying()


func _teams_at_match_point() -> Array:
	return rounds_won.keys().filter(func(team: int) -> bool: return rounds_won[team] == rounds_to_win - 1)


func _announce_round() -> void:
	var one_short := _teams_at_match_point()
	_hud.set_next_round_is_sure(one_short.is_empty())
	_hud.hide_banner()
	if one_short.size() == 2:
		_hud.show_banner("Golden round", GOLD, MESSAGE_TIME)
	elif one_short.size() == 1:
		_hud.show_banner("Match point for %s" % Team.NAMES[one_short[0]], Team.COLORS[one_short[0]].darkened(0.12), MESSAGE_TIME)


## Without a winner it is a draw, and nobody gets a point.
func _end_round(winner: int) -> void:
	round_is_on = false
	_end_buying()
	_set_everyone_visible(false)
	var is_last := false
	if winner == Team.NONE:
		_hud.show_banner("Time's up: it's a draw", PLAIN)
	else:
		rounds_won[winner] += 1
		is_last = rounds_won[winner] == rounds_to_win
		_hud.show_banner("%s wins the %s" % [Team.NAMES[winner], "match" if is_last else "round"], Team.COLORS[winner].darkened(0.12))
	for who in scores:
		_earn(who, draw_money if winner == Team.NONE else win_money if scores[who].team == winner else loss_money)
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
		# Bots don't buy anything.
		if shooter is Player:
			_earn(shooter, shooter.weapon.kill_money)
	if scores.has(victim):
		scores[victim].deaths += 1
		scores[victim].is_dead = true
		if victim == _player:
			_buy_menu.end_buying()
		victim.set_visible_through_walls(false)
		if round_is_on and _is_beaten(victim.team):
			_end_round(Team.other(victim.team))
	_show_scores()


## The buy menu only offers what the player can have, but the game has the last word.
func _on_buy_menu_weapon_picked(which: int) -> void:
	var price: int = Weapons.look_up(which, "price")
	if buy_time_left == 0.0 or _player.is_down or price > scores[_player].money or _player.has_weapon(which):
		return
	scores[_player].money -= price
	_player.carry(which)
	_show_money()


func _earn(who: Node3D, amount: int) -> void:
	scores[who].money = mini(scores[who].money + amount, most_money)
	if who == _player:
		_show_money()


func _give_everyone_most_money() -> void:
	for score: Score in scores.values():
		score.money = most_money


func _show_money() -> void:
	_hud.show_money(scores[_player].money)
	_buy_menu.show_offers(scores[_player].money, BuyMenu.FOR_SALE.filter(_player.has_weapon))


func _is_beaten(team: int) -> bool:
	return scores.values().all(func(score: Score) -> bool: return score.team != team or score.is_dead)


## In the table, and as names above teammates' heads. Above an opponent, a name would give away
## where they hide.
func _show_scores() -> void:
	_hud.show_scores(scores.values(), rounds_won)
	for who in scores:
		who.name_tag.text = scores[who].name
		who.name_tag.visible = who != _player and Team.are_teammates(who, _player) and not scores[who].is_dead
