class_name BuyMenu
extends CanvasLayer
## What the player can buy before a round begins, and the hint that tells how. Opens and closes
## with B, and a number buys. The mouse stays free to look around.
## Only asks and tells: the connections are set up in main.tscn, and the game does the selling.

signal opened_changed(is_open: bool)
signal weapon_picked(which: int)

@export var line_color := Color(1.0, 1.0, 1.0, 0.1)
@export var quiet_color := Color(1.0, 1.0, 1.0, 0.6)
## How much is left of the color of something the player can't buy.
@export_range(0.0, 1.0, 0.05) var gray_strength: float = 0.45

## In the order of the number keys. The Tech-9 is left out for now: add Weapons.TECH_9 to sell it.
const FOR_SALE: Array[int] = [Weapons.DEAGLE, Weapons.M4, Weapons.AK_47]
const LINE_HEIGHT := 60.0
const NAME_WIDTH := 130.0
const REWARD_WIDTH := 150.0
const PRICE_WIDTH := 110.0

var is_open := false

var _is_buy_time := false
var _is_playing := false
## The hint has done its job once something was bought.
var _has_bought := false
var _money := 0
var _carried := Weapons.GLOCK

@onready var _hint: Control = %Hint
@onready var _panel: Control = %Panel
@onready var _lines: VBoxContainer = %Lines


func _ready() -> void:
	show_offers(0, Weapons.GLOCK)
	_update_visible()


## Asks every frame, because the score table needs the same place while Tab is held.
func _process(_delta: float) -> void:
	_update_visible()


## Not _unhandled_input, or the player would hear Esc first and open the other menu.
func _input(event: InputEvent) -> void:
	if not _is_buy_time or not _is_playing:
		return
	if event.is_action_pressed("buy"):
		_set_open(not is_open)
	elif is_open and event.is_action_pressed("free_mouse"):
		get_viewport().set_input_as_handled()
		_set_open(false)
	elif is_open and event is InputEventKey and event.pressed and not event.echo:
		var line: int = event.physical_keycode - KEY_1
		if line >= 0 and line < FOR_SALE.size() and _can_buy(FOR_SALE[line]):
			_has_bought = true
			_set_open(false)
			weapon_picked.emit(FOR_SALE[line])


func _on_player_playing_changed(playing: bool) -> void:
	_is_playing = playing
	if not playing:
		_set_open(false)


func start_buying() -> void:
	_is_buy_time = true
	_has_bought = false


func end_buying() -> void:
	_is_buy_time = false
	_set_open(false)


## Fills the menu in for someone with this much money, who already has a weapon.
func show_offers(money: int, carried: int) -> void:
	_money = money
	_carried = carried
	(%BuyMoney as Label).text = Money.write(money)
	for line in _lines.get_children():
		line.free()
	for i in FOR_SALE.size():
		_add_line(i + 1, FOR_SALE[i])


func _set_open(value: bool) -> void:
	if is_open == value:
		return
	is_open = value
	_update_visible()
	opened_changed.emit(value)


func _update_visible() -> void:
	var has_room := not Input.is_action_pressed("show_scores")
	_panel.visible = is_open and has_room
	# No use in sending someone to a menu where everything is too expensive.
	_hint.visible = _is_buy_time and _is_playing and not is_open and not _has_bought and has_room \
			and FOR_SALE.any(_can_buy)


func _can_buy(which: int) -> bool:
	return which != _carried and Weapons.look_up(which, "price") <= _money


func _add_line(number: int, which: int) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = line_color
	background.set_corner_radius_all(8)
	background.content_margin_left = 10.0
	background.content_margin_right = 18.0
	var line := PanelContainer.new()
	line.custom_minimum_size.y = LINE_HEIGHT
	line.add_theme_stylebox_override("panel", background)
	var cells := HBoxContainer.new()
	cells.add_theme_constant_override("separation", 16)
	line.add_child(cells)
	cells.add_child(_make_key(str(number)))
	_add_text(cells, Weapons.look_up(which, "title"), 26, NAME_WIDTH)
	var reward := _add_text(cells, "+%s per kill" % Money.write(Weapons.look_up(which, "kill_money")), 18, REWARD_WIDTH)
	reward.modulate = quiet_color
	var price := _add_text(cells, "You have it" if which == _carried else Money.write(Weapons.look_up(which, "price")),
			18 if which == _carried else 26, PRICE_WIDTH)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if not _can_buy(which):
		line.modulate.a = gray_strength
	_lines.add_child(line)


func _make_key(text: String) -> Control:
	var background := StyleBoxFlat.new()
	background.bg_color = Color.WHITE
	background.set_corner_radius_all(6)
	var key := PanelContainer.new()
	key.custom_minimum_size = Vector2(38.0, 38.0)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.add_theme_stylebox_override("panel", background)
	var label := _add_text(key, text, 24, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color(0.05, 0.08, 0.11))
	return key


func _add_text(parent: Control, text: String, font_size: int, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
