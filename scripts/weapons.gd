class_name Weapons
## The list of weapons: what the player sees in their hands, and what others see them hold.

enum { GLOCK, TECH_9, DEAGLE, M4, AK_47 }

const IN_HAND: Dictionary[int, PackedScene] = {
	GLOCK: preload("res://scenes/weapons/glock.tscn"),
	TECH_9: preload("res://scenes/weapons/tech_9.tscn"),
	DEAGLE: preload("res://scenes/weapons/deagle.tscn"),
	M4: preload("res://scenes/weapons/m4.tscn"),
	AK_47: preload("res://scenes/weapons/ak_47.tscn"),
}
const SEEN_BY_OTHERS: Dictionary[int, PackedScene] = {
	GLOCK: preload("res://scenes/weapons/glock_held.tscn"),
	TECH_9: preload("res://scenes/weapons/tech_9_held.tscn"),
	DEAGLE: preload("res://scenes/weapons/deagle_held.tscn"),
	M4: preload("res://scenes/weapons/m4_held.tscn"),
	AK_47: preload("res://scenes/weapons/ak_47_held.tscn"),
}
