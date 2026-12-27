extends PanelContainer
## Base for HUD panels that list items as rows of text, some of them clickable. They show what
## SaveManager holds and never change it: a click only asks the host, through Net.
## Hover over a row for details. Override _build().

const Materials := preload("res://data/materials.gd")
const Gear := preload("res://data/gear.gd")
const HOVER_COLOR := Color(1, 0.85, 0.5)
const DIM_COLOR := Color(0.5, 0.5, 0.53)

var _refresh_queued := false
var _no_style := StyleBoxEmpty.new()

@onready var _rows: VBoxContainer = $Margin/Rows


func _ready() -> void:
	SaveManager.inventory_changed.connect(_queue_refresh)
	SaveManager.stash_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	pass


## Once per frame at most, and never while a row is still handling its own click.
func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_build()


func _stack_text(stack: Dictionary) -> String:
	return " %s x%d" % [SaveManager.item_name(stack.id), stack.count]


func _stats_text(id: String) -> String:
	if Gear.ALL.has(id):
		return Gear.stats_text(Gear.ALL[id])
	if SaveManager.is_food(id):
		var meal: Dictionary = Materials.ALL[id]
		return "%s\nFood: +%.0f\nHealth: +%.0f\nStamina: +%.0f" % [meal.name, meal.food, meal.health, meal.stamina]
	return SaveManager.item_name(id)


func _add_text(text: String, tooltip := "") -> void:
	var label := Label.new()
	label.text = text
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_PASS # For the tooltip. The panel stops clicks.
	label.add_theme_font_size_override("font_size", 12)
	_rows.add_child(label)


## A dim row can still be clicked: the host then says why it can't be done.
func _add_row(text: String, tooltip: String, action: int, id: String, dim := false) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS # A refresh between press and release can't lose the click.
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_color_override("font_color", DIM_COLOR if dim else Color.WHITE)
	button.add_theme_color_override("font_hover_color", DIM_COLOR if dim else HOVER_COLOR)
	for style: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(style, _no_style)
	button.pressed.connect(_on_row_pressed.bind(action, id))
	_rows.add_child(button)


func _on_row_pressed(action: int, id: String) -> void:
	Net.request_item(action, id, not Input.is_key_pressed(KEY_SHIFT))
