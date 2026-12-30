class_name Menu
extends CanvasLayer
## The menu that opens with the game, and again with Esc while playing. The team choice and
## "Are you sure?" are part of it. The match goes on behind it.
## Only asks and tells: the connections are set up in main.tscn.

signal resumed
signal team_picked(team: int)
signal quit_picked

var _in_game := false
var _on_yes: Callable

@onready var _main_page: Control = %MainPage
@onready var _team_page: Control = %TeamPage
@onready var _question: Control = %Question
@onready var _question_text: Label = %QuestionText
@onready var _resume_button: Button = %ResumeButton


func _ready() -> void:
	_resume_button.pressed.connect(resumed.emit)
	(%NewGameButton as Button).pressed.connect(_on_new_game_pressed)
	(%QuitButton as Button).pressed.connect(_ask.bind("This closes the game.", quit_picked.emit))
	(%OrangeButton as Button).pressed.connect(team_picked.emit.bind(Team.ORANGE))
	(%BlueButton as Button).pressed.connect(team_picked.emit.bind(Team.BLUE))
	(%BackButton as Button).pressed.connect(_show_main_page)
	(%YesButton as Button).pressed.connect(_on_yes_pressed)
	(%NoButton as Button).pressed.connect(_show_main_page)
	_show_main_page()


## Esc goes one step back, and from the first page back into the game.
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("free_mouse"):
		return
	# Or the player would hear the same key and open the menu again.
	get_viewport().set_input_as_handled()
	if _question.visible or _team_page.visible:
		_show_main_page()
	elif _in_game:
		resumed.emit()


func _on_player_team_changed(team: int) -> void:
	_in_game = team != Team.NONE


func _on_player_playing_changed(playing: bool) -> void:
	visible = not playing
	if visible:
		_show_main_page()


func _show_main_page() -> void:
	_resume_button.visible = _in_game
	_main_page.show()
	_team_page.hide()
	_question.hide()


func _show_team_page() -> void:
	_main_page.hide()
	_team_page.show()


## The match only ends once a team is picked, so there is still a way back until then.
func _on_new_game_pressed() -> void:
	if _in_game:
		_ask("This ends the match you're in.", _show_team_page)
	else:
		_show_team_page()


## The page behind it is hidden, or parts of it would stick out around the question.
func _ask(text: String, on_yes: Callable) -> void:
	_question_text.text = text
	_on_yes = on_yes
	_main_page.hide()
	_question.show()


func _on_yes_pressed() -> void:
	_show_main_page()
	_on_yes.call()
