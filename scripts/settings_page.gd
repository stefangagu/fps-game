class_name SettingsPage
extends CenterContainer
## The settings in the menu. Every change works right away and is saved at once.

@onready var _sound: Slider = %SoundSlider
@onready var _sound_number: Label = %SoundNumber
@onready var _sensitivity: Slider = %SensitivitySlider
@onready var _sensitivity_number: Label = %SensitivityNumber
@onready var _full_screen_yes: Button = %FullScreenYes
@onready var _full_screen_no: Button = %FullScreenNo
@onready var _test_sound: AudioStreamPlayer = $TestSound


func _ready() -> void:
	Settings.load_saved()
	Settings.apply_sound()
	if Settings.full_screen:
		_apply_full_screen()
	_sound.value = Settings.sound
	_sensitivity.value = Settings.sensitivity
	_full_screen_yes.button_pressed = Settings.full_screen
	_full_screen_no.button_pressed = not Settings.full_screen
	_show_numbers()
	# Connected last, so filling in the saved choices doesn't count as a change.
	_sound.value_changed.connect(_on_sound_changed)
	_sensitivity.value_changed.connect(_on_sensitivity_changed)
	_full_screen_yes.toggled.connect(_on_full_screen_changed)


## Plays a shot, the loudest sound in the game, to hear how loud it is now.
func _on_sound_changed(value: float) -> void:
	Settings.sound = roundi(value)
	Settings.apply_sound()
	Settings.save()
	_show_numbers()
	if not _test_sound.playing:
		_test_sound.play()


func _on_sensitivity_changed(value: float) -> void:
	Settings.sensitivity = roundi(value)
	Settings.save()
	_show_numbers()


func _on_full_screen_changed(value: bool) -> void:
	Settings.full_screen = value
	Settings.save()
	_apply_full_screen()


func _show_numbers() -> void:
	_sound_number.text = str(Settings.sound)
	_sensitivity_number.text = str(Settings.sensitivity)


func _apply_full_screen() -> void:
	get_window().mode = Window.MODE_FULLSCREEN if Settings.full_screen else Window.MODE_MAXIMIZED
