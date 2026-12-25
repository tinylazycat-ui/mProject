extends PanelContainer
## Pickup and event log. Newest line at the bottom; hides after a quiet spell.

const MAX_LINES := 8

var _lines: Array[String] = []

@onready var _label: Label = $Margin/Log
@onready var _hide_timer: Timer = $HideTimer


func _ready() -> void:
	SaveManager.notified.connect(_on_notified)
	_hide_timer.timeout.connect(_clear)
	_clear()


func _on_notified(text: String) -> void:
	if not is_inside_tree(): # The map is being swapped out.
		return
	_lines.append(text)
	if _lines.size() > MAX_LINES:
		_lines.pop_front()
	_label.text = "\n".join(_lines)
	show()
	_hide_timer.start()


func _clear() -> void:
	_lines.clear()
	hide()
