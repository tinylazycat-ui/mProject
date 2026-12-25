extends Node
## Autoload "SaveManager". Keeps two separate saves:
## - player: skills, gems, gear, inventory. Travels with the player into other worlds.
## - world: story and placed furniture. Belongs to whoever hosts the world.
## Also the one place that changes them: items, crafting, and story progress. UI only reads.
## The functions that change them do nothing unless this is the server (always, in single-player).
## In co-op the host also holds a temporary character per guest. On a guest, "player" and
## "world" are only copies of what the host sent, and nothing is written to disk.
## Files are plain JSON, and everything read from disk is checked before use.

signal notified(text: String)
signal story_changed
signal inventory_changed
signal guest_changed(peer_id: int)
signal guest_notified(peer_id: int, text: String)
## For anything outside the maps that holds run state (autoloads): clear it here.
signal progress_reset

const Skills := preload("res://data/skills.gd")
const SkillGems := preload("res://data/skill_gems.gd")
const Gear := preload("res://data/gear.gd")
const Furniture := preload("res://data/furniture.gd")
const Materials := preload("res://data/materials.gd")
const Recipes := preload("res://data/recipes.gd")
const Story := preload("res://data/story.gd")

const HOST_ID := 1 # Also the only player when offline.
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
var guests := {} # Host only: peer ID -> that guest's character. Never saved.

var _player_path := "user://player.json"
var _world_path := "user://world.json"
var _own_saves := {} # Guest only: this machine's own player and world, put aside while joined.


func _ready() -> void:
	# "--profile=name" keeps separate saves, so two copies on one PC don't share files.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--profile="):
			var profile := argument.trim_prefix("--profile=")
			if profile.is_valid_identifier() and profile.length() <= 16:
				_player_path = "user://player_%s.json" % profile
				_world_path = "user://world_%s.json" % profile
			else:
				push_warning("Save: ignored bad profile name")
	load_all()


func load_all() -> void:
	player = _clean_player(_read(_player_path))
	world = _clean_world(_read(_world_path))


## Returns true if both files were written.
func save_all() -> bool:
	if not multiplayer.is_server():
		return false
	var player_saved := _write(_player_path, player)
	var world_saved := _write(_world_path, world)
	return player_saved and world_saved


func add_guest(peer_id: int) -> void:
	guests[peer_id] = new_player()


func remove_guest(peer_id: int) -> void:
	guests.erase(peer_id)


## On a guest: put this machine's own saves aside, and get them back when leaving.
func begin_guest_session() -> void:
	_own_saves = { "player": player, "world": world }
	player = new_player()
	world = new_world()


func end_guest_session() -> void:
	if not _own_saves.is_empty():
		player = _own_saves.player
		world = _own_saves.world
		_own_saves = {}


## On a guest: show what the host sent. Checked like a save file.
func show_host_player(data: Dictionary) -> void:
	player = _clean_player(data)
	inventory_changed.emit()


func show_host_world(data: Dictionary) -> void:
	world = _clean_world(data)
	story_changed.emit()


## Erases the player and world saves and starts over at Home's spawn point, as a new game.
## Can't be undone, so ask first.
func reset_progress() -> void:
	if multiplayer.is_server():
		# Deferred: the old map can't be removed in the middle of its own button press.
		_reset_now.call_deferred()


## The old maps go first, so nothing on them can write to the new save or change maps.
func _reset_now() -> void:
	Net.unload_maps()
	player = new_player()
	world = new_world()
	var saved := save_all()
	for peer_id: int in guests:
		guests[peer_id] = new_player()
		guest_changed.emit(peer_id)
	progress_reset.emit()
	story_changed.emit()
	# Announce it once Home is up, because the message log is part of the map.
	var announce := notify_all.bind("Progress reset." if saved else "Progress reset, but it could not be saved.")
	if not get_tree().scene_changed.is_connected(announce):
		get_tree().scene_changed.connect(announce, CONNECT_ONE_SHOT)
	Net.gather("home")


## Short feedback for the player: shown on the HUD and printed to the console.
func notify(text: String, peer_id := HOST_ID) -> void:
	if peer_id != HOST_ID:
		guest_notified.emit(peer_id, text)
		return
	print(text)
	notified.emit(text)


