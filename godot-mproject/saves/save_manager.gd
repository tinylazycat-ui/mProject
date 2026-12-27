extends Node
## Autoload "SaveManager". Keeps two separate saves:
## - player: skills, gems, gear, inventory. Travels with the player into other worlds.
## - world: story and placed furniture. Belongs to whoever hosts the world.
## Also the one place that changes them: items, crafting, and story progress. UI only reads.
## The functions that change them do nothing unless this is the server (always, in single-player).
## In co-op the host also keeps a character per guest, which stays in the host's world: guests
## never send items. On a guest, "player" and "world" are only copies of what the host sent,
## and neither is written to disk.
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
const Maps := preload("res://data/maps.gd")

const HOST_ID := 1 # Also the only player when offline.
const VERSION := 1
const MAX_FILE_BYTES := 1024 * 1024
const MAX_XP := 1_000_000_000
const MAX_STACKS := 200
const MAX_STACK_COUNT := 999
const LAST_STORY_STEP := 3
const MAX_GUEST_SAVES := 100
const MAX_NAME_LENGTH := 16
const MAX_COORDINATE := 10000.0
const GUEST_KEY_LENGTH := 64 # Hex digits, for guest tokens and their hashes.
## Everything that can be in the inventory.
const ITEM_SETS := [Materials.ALL, Gear.ALL, Furniture.ALL]

var player := new_player()
var world := new_world()
var guests := {} # Host only: peer ID -> that guest's character, shared with _guest_saves.

var settings := _clean_settings({}) # This machine's preferences. Not part of any character or world.

var _player_path := "user://player.json"
var _world_path := "user://world.json"
var _guests_path := "user://guests.json"
var _token_path := "user://guest_token.txt"
var _settings_path := "user://settings.json"
var _guest_saves := {} # Guest key -> character, for everyone who has joined this world. Latest last.
var _guest_keys := {} # Host only: peer ID -> guest key.
var _own_saves := {} # Guest only: this machine's own player and world, put aside while joined.


func _ready() -> void:
	# "--profile=name" keeps separate saves, so two copies on one PC don't share files.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--profile="):
			var profile := argument.trim_prefix("--profile=")
			if profile.is_valid_identifier() and profile.length() <= 16:
				_player_path = "user://player_%s.json" % profile
				_world_path = "user://world_%s.json" % profile
				_guests_path = "user://guests_%s.json" % profile
				_token_path = "user://guest_token_%s.txt" % profile
				_settings_path = "user://settings_%s.json" % profile
			else:
				push_warning("Save: ignored bad profile name")
	load_all()


func load_all() -> void:
	player = _clean_player(_read(_player_path))
	world = _clean_world(_read(_world_path))
	_guest_saves = _clean_guests(_read(_guests_path))
	settings = _clean_settings(_read(_settings_path))


func save_settings() -> void:
	_write(_settings_path, settings)


## Returns true if every file was written.
func save_all() -> bool:
	if not multiplayer.is_server():
		return false
	var player_saved := _write(_player_path, player)
	var world_saved := _write(_world_path, world)
	var guests_saved := Net.state != Net.State.HOSTING or _write_guests()
	return player_saved and world_saved and guests_saved


func _write_guests() -> bool:
	return _write(_guests_path, { "version": VERSION, "guests": _guest_saves })


## Brings back the character this guest had in this world, or starts a new one.
func add_guest(peer_id: int, key: String) -> void:
	var character: Dictionary = _guest_saves.get(key, new_player())
	_guest_saves.erase(key) # Added again below, so the latest guests are last.
	_guest_saves[key] = character
	if _guest_saves.size() > MAX_GUEST_SAVES:
		_guest_saves.erase(_guest_saves.keys()[0])
	guests[peer_id] = character
	_guest_keys[peer_id] = key


## Their character stays in _guest_saves for next time.
func remove_guest(peer_id: int) -> void:
	guests.erase(peer_id)
	_guest_keys.erase(peer_id)


## The connected guest with this key, or 0.
func guest_with_key(key: String) -> int:
	for peer_id: int in _guest_keys:
		if _guest_keys[peer_id] == key:
			return peer_id
	return 0


