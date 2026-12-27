extends PanelContainer
## Who this machine's player is, and what their attack and skill do right now.

const Gear := preload("res://data/gear.gd")

## Carries over between maps, like the inventory panel.
static var _open := false


func _ready() -> void:
	visible = _open


## Typing in a text field never gets this far, but a field can also have focus without typing.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("character") and not (get_viewport().gui_get_focus_owner() is LineEdit):
		_open = not _open
		visible = _open


func _process(_delta: float) -> void:
	if visible:
		$Margin/Text.text = _text()


func _text() -> String:
	var lines: Array[String] = ["Character (C)", ""]
	lines.append("Name: " + Net.local_name())
	lines.append("Level: %d" % SaveManager.level())
	lines.append("Armor: %.0f" % SaveManager.armor())
	lines.append("")
	lines.append("Current attack")
	var attack := SaveManager.attack_stats()
	lines.append(Gear.stats_text(attack) if not attack.is_empty() else "None")
	var skill := SaveManager.skill_stats()
	if not skill.is_empty():
		lines.append("\nSkill (right-click)")
		lines.append(Gear.stats_text(skill))
	return "\n".join(lines)
