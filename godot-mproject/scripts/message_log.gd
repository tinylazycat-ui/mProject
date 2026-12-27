extends TabContainer
## Scrollable messages, one tab per SaveManager.Channel, in the same order.

const MAX_LINES := 100

## Each map has its own HUD, so these carry over.
static var _history := [[], []]
static var _open_tab := 0

@onready var _logs: Array = [$General, $"Combat Log"]


func _ready() -> void:
	for channel in _logs.size():
		for i: int in _history[channel].size():
			_add_line(channel, i)
	current_tab = _open_tab
	tab_changed.connect(func(tab: int) -> void: _open_tab = tab)
	SaveManager.notified.connect(_on_notified)


func _on_notified(text: String, channel: int) -> void:
	if not is_inside_tree(): # The map is being swapped out.
		return
	var lines: Array = _history[channel]
	lines.append(text)
	_add_line(channel, lines.size() - 1)
	if lines.size() > MAX_LINES:
		lines.pop_front()
		_logs[channel].remove_paragraph(0)


## add_text() shows it as it is: names and items can't add formatting.
func _add_line(channel: int, index: int) -> void:
	if index > 0:
		_logs[channel].newline()
	_logs[channel].add_text(_history[channel][index])
