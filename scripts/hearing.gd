class_name Hearing
## Sounds that bots react to. They only care about noise from the other team.

## How far away a shot can be heard, in meters.
const SHOT := 30.0
## How far away a footstep can be heard. Crouching is silent.
const STEP := 9.0


static func alert_bots(who: Node3D, reach: float) -> void:
	for bot: Bot in who.get_tree().get_nodes_in_group("bots"):
		if not Team.are_teammates(who, bot) and bot != who \
				and bot.global_position.distance_to(who.global_position) <= reach:
			bot.hear(who.global_position)
