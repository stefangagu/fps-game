class_name Settings
## What the player chose on the settings page, kept in a file on this computer.

const MAX_SOUND := 100
const MIN_SENSITIVITY := 1
const MAX_SENSITIVITY := 10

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
	sound = clampi(int(file.get_value("settings", "sound", MAX_SOUND)), 0, MAX_SOUND)
	sensitivity = clampi(int(file.get_value("settings", "sensitivity", 5)), MIN_SENSITIVITY, MAX_SENSITIVITY)
	full_screen = bool(file.get_value("settings", "full_screen", false))


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("settings", "sound", sound)
	file.set_value("settings", "sensitivity", sensitivity)
	file.set_value("settings", "full_screen", full_screen)
	file.save(path)


## Squared, because ears hear it that way: 50 sounds about half as loud as 100.
static func apply_sound() -> void:
	AudioServer.set_bus_volume_linear(0, pow(sound / float(MAX_SOUND), 2.0))
	AudioServer.set_bus_mute(0, sound == 0)
