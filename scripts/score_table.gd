class_name ScoreTable
extends PanelContainer
## The table that shows while Tab is held, and at the end of a match: rounds won, and everyone's
## kills and deaths.

@export var row_height: float = 32.0
@export var your_line_color := Color(1.0, 1.0, 1.0, 0.16)
@export var dead_color := Color(1.0, 0.45, 0.35)
## Who is dead right now. Of no use once the match is over.
@export var shows_dead := true

## Fits 16 of the widest letters.
const NAME_WIDTH := 290.0
const STATUS_WIDTH := 110.0
const NUMBER_WIDTH := 100.0
const GAP := 18.0

@onready var _rows: VBoxContainer = $Rows


func fill(scores: Array, rounds_won: Dictionary[int, int]) -> void:
	for row in _rows.get_children():
		row.free()
	for team: int in [Team.ORANGE, Team.BLUE]:
		var is_first := team == Team.ORANGE
		if not is_first:
			var gap := Control.new()
			gap.custom_minimum_size.y = GAP
			_rows.add_child(gap)
		var title := "%s - %d" % [Team.NAMES[team], rounds_won[team]]
		_add_row([title, "", "Kills" if is_first else "", "Deaths" if is_first else ""], Team.COLORS[team].darkened(0.12), 20)
		for score: Score in scores:
			if score.team == team:
				_add_row([score.name, "DEAD" if shows_dead and score.is_dead else "", str(score.kills), str(score.deaths)],
						your_line_color if score.is_you else Color.TRANSPARENT, 18)


func _add_row(texts: Array[String], color: Color, font_size: int) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = color
	background.set_corner_radius_all(5)
	background.content_margin_left = 14.0
	background.content_margin_right = 14.0
	var row := PanelContainer.new()
	row.custom_minimum_size.y = row_height
	row.add_theme_stylebox_override("panel", background)
	var cells := HBoxContainer.new()
	row.add_child(cells)
	var widths: Array[float] = [NAME_WIDTH, STATUS_WIDTH, NUMBER_WIDTH, NUMBER_WIDTH]
	for i in texts.size():
		var cell := Label.new()
		cell.text = texts[i]
		cell.custom_minimum_size.x = widths[i]
		cell.add_theme_font_size_override("font_size", font_size)
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if i == 0:
			# Or a very wide name would push the other columns aside.
			cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if i >= 2:
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if i == 1:
			cell.modulate = dead_color
		cells.add_child(cell)
	_rows.add_child(row)
