class_name Menu
extends CanvasLayer
## The menu that opens with the game, and again with Esc while playing. Asking for a name, the
## team choice, the settings, "Are you sure?" and the result of a match are pages of it. The
## match goes on behind it.
## Only asks and tells: the connections are set up in main.tscn.

signal resumed
signal team_picked(team: int)
signal play_again_picked
## Sent when the player goes back to the first page after a match.
signal match_left
signal quit_picked
signal name_changed

var _in_game := false
var _on_yes: Callable

@onready var _main_page: Control = %MainPage
@onready var _name_page: Control = %NamePage
@onready var _name_field: LineEdit = %NameField
@onready var _team_page: Control = %TeamPage
@onready var _settings_page: SettingsPage = %SettingsPage
@onready var _end_page: Control = %EndPage
@onready var _question: Control = %Question
@onready var _question_text: Label = %QuestionText
@onready var _resume_button: Button = %ResumeButton


func _ready() -> void:
	_resume_button.pressed.connect(resumed.emit)
	(%NewGameButton as Button).pressed.connect(_on_new_game_pressed)
	(%SettingsButton as Button).pressed.connect(_open.bind(_settings_page))
	(%QuitButton as Button).pressed.connect(_ask.bind("This closes the game.", quit_picked.emit))
	_name_field.max_length = Settings.MAX_NAME_LENGTH
	_name_field.text_submitted.connect(_on_name_given.unbind(1))
	(%NameContinueButton as Button).pressed.connect(_on_name_given)
	(%NameBackButton as Button).pressed.connect(_open.bind(_main_page))
	_settings_page.name_changed.connect(name_changed.emit)
	(%OrangeButton as Button).pressed.connect(team_picked.emit.bind(Team.ORANGE))
	(%BlueButton as Button).pressed.connect(team_picked.emit.bind(Team.BLUE))
	(%BackButton as Button).pressed.connect(_open.bind(_main_page))
	(%SettingsBackButton as Button).pressed.connect(_open.bind(_main_page))
	(%PlayAgainButton as Button).pressed.connect(play_again_picked.emit)
	(%MainMenuButton as Button).pressed.connect(_leave_match)
	(%YesButton as Button).pressed.connect(_on_yes_pressed)
	(%NoButton as Button).pressed.connect(_open.bind(_main_page))
	_open(_main_page)


## Esc goes one step back, and from the first page back into the game.
## Not _unhandled_input, because a name field would keep the first Esc for itself.
func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("free_mouse"):
		return
	# Or the player would hear the same key and open the menu again.
	get_viewport().set_input_as_handled()
	if _end_page.visible:
		_leave_match()
	elif not _main_page.visible:
		_open(_main_page)
	elif _in_game:
		resumed.emit()


func _on_player_team_changed(team: int) -> void:
	_in_game = team != Team.NONE


func _on_player_playing_changed(playing: bool) -> void:
	visible = not playing
	if visible:
		_open(_main_page)


## The match is over, so there is nothing to go back to.
func show_match_result(winner: int, scores: Array, rounds_won: Dictionary[int, int]) -> void:
	_in_game = false
	(%EndTitle as Label).text = "%s wins %d - %d" % [Team.NAMES[winner], rounds_won[winner], rounds_won[Team.other(winner)]]
	(%EndTable as ScoreTable).fill(scores, rounds_won)
	_open(_end_page)


func _leave_match() -> void:
	match_left.emit()
	_open(_main_page)


## Shows this page and hides the others.
func _open(page: Control) -> void:
	for other: Control in [_main_page, _name_page, _team_page, _settings_page, _end_page, _question]:
		other.visible = other == page
	_resume_button.visible = _in_game
	# The table needs the room.
	(%Controls as Control).visible = page != _end_page


## The match only ends once a team is picked, so there is still a way back until then.
func _on_new_game_pressed() -> void:
	if _in_game:
		_ask("This ends the match you're in.", _start_new_game)
	else:
		_start_new_game()


## The name comes first, but only for someone who was never asked.
func _start_new_game() -> void:
	if Settings.has_answered_name:
		_open(_team_page)
	else:
		_open(_name_page)
		_name_field.edit()


func _on_name_given() -> void:
	Settings.change_name(_name_field.text)
	name_changed.emit()
	_open(_team_page)


func _ask(text: String, on_yes: Callable) -> void:
	_question_text.text = text
	_on_yes = on_yes
	_open(_question)


func _on_yes_pressed() -> void:
	_open(_main_page)
	_on_yes.call()