func notify_all(text: String) -> void:
	notify(text)
	for peer_id: int in guests:
		notify(text, peer_id)


func is_armed(peer_id := HOST_ID) -> bool:
	return _character(peer_id).equipped.get("weapon") != null


## The stats a character attacks with: their weapon's, or bare fists.
## Empty if the weapon slot holds something that isn't a weapon. That can't attack at all.
func attack_stats(peer_id := HOST_ID) -> Dictionary:
	if not is_armed(peer_id):
		return Gear.UNARMED
	var id: Variant = _character(peer_id).equipped.weapon
	return Gear.ALL[id] if Gear.ALL.has(id) and Gear.ALL[id].slot == "weapon" else {}


## In the inventory or equipped.
func has_item(id: String, peer_id := HOST_ID) -> bool:
	return item_count(id, peer_id) > 0 or id in _character(peer_id).equipped.values()


func item_count(id: String, peer_id := HOST_ID) -> int:
	for stack: Dictionary in _character(peer_id).inventory:
		if stack.id == id:
			return stack.count
	return 0


## Not saved until the next story flag, craft, or portal. Until then, quitting loses the
## item, but its pickup is back too.
func add_item(id: String, count: int, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server():
		return
	notify("+%d %s" % [count, item_name(id)], peer_id)
	_stack_item(id, count, peer_id)


func _stack_item(id: String, count: int, peer_id: int) -> void:
	var inventory: Array = _character(peer_id).inventory
	for stack: Dictionary in inventory:
		if stack.id == id:
			stack.count = mini(stack.count + count, MAX_STACK_COUNT)
			_character_changed(peer_id)
			return
	inventory.append({ "id": id, "count": mini(count, MAX_STACK_COUNT) })
	_character_changed(peer_id)


## For anything picked up off the floor, drops included. Also completes a matching objective.
func collect_item(id: String, count: int, peer_id := HOST_ID) -> void:
	add_item(id, count, peer_id)
	var flag := "gathered_" + id
	if _is_story_flag(flag):
		set_story_flag(flag)


## Returns false, and removes nothing, if there aren't enough.
func remove_item(id: String, count: int, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server():
		return false
	var inventory: Array = _character(peer_id).inventory
	for stack: Dictionary in inventory:
		if stack.id == id and stack.count >= count:
			stack.count -= count
			if stack.count == 0:
				inventory.erase(stack)
			_character_changed(peer_id)
			return true
	return false


## Returns false, and uses nothing, if ingredients are missing.
func craft(id: String, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server():
		return false
	var recipe: Dictionary = Recipes.ALL[id]
	for ingredient: String in recipe.ingredients:
		if item_count(ingredient, peer_id) < recipe.ingredients[ingredient]:
			return false
	for ingredient: String in recipe.ingredients:
		remove_item(ingredient, recipe.ingredients[ingredient], peer_id)
	add_item(id, 1, peer_id)
	if Gear.ALL.has(id) and Gear.ALL[id].slot == "weapon":
		_equip_weapon(id, peer_id)
	if not set_story_flag(recipe.story_flag):
		save_all()
	return true


## Moves a weapon from the inventory to the weapon slot, and the old one back.
func _equip_weapon(id: String, peer_id: int) -> void:
	if not remove_item(id, 1, peer_id):
		return
	var equipped: Dictionary = _character(peer_id).equipped
	var old: Variant = equipped.get("weapon")
	equipped["weapon"] = id
	if old != null:
		_stack_item(old, 1, peer_id)
	notify("%s equipped" % item_name(id), peer_id)
	_character_changed(peer_id)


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
		notify_all("Step %d complete" % story.step)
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


func _character(peer_id: int) -> Dictionary:
	return player if peer_id == HOST_ID else guests[peer_id]


func _character_changed(peer_id: int) -> void:
	if peer_id == HOST_ID:
		inventory_changed.emit()
	else:
		guest_changed.emit(peer_id)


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
		"equipped": {}, # Slot -> gear ID. No weapon means bare fists.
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
