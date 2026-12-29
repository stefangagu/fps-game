class_name StartSpots
## Finds a place in a base to start or come back at.


## A random spot from `base`, away from everyone else if there is one. `clearance` says how
## many meters to keep from each group, for example {"enemies": 6.0}. Returns null without a base.
static func pick(who: Node3D, base: StringName, clearance: Dictionary[StringName, float]) -> Node3D:
	var spots := who.get_tree().get_nodes_in_group(base)
	if spots.is_empty():
		return null
	var free := spots.filter(func(spot: Node3D) -> bool: return _is_clear(who, spot, clearance))
	return (spots if free.is_empty() else free).pick_random()


static func _is_clear(who: Node3D, spot: Node3D, clearance: Dictionary[StringName, float]) -> bool:
	for group in clearance:
		for other: Node3D in who.get_tree().get_nodes_in_group(group):
			if other != who and other.global_position.distance_to(spot.global_position) < clearance[group]:
				return false
	return true
