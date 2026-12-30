class_name Settings
## What the player chose on the settings page, kept in a file on this computer.

const MAX_NAME_LENGTH := 16
const MAX_SOUND := 100
const MIN_SENSITIVITY := 1
const MAX_SENSITIVITY := 10

## Empty for someone who doesn't want one.
static var player_name := ""
## The game asks for a name only once, also when the answer was empty.
static var has_answered_name := false
## 0 is silent.
static var sound := MAX_SOUND
static var sensitivity := 5
static var full_screen := false

## The checks use a file of their own, so they never touch the player's choices.
static var path := "user://settings.cfg"


## Without a file, or with something missing from it, the normal values are used.
static func load_saved() -> void:
	var file := ConfigFile.new()
	file.load(path)
	player_name = clean_name(str(file.get_value("settings", "name", "")))
	has_answered_name = file.has_section_key("settings", "name")
	sound = clampi(int(file.get_value("settings", "sound", MAX_SOUND)), 0, MAX_SOUND)
	sensitivity = clampi(int(file.get_value("settings", "sensitivity", 5)), MIN_SENSITIVITY, MAX_SENSITIVITY)
	full_screen = bool(file.get_value("settings", "full_screen", false))


static func save() -> void:
	var file := ConfigFile.new()
	if has_answered_name:
		file.set_value("settings", "name", player_name)
	file.set_value("settings", "sound", sound)
	file.set_value("settings", "sensitivity", sensitivity)
	file.set_value("settings", "full_screen", full_screen)
	file.save(path)


static func change_name(text: String) -> void:
	player_name = clean_name(text)
	has_answered_name = true
	save()


## The name everyone sees.
static func get_shown_name() -> String:
	return player_name if player_name else "Player 1"


static func clean_name(text: String) -> String:
	return text.strip_escapes().strip_edges().left(MAX_NAME_LENGTH).strip_edges()


## Squared, because ears hear it that way: 50 sounds about half as loud as 100.
static func apply_sound() -> void:
	AudioServer.set_bus_volume_linear(0, pow(sound / float(MAX_SOUND), 2.0))
	AudioServer.set_bus_mute(0, sound == 0)
