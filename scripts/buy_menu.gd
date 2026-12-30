class_name BuyMenu
extends CanvasLayer
## What the player can buy at the start of a round, and the hint that tells how. Opens and closes
## with B, and a click or a number buys.
## Only asks and tells: the connections are set up in main.tscn, and the game does the selling.

signal opened_changed(is_open: bool)
signal weapon_picked(which: int)

@export var line_color := Color(1.0, 1.0, 1.0, 0.1)
## The line under the cursor.
@export var chosen_line_color := Color(1.0, 1.0, 1.0, 0.3)
@export var quiet_color := Color(1.0, 1.0, 1.0, 0.6)
## How much is left of the color of something the player can't buy.
@export_range(0.0, 1.0, 0.05) var gray_strength: float = 0.45

## In the order of the number keys. The Tech-9 is left out for now: add Weapons.TECH_9 to sell it.
const FOR_SALE: Array[int] = [Weapons.GLOCK, Weapons.DEAGLE, Weapons.M4, Weapons.AK_47]
const LINE_HEIGHT := 60.0
const NAME_WIDTH := 130.0
const REWARD_WIDTH := 150.0
const PRICE_WIDTH := 110.0
const GAP := 16.0
const LEFT_EDGE := 10.0
const RIGHT_EDGE := 18.0
const KEY_SIZE := 38.0
## When the menu closes by itself, a click that comes this many seconds too late does nothing.
## It was meant for the menu, and would fire the weapon.
const LATE_CLICK_TIME := 0.4

var is_open := false

var _is_buy_time := false
var _is_playing := false
var _needs_hint := false
var _late_click_time := 0.0
var _money := 0
## What the player already has.
var _owned: Array[int] = []

@onready var _hint: Control = %Hint
@onready var _panel: Control = %Panel
@onready var _lines: VBoxContainer = %Lines


func _ready() -> void:
	show_offers(0, [])
	_update_visible()


## Asks every frame, because the score table needs the same place while Tab is held.
func _process(delta: float) -> void:
	_late_click_time = maxf(_late_click_time - delta, 0.0)
	_update_visible()


## Not _unhandled_input, or the player would hear Esc first and open the other menu.
func _input(event: InputEvent) -> void:
	if _late_click_time > 0.0 and _is_playing and event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
	if not _is_buy_time or not _is_playing:
		return
	if event.is_action_pressed("buy"):
		_set_open(not is_open)
	elif is_open and event.is_action_pressed("free_mouse"):
		get_viewport().set_input_as_handled()
		_set_open(false)
	elif is_open and event is InputEventKey and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		# Or the player would also switch to another weapon.
		get_viewport().set_input_as_handled()
		var line: int = event.physical_keycode - KEY_1
		if event.pressed and not event.echo and line < FOR_SALE.size():
			_buy(FOR_SALE[line])


func _on_player_playing_changed(playing: bool) -> void:
	_is_playing = playing
	if not playing:
		_set_open(false)


func start_buying(seconds: float) -> void:
	_is_buy_time = true
	_needs_hint = true
	show_time_left(seconds)


func end_buying() -> void:
	_is_buy_time = false
	if is_open:
		_late_click_time = LATE_CLICK_TIME
		_set_open(false)


## It would only be in the way of aiming once the round is on.
func dismiss_hint() -> void:
	_needs_hint = false


func show_time_left(seconds: float) -> void:
	(%TimeLeft as Label).text = "%d s left" % ceili(seconds)


## Fills the menu in for someone with this much money, who already has these.
func show_offers(money: int, owned: Array[int]) -> void:
	_money = money
	_owned = owned
	(%BuyMoney as Label).text = Money.write(money)
	for line in _lines.get_children():
		_lines.remove_child(line)
		line.queue_free()
	for i in FOR_SALE.size():
		_add_line(i + 1, FOR_SALE[i])


func _set_open(value: bool) -> void:
	if is_open == value:
		return
	is_open = value
	_update_visible()
	opened_changed.emit(value)
	if is_open:
		# The first time, the menu only has its size after the next frame.
		await get_tree().process_frame
		await get_tree().process_frame
		_place_cursor()


## Above the weapons, so a click without aiming doesn't buy anything.
func _place_cursor() -> void:
	if is_open and Input.mouse_mode == Input.MOUSE_MODE_CONFINED:
		get_viewport().warp_mouse((%Title as Control).get_global_rect().get_center())


func _update_visible() -> void:
	var has_room := not Input.is_action_pressed("show_scores")
	_panel.visible = is_open and has_room
	# No use in sending someone to a menu where everything is too expensive. The Glock is free, but
	# nobody needs to be told about it.
	_hint.visible = _is_buy_time and _is_playing and not is_open and _needs_hint and has_room \
			and FOR_SALE.any(func(which: int) -> bool: return _can_buy(which) and Weapons.look_up(which, "price") > 0)


func _can_buy(which: int) -> bool:
	return which not in _owned and Weapons.look_up(which, "price") <= _money


func _buy(which: int) -> void:
	if not is_open or not _can_buy(which):
		return
	_needs_hint = false
	_set_open(false)
	weapon_picked.emit(which)


func _add_line(number: int, which: int) -> void:
	var line := Button.new()
	line.custom_minimum_size = Vector2(LEFT_EDGE + KEY_SIZE + NAME_WIDTH + REWARD_WIDTH + PRICE_WIDTH + GAP * 3.0 + RIGHT_EDGE, LINE_HEIGHT)
	# Or Space and Enter would buy as well.
	line.focus_mode = Control.FOCUS_NONE
	line.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	line.disabled = not _can_buy(which)
	if not line.disabled:
		line.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	line.add_theme_stylebox_override("normal", _make_box(line_color, 8))
	line.add_theme_stylebox_override("disabled", _make_box(line_color, 8))
	line.add_theme_stylebox_override("hover", _make_box(chosen_line_color, 8))
	line.add_theme_stylebox_override("pressed", _make_box(chosen_line_color, 8))
	# Deferred, because buying replaces the lines, this one included.
	line.pressed.connect(_buy.bind(which), CONNECT_DEFERRED)
	var cells := HBoxContainer.new()
	cells.add_theme_constant_override("separation", int(GAP))
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = LEFT_EDGE
	cells.offset_right = -RIGHT_EDGE
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(cells)
	cells.add_child(_make_key(str(number)))
	_add_text(cells, Weapons.look_up(which, "title"), 26, NAME_WIDTH)
	var reward := _add_text(cells, "+%s per kill" % Money.write(Weapons.look_up(which, "kill_money")), 18, REWARD_WIDTH)
	reward.modulate = quiet_color
	var cost: int = Weapons.look_up(which, "price")
	var price := _add_text(cells, "You have it" if which in _owned else Money.write(cost) if cost > 0 else "Free",
			18 if which in _owned else 26, PRICE_WIDTH)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if line.disabled:
		line.modulate.a = gray_strength
	_lines.add_child(line)


func _make_key(text: String) -> Control:
	var key := PanelContainer.new()
	key.custom_minimum_size = Vector2(KEY_SIZE, KEY_SIZE)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.add_theme_stylebox_override("panel", _make_box(Color.WHITE, 6))
	var label := _add_text(key, text, 24, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color(0.05, 0.08, 0.11))
	return key


func _make_box(color: Color, corners: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(corners)
	return box


func _add_text(parent: Control, text: String, font_size: int, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label
