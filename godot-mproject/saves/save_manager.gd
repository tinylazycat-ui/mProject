extends Node
## Autoload "SaveManager". Keeps two separate saves:
## - player: skills, gems, gear, inventory. Travels with the player into other worlds.
## - world: story and placed furniture. Belongs to whoever hosts the world.
## Also the one place that changes them: items, crafting, and story progress. UI only reads.
## The functions that change them do nothing unless this is the server (always, in single-player).
## Files are plain JSON, and everything read from disk is checked before use.

signal notified(text: String)
signal story_changed
signal inventory_changed
## For anything outside the maps that holds run state (autoloads): clear it here.
signal progress_reset

const Skills := preload("res://data/skills.gd")
const SkillGems := preload("res://data/skill_gems.gd")
const Gear := preload("res://data/gear.gd")
const Furniture := preload("res://data/furniture.gd")
const Materials := preload("res://data/materials.gd")
const Recipes := preload("res://data/recipes.gd")
const Story := preload("res://data/story.gd")

const PLAYER_PATH := "user://player.json"
const WORLD_PATH := "user://world.json"
const HOME_MAP := "res://scenes/home.tscn"
const VERSION := 1
const MAX_FILE_BYTES := 1024 * 1024
const MAX_XP := 1_000_000_000
const MAX_STACKS := 200
const MAX_STACK_COUNT := 999
const LAST_STORY_STEP := 3
## Everything that can be in the inventory.
const ITEM_SETS := [Materials.ALL, Gear.ALL, Furniture.ALL]

var player := new_player()
var world := new_world()


func _ready() -> void:
	load_all()


func load_all() -> void:
	player = _clean_player(_read(PLAYER_PATH))
	world = _clean_world(_read(WORLD_PATH))


## Returns true if both files were written.
func save_all() -> bool:
	var player_saved := _write(PLAYER_PATH, player)
	var world_saved := _write(WORLD_PATH, world)
	return player_saved and world_saved


## Erases the player and world saves and starts over at Home's spawn point, as a new game.
## Can't be undone, so ask first.
func reset_progress() -> void:
	if multiplayer.is_server():
		# Deferred: the old map can't be removed in the middle of its own button press.
		_reset_now.call_deferred()


## The old map goes first, so nothing on it can write to the new save or change maps.
func _reset_now() -> void:
	get_tree().unload_current_scene()
	player = new_player()
	world = new_world()
	var saved := save_all()
	progress_reset.emit()
	# Announce it once Home is up, because the message log is part of the map.
	var announce := notify.bind("Progress reset." if saved else "Progress reset, but it could not be saved.")
	if not get_tree().scene_changed.is_connected(announce):
		get_tree().scene_changed.connect(announce, CONNECT_ONE_SHOT)
	get_tree().change_scene_to_file(HOME_MAP)


## Short feedback for the player: shown on the HUD and printed to the console.
func notify(text: String) -> void:
	print(text)
	notified.emit(text)


func item_count(id: String) -> int:
	for stack: Dictionary in player.inventory:
		if stack.id == id:
			return stack.count
	return 0


## Not saved until the next story flag, craft, or portal. Until then, quitting loses the
## item, but its pickup is back too.
func add_item(id: String, count: int) -> void:
	if not multiplayer.is_server():
		return
	notify("+%d %s" % [count, item_name(id)])
	for stack: Dictionary in player.inventory:
		if stack.id == id:
			stack.count = mini(stack.count + count, MAX_STACK_COUNT)
			inventory_changed.emit()
			return
	player.inventory.append({ "id": id, "count": mini(count, MAX_STACK_COUNT) })
	inventory_changed.emit()


## For anything picked up off the floor, drops included. Also completes a matching objective.
func collect_item(id: String, count: int) -> void:
	add_item(id, count)
	var flag := "gathered_" + id
	if _is_story_flag(flag):
		set_story_flag(flag)


## Returns false, and removes nothing, if there aren't enough.
func remove_item(id: String, count: int) -> bool:
	if not multiplayer.is_server():
		return false
	for stack: Dictionary in player.inventory:
		if stack.id == id and stack.count >= count:
			stack.count -= count
			if stack.count == 0:
				player.inventory.erase(stack)
			inventory_changed.emit()
			return true
	return false


## Returns false, and uses nothing, if ingredients are missing.
func craft(id: String) -> bool:
	if not multiplayer.is_server():
		return false
	var recipe: Dictionary = Recipes.ALL[id]
	for ingredient: String in recipe.ingredients:
		if item_count(ingredient) < recipe.ingredients[ingredient]:
			return false
	for ingredient: String in recipe.ingredients:
		remove_item(ingredient, recipe.ingredients[ingredient])
	add_item(id, 1)
	if not set_story_flag(recipe.story_flag):
		save_all()
	return true


## Records an objective, moves the story on if its step is done, and saves.
## Returns false if it was already set or isn't a real objective.
func set_story_flag(flag: String) -> bool:
	if not multiplayer.is_server() or not _is_story_flag(flag):
		return false
	var story: Dictionary = world.story
	if flag in story.flags:
		return false
	story.flags.append(flag)
	while not story.completed and _step_done(story):
		notify("Step %d complete" % story.step)
		if story.step == LAST_STORY_STEP:
			story.completed = true
		else:
			story.step += 1
	save_all()
	story_changed.emit()
	return true


