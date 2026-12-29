class_name Game
extends Node3D
## Puts everyone on a team once the player has picked one.


## The bots join the other team, so there is always someone to play against.
func _on_hud_team_picked(team: int) -> void:
	for bot: Enemy in get_tree().get_nodes_in_group("enemies"):
		bot.join(Team.other(team))
	# Until the next physics step, a bot still blocks the place it just left.
	# A player who starts there would be thrown across the map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	($Player as Player).join(team)
