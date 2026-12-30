class_name StartSpots
## Finds a place in a team's base to start or come back at.

## Meters to keep from the other team, if there is such a spot.
const FROM_OPPONENTS := 6.0
## Meters to keep from everyone, so nobody ends up inside someone else.
const FROM_ANYONE := 1.0


## A random free spot in the base of `who`'s team. Returns null without a team or a base.
static func pick(who: Node3D) -> Node3D:
	if who.team == Team.NONE:
		return null
	var spots := who.get_tree().get_nodes_in_group(Team.BASES[who.team])
	if spots.is_empty():
		return null
	for from_opponents: float in [FROM_OPPONENTS, FROM_ANYONE]:
		var free := spots.filter(func(spot: Node3D) -> bool: return _is_clear(who, spot, from_opponents))
		if not free.is_empty():
			return free.pick_random()
	return spots.pick_random()


static func _is_clear(who: Node3D, spot: Node3D, from_opponents: float) -> bool:
	return who.get_tree().get_nodes_in_group("characters").all(func(other: Node3D) -> bool:
		var room := FROM_ANYONE if Team.are_teammates(who, other) else from_opponents
		return other == who or other.global_position.distance_to(spot.global_position) >= room)