static func _is_story_flag(flag: String) -> bool:
	for step: Dictionary in Story.STEPS.values():
		if step.flags.has(flag):
			return true
	return false


static func _step_done(story: Dictionary) -> bool:
	for flag: String in Story.STEPS[story.step].flags:
		if flag not in story.flags:
			return false
	return true


static func item_name(id: String) -> String:
	for items: Dictionary in ITEM_SETS:
		if items.has(id):
			return items[id].name
	return id


## For example: "Pickaxe needs 1 Wood, 2 Stone".
static func recipe_text(id: String) -> String:
	var parts: Array[String] = []
	for ingredient: String in Recipes.ALL[id].ingredients:
		parts.append("%d %s" % [Recipes.ALL[id].ingredients[ingredient], item_name(ingredient)])
	return "%s needs %s" % [item_name(id), ", ".join(parts)]


static func new_player() -> Dictionary:
	return {
		"version": VERSION,
		"skills": {}, # Skill ID -> XP.
		"gems": ["slash"], # Owned gem IDs.
		"equipped": { "weapon": "wooden_sword" }, # Slot -> gear ID.
		"inventory": [{ "id": "wooden_chair", "count": 1 }], # Materials, food, unequipped gear, unplaced furniture.
	}


static func new_world() -> Dictionary:
	return {
		"version": VERSION,
		"story": { "step": 1, "flags": [], "completed": false }, # Flag IDs are in data/story.gd.
		"furniture": [], # Placed furniture. Always empty until placement is built.
	}


static func _clean_player(raw: Dictionary) -> Dictionary:
	var clean := new_player()
	if raw.is_empty():
		return clean

	if raw.get("skills") is Dictionary:
		for id: Variant in raw.skills:
			if _known(id, Skills.ALL):
				clean.skills[id] = _to_int(raw.skills[id], 0, 0, MAX_XP)
	if raw.get("gems") is Array:
		clean.gems = []
		for id: Variant in raw.gems.slice(0, MAX_STACKS):
			if _known(id, SkillGems.ALL):
				clean.gems.append(id)
	if raw.get("equipped") is Dictionary:
		clean.equipped = {}
		for slot: String in Gear.SLOTS:
			var id: Variant = raw.equipped.get(slot)
			if id != null and _known(id, Gear.ALL) and Gear.ALL[id].slot == slot:
				clean.equipped[slot] = id
	if raw.get("inventory") is Array:
		clean.inventory = []
		for stack: Variant in raw.inventory.slice(0, MAX_STACKS):
			if stack is Dictionary and _known_item(stack.get("id")):
				var count := _to_int(stack.get("count"), 0, 0, MAX_STACK_COUNT)
				if count > 0:
					clean.inventory.append({ "id": stack.id, "count": count })
	return clean


static func _clean_world(raw: Dictionary) -> Dictionary:
	var clean := new_world()
	# "furniture" is not read back yet: add its checks here together with placement.
	if raw.get("story") is Dictionary:
		clean.story.step = _to_int(raw.story.get("step"), 1, 1, LAST_STORY_STEP)
		if raw.story.get("flags") is Array:
			for step: Dictionary in Story.STEPS.values():
				for flag: String in step.flags:
					if flag in raw.story.flags:
						clean.story.flags.append(flag)
		clean.story.completed = raw.story.get("completed") is bool and raw.story.completed
	return clean


static func _known_item(id: Variant) -> bool:
	for items: Dictionary in ITEM_SETS:
		if _known(id, items, false):
			return true
	return _known(id, {}) # Only to log the warning.


static func _known(id: Variant, definitions: Dictionary, warn := true) -> bool:
	if id is String and definitions.has(id):
		return true
	if warn:
		push_warning("Save: dropped unknown ID %s" % str(id).left(64))
	return false


## JSON numbers load as floats. Anything that isn't a finite number becomes the fallback.
static func _to_int(value: Variant, fallback: int, low: int, high: int) -> int:
	if (value is float or value is int) and is_finite(value):
		return int(clampf(value, low, high))
	return fallback


## Returns an empty Dictionary if there is no usable save.
static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file != null and file.get_length() <= MAX_FILE_BYTES:
		var json := JSON.new()
		if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
			if _to_int(json.data.get("version"), 0, 0, VERSION + 1) == VERSION:
				return json.data
	file = null # Close it before renaming.
	# Keep the unreadable file, so the next save doesn't destroy it.
	push_warning("Save: %s is unreadable, moved to %s.bad" % [path, path])
	DirAccess.rename_absolute(path, path + ".bad")
	return {}


## Writes to a temporary file first, so a crash mid-write can't ruin the existing save.
static func _write(path: String, data: Dictionary) -> bool:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	var written := file != null and file.store_string(JSON.stringify(data, "\t"))
	file = null
	if not written or DirAccess.rename_absolute(temporary, path) != OK:
		push_error("Save: could not write %s" % path)
		return false
	return true
