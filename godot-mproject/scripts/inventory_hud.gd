extends "res://scripts/row_panel.gd"
## Pockets, equipped gear, and what is in the Home stash.

const CHOOSE_SPOT := -1 # Not a request yet: only shows the ghost.

## Each map has its own HUD, so this carries over whether the panel was open.
static var _open := false


func _ready() -> void:
	super()
	visible = _open


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		_open = not _open
		visible = _open


func _build() -> void:
	_add_text("Inventory (Tab)")
	_add_text("\nEquipped")
	var equipped: Dictionary = SaveManager.player.equipped
	for slot: String in Gear.SLOTS:
		var id: String = equipped.get(slot, "")
		var label := " %s: " % slot.capitalize()
		if not id.is_empty():
			_add_row(label + SaveManager.item_name(id), _stats_text(id) + "\n\nClick to put away", Net.ItemAction.UNEQUIP, id)
		elif slot == "weapon":
			_add_text(label + Gear.UNARMED.name, Gear.stats_text(Gear.UNARMED))
		else:
			_add_text(label + "-")

	var sections := { "Materials": [], "Food": [], "Gear": [], "Furniture": [] }
	for stack: Dictionary in SaveManager.player.inventory:
		var section := "Furniture"
		if Gear.ALL.has(stack.id):
			section = "Gear"
		elif Materials.ALL.has(stack.id):
			section = "Food" if SaveManager.is_food(stack.id) else "Materials"
		sections[section].append(stack)
	for section: String in sections:
		if not sections[section].is_empty():
			_add_text("\n" + section)
			for stack: Dictionary in sections[section]:
				_add_stack(section, stack)

	_add_text("\nHome stash")
	for stack: Dictionary in SaveManager.world.stash:
		_add_text(_stack_text(stack), "Use the stash at Home to take it out")
	if SaveManager.world.stash.is_empty():
		_add_text(" (empty)")


func _on_row_pressed(action: int, id: String) -> void:
	if action == CHOOSE_SPOT:
		get_tree().call_group("placement", "begin", id)
	else:
		super(action, id)


func _add_stack(section: String, stack: Dictionary) -> void:
	match section:
		"Food":
			_add_row(_stack_text(stack), _stats_text(stack.id) + "\n\nClick to eat one", Net.ItemAction.EAT, stack.id)
		"Gear":
			_add_row(_stack_text(stack), _stats_text(stack.id) + "\n\nClick to equip", Net.ItemAction.EQUIP, stack.id)
		"Furniture":
			_add_row(_stack_text(stack), "Click to choose a spot for it, at Home", CHOOSE_SPOT, stack.id)
		_:
			_add_text(_stack_text(stack))
