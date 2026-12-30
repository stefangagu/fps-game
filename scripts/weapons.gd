class_name Weapons
## The list of weapons: what the player sees in their hands, and what others see them hold.

enum { GLOCK, TECH_9, DEAGLE, M4, AK_47, KNIFE }
## A player has one of each at most. In the order of the number keys.
enum Slot { RIFLE, PISTOL, KNIFE }

const SLOTS: Dictionary[int, int] = {
	GLOCK: Slot.PISTOL,
	TECH_9: Slot.PISTOL,
	DEAGLE: Slot.PISTOL,
	M4: Slot.RIFLE,
	AK_47: Slot.RIFLE,
	KNIFE: Slot.KNIFE,
}

const IN_HAND: Dictionary[int, PackedScene] = {
	GLOCK: preload("res://scenes/weapons/glock.tscn"),
	TECH_9: preload("res://scenes/weapons/tech_9.tscn"),
	DEAGLE: preload("res://scenes/weapons/deagle.tscn"),
	M4: preload("res://scenes/weapons/m4.tscn"),
	AK_47: preload("res://scenes/weapons/ak_47.tscn"),
	KNIFE: preload("res://scenes/weapons/knife.tscn"),
}
const SEEN_BY_OTHERS: Dictionary[int, PackedScene] = {
	GLOCK: preload("res://scenes/weapons/glock_held.tscn"),
	TECH_9: preload("res://scenes/weapons/tech_9_held.tscn"),
	DEAGLE: preload("res://scenes/weapons/deagle_held.tscn"),
	M4: preload("res://scenes/weapons/m4_held.tscn"),
	AK_47: preload("res://scenes/weapons/ak_47_held.tscn"),
	KNIFE: preload("res://scenes/weapons/knife_held.tscn"),
}


## One of a weapon's numbers, like its price, without anyone having to hold it.
static func look_up(which: int, number: StringName) -> Variant:
	var scene := IN_HAND[which].get_state()
	for i in scene.get_node_property_count(0):
		if scene.get_node_property_name(0, i) == number:
			return scene.get_node_property_value(0, i)
	return null