## On a guest: the secret that tells a host which character is ours. Made on first use.
func guest_token() -> String:
	var file := FileAccess.open(_token_path, FileAccess.READ)
	if file != null and file.get_length() == GUEST_KEY_LENGTH:
		var saved := file.get_as_text()
		if is_guest_key(saved):
			return saved
	file = null # Close it before writing.
	var token := Crypto.new().generate_random_bytes(GUEST_KEY_LENGTH / 2).hex_encode()
	file = FileAccess.open(_token_path, FileAccess.WRITE)
	if file == null or not file.store_string(token):
		push_error("Save: could not write %s" % _token_path)
	return token


static func is_guest_key(value: Variant) -> bool:
	return value is String and value.length() == GUEST_KEY_LENGTH and value.is_valid_hex_number()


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
	_guest_saves.clear()
	for peer_id: int in guests:
		guests[peer_id] = new_player()
		_guest_saves[_guest_keys[peer_id]] = guests[peer_id]
		guest_changed.emit(peer_id)
	var guests_saved := _write_guests() # Offline too, when save_all leaves them alone.
	var saved := save_all() and guests_saved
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


## The map a player wakes up on after a knockout.
func checkpoint(peer_id := HOST_ID) -> String:
	return _character(peer_id).checkpoint


func set_checkpoint(map_id: String, peer_id := HOST_ID) -> void:
	if multiplayer.is_server() and Maps.ALL.has(map_id):
		_character(peer_id).checkpoint = map_id


## Where a player was last seen. A null position means the map's entrance.
func set_location(map_id: String, position: Variant, peer_id := HOST_ID) -> void:
	if multiplayer.is_server() and Maps.ALL.has(map_id):
		_character(peer_id).map_id = map_id
		_character(peer_id).last_pos = [position.x, position.y, position.z] if position is Vector3 else null


func last_map(peer_id := HOST_ID) -> String:
	return _character(peer_id).map_id


## A Vector3 on last_map(), or null for its entrance.
func last_position(peer_id := HOST_ID) -> Variant:
	var saved: Variant = _character(peer_id).last_pos
	return Vector3(saved[0], saved[1], saved[2]) if saved is Array else null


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
		"checkpoint": "home", # Map ID.
		"map_id": "home", # Where they were last seen in co-op. Guests rejoin there.
		"last_pos": null, # [x, y, z] on that map, or null for its entrance.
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
	if _known(raw.get("checkpoint", "home"), Maps.ALL):
		clean.checkpoint = raw.get("checkpoint", "home")
	if _known(raw.get("map_id", "home"), Maps.ALL):
		clean.map_id = raw.get("map_id", "home")
		if _is_position(raw.get("last_pos")):
			clean.last_pos = raw.last_pos
	return clean


static func _is_position(value: Variant) -> bool:
	return value is Array and value.size() == 3 and value.all(func(number: Variant) -> bool:
		return (number is float or number is int) and is_finite(number) and absf(number) <= MAX_COORDINATE)


static func _clean_guests(raw: Dictionary) -> Dictionary:
	var clean := {}
	if raw.get("guests") is Dictionary:
		for key: Variant in raw.guests:
			if is_guest_key(key) and raw.guests[key] is Dictionary and clean.size() < MAX_GUEST_SAVES:
				clean[key] = _clean_player(raw.guests[key])
	return clean


## An empty name means the default, "Player" and a number.
static func _clean_settings(raw: Dictionary) -> Dictionary:
	return {
		"version": VERSION,
		"name": clean_name(raw.name) if raw.get("name") is String else "",
		"nametags": raw.get("nametags") is bool and raw.nametags,
	}


## Safe to show on one line. Also used on names from the network.
static func clean_name(text: String) -> String:
	return text.left(MAX_NAME_LENGTH * 4).strip_escapes().strip_edges().left(MAX_NAME_LENGTH)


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
	var written := file != null and file.store_string(JSON.stringify(data, "\t", false))
	file = null
	if not written or DirAccess.rename_absolute(temporary, path) != OK:
		push_error("Save: could not write %s" % path)
		return false
	return true
