extends PanelContainer
## Read-only inventory overlay. It shows what SaveManager holds and never changes it.

const Materials := preload("res://data/materials.gd")
const Gear := preload("res://data/gear.gd")

## Each map has its own HUD, so this carries over whether the panel was open.
static var _open := false

@onready var _list: Label = $Margin/List


func _ready() -> void:
	visible = _open
	SaveManager.inventory_changed.connect(_refresh)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		_open = not _open
		visible = _open


func _refresh() -> void:
	var sections := { "Materials": [], "Food": [], "Gear": [], "Furniture": [] }
	for id: String in SaveManager.player.equipped.values():
		sections["Gear"].append("%s (equipped)" % SaveManager.item_name(id))
	for stack: Dictionary in SaveManager.player.inventory:
		var section := "Furniture"
		if Gear.ALL.has(stack.id):
			section = "Gear"
		elif Materials.ALL.has(stack.id):
			section = "Food" if Materials.ALL[stack.id].type == "food" else "Materials"
		sections[section].append("%s x%d" % [SaveManager.item_name(stack.id), stack.count])

	var lines := ["Inventory (Tab)"]
	for section: String in sections:
		if not sections[section].is_empty():
			lines.append("")
			lines.append(section)
			for entry: String in sections[section]:
				lines.append(" " + entry)
	_list.text = "\n".join(lines)
