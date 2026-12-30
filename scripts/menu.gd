class_name Menu
extends CanvasLayer
## The menu that opens with the game, and again with Esc while playing. The team choice, the
## settings and "Are you sure?" are pages of it. The match goes on behind it.
## Only asks and tells: the connections are set up in main.tscn.

signal resumed
signal team_picked(team: int)
signal quit_picked

var _in_game := false
var _on_yes: Callable

@onready var _main_page: Control = %MainPage
@onready var _team_page: Control = %TeamPage
@onready var _settings_page: Control = %SettingsPage
@onready var _question: Control = %Question
@onready var _question_text: Label = %QuestionText
@onready var _resume_button: Button = %ResumeButton


func _ready() -> void:
	_resume_button.pressed.connect(resumed.emit)
	(%NewGameButton as Button).pressed.connect(_on_new_game_pressed)
	(%SettingsButton as Button).pressed.connect(_open.bind(_settings_page))
	(%QuitButton as Button).pressed.connect(_ask.bind("This closes the game.", quit_picked.emit))
	(%OrangeButton as Button).pressed.connect(team_picked.emit.bind(Team.ORANGE))
	(%BlueButton as Button).pressed.connect(team_picked.emit.bind(Team.BLUE))
	(%BackButton as Button).pressed.connect(_open.bind(_main_page))
	(%SettingsBackButton as Button).pressed.connect(_open.bind(_main_page))
	(%YesButton as Button).pressed.connect(_on_yes_pressed)
	(%NoButton as Button).pressed.connect(_open.bind(_main_page))
	_open(_main_page)


## Esc goes one step back, and from the first page back into the game.
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("free_mouse"):
		return
	# Or the player would hear the same key and open the menu again.
	get_viewport().set_input_as_handled()
	if not _main_page.visible:
		_open(_main_page)
	elif _in_game:
		resumed.emit()


func _on_player_team_changed(team: int) -> void:
	_in_game = team != Team.NONE


func _on_player_playing_changed(playing: bool) -> void:
	visible = not playing
	if visible:
		_open(_main_page)


## Shows this page and hides the others.
func _open(page: Control) -> void:
	for other: Control in [_main_page, _team_page, _settings_page, _question]:
		other.visible = other == page
	_resume_button.visible = _in_game


## The match only ends once a team is picked, so there is still a way back until then.
func _on_new_game_pressed() -> void:
	if _in_game:
		_ask("This ends the match you're in.", _open.bind(_team_page))
	else:
		_open(_team_page)


func _ask(text: String, on_yes: Callable) -> void:
	_question_text.text = text
	_on_yes = on_yes
	_open(_question)


func _on_yes_pressed() -> void:
	_open(_main_page)
	_on_yes.call()
