extends "res://scripts/row_panel.gd"
## The panel that F opens: a station's recipes, the Home stash, or what to recycle or delete.
## F again or walking away closes it.

const Station := preload("res://scripts/station.gd")
const Recipes := preload("res://data/recipes.gd")
const ASK_TRASH := -1 # Not a request: only shows or hides the question.

var _station: Station = null
var _trash_id := "" # The item being asked about.


func _ready() -> void:
	super()
	add_to_group("station_panel") # Stations reach it this way.


func toggle(station: Station) -> void:
	_station = null if station == _station else station
	visible = _station != null
	_trash_id = ""
	_refresh()


func close(station: Station) -> void:
	if station == _station:
		toggle(station)


func _build() -> void:
	if _station == null:
		return
	_add_text("%s (F: close)\n" % _station.prompt)
	match _station.kind:
		"stash":
			_build_stash()
		"recycle":
			_build_recycler()
		"trash":
			_build_trash()
		_:
			_build_recipes()


func _build_recipes() -> void:
	if Net.is_stash_on_map():
		_add_text("Uses your pockets, then the stash")
	for id in _station.recipes:
		var problem := SaveManager.craft_problem(id)
		var hint := "Click to make one" if problem.is_empty() else problem
		_add_row(" %s: %s" % [SaveManager.item_name(id), SaveManager.recipe_text(id)],
				_stats_text(id) + "\n\n" + hint, Net.ItemAction.CRAFT, id, not problem.is_empty())


func _build_stash() -> void:
	_add_text("In the stash")
	_add_materials(SaveManager.world.stash, "take", Net.ItemAction.TAKE)
	_add_text("\nIn your pockets")
	_add_materials(SaveManager.player.inventory, "store", Net.ItemAction.STORE)


func _build_recycler() -> void:
	_add_text("Click to take one apart")
	var any := false
	for stack: Dictionary in SaveManager.player.inventory:
		var parts: Dictionary = Recipes.salvage(stack.id)
		if not parts.is_empty():
			any = true
			_add_row("%s: gives %s" % [_stack_text(stack), SaveManager.parts_text(parts)],
					_stats_text(stack.id) + "\n\nClick to recycle one", Net.ItemAction.RECYCLE, stack.id)
	if not any:
		_add_text(" (nothing in your pockets to recycle)")


func _build_trash() -> void:
	_add_text("Deletes the whole stack for good")
	if SaveManager.player.inventory.is_empty():
		_add_text(" (your pockets are empty)")
	for stack: Dictionary in SaveManager.player.inventory:
		_add_row(_stack_text(stack), "Asks before it deletes anything", ASK_TRASH, stack.id)
		if stack.id == _trash_id:
			_add_row("     [Yes, delete all %d]" % stack.count, "This can't be undone", Net.ItemAction.TRASH, stack.id)


## The answer is a row of its own, so a double-click can't delete anything.
func _on_row_pressed(action: int, id: String) -> void:
	if action == ASK_TRASH:
		_trash_id = "" if _trash_id == id else id
		_queue_refresh()
		return
	_trash_id = ""
	super(action, id)


func _add_materials(container: Array, verb: String, action: int) -> void:
	if SaveManager.count_materials(container) == 0:
		_add_text(" (no materials)")
		return
	for stack: Dictionary in container:
		if SaveManager.is_material(stack.id):
			_add_row(_stack_text(stack), "Click to %s all\nShift+click to %s one" % [verb, verb], action, stack.id)
	_add_row(" [%s everything]" % verb.capitalize(), "All materials that fit", action, "")
