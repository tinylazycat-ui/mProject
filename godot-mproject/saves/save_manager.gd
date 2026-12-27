extends Node
## Autoload "SaveManager". Keeps two separate saves:
## - player: skills, gems, gear, inventory. Travels with the player into other worlds.
## - world: story, Home stash, and placed furniture. Belongs to whoever hosts the world.
## Pockets (each character's "inventory") and the stash are separate containers: lists of
## { id, count } that only _put and _take change.
## Also the one place that changes them: items, crafting, and story progress. UI only reads.
## The functions that change them do nothing unless this is the server (always, in single-player).
## In co-op the host also keeps a character per guest, which stays in the host's world: guests
## never send items. On a guest, "player" and "world" are only copies of what the host sent,
## and neither is written to disk.
## Files are plain JSON, and everything read from disk is checked before use.

signal notified(text: String, channel: Channel)
signal story_changed
signal inventory_changed
signal stash_changed
signal furniture_changed
signal guest_changed(peer_id: int)
signal guest_notified(peer_id: int, text: String, channel: Channel)
## For anything outside the maps that holds run state (autoloads): clear it here.
signal progress_reset

## The tabs of the message log.
enum Channel { GENERAL, COMBAT }

const Skills := preload("res://data/skills.gd")
const SkillGems := preload("res://data/skill_gems.gd")
const Gear := preload("res://data/gear.gd")
const Furniture := preload("res://data/furniture.gd")
const Building := preload("res://data/building.gd")
const Materials := preload("res://data/materials.gd")
const Recipes := preload("res://data/recipes.gd")
const Story := preload("res://data/story.gd")
const Maps := preload("res://data/maps.gd")

const HOST_ID := 1 # Also the only player when offline.
const VERSION := 1
const MAX_FILE_BYTES := 1024 * 1024
const MAX_XP := 1_000_000_000
const MAX_UID := 1_000_000_000
const MAX_STACKS := 200
const MAX_FURNITURE := 200 # Placed, in the whole world.
const MAX_STACK_COUNT := 999 # In the stash, and in any save file.
const MAX_POCKET_STACK := 99 # Bigger stacks from older saves are kept, but can't grow.
const MAX_HEALTH := 20.0
const MAX_STAMINA := 100.0
const MAX_FOOD := 100.0
const HUNGRY_FOOD := 25.0 # Below this, a character is hungry.
const XP_PER_LEVEL := 100 # Placeholder.
const LAST_STORY_STEP := 3
const STARTER_SKILL := "slash" # Skill gem ID. Every new character has it.
const MAX_GUEST_SAVES := 100
const MAX_NAME_LENGTH := 16
const MAX_COORDINATE := 10000.0
const GUEST_KEY_LENGTH := 64 # Hex digits, for guest tokens and their hashes.
## Everything that can be in the inventory.
const ITEM_SETS := [Materials.ALL, Gear.ALL, Furniture.ALL, Building.ALL]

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
	_wake_if_down(character)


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
		_wake_if_down(player)


## On a guest: show what the host sent. Checked like a save file.
func show_host_player(data: Dictionary) -> void:
	player = _clean_player(data)
	inventory_changed.emit()


func show_host_world(data: Dictionary) -> void:
	world = _clean_world(data)
	story_changed.emit()
	stash_changed.emit()
	furniture_changed.emit()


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


## Short feedback for one player, on a tab of their message log.
func notify(text: String, peer_id := HOST_ID, channel := Channel.GENERAL) -> void:
	if peer_id != HOST_ID:
		guest_notified.emit(peer_id, text, channel)
		return
	print(text)
	notified.emit(text, channel)


## Only for fighting: hits, dodges, damage taken, healing, and defeats.
func log_combat(text: String, peer_id := HOST_ID) -> void:
	notify(text, peer_id, Channel.COMBAT)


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


func health(peer_id := HOST_ID) -> float:
	return _character(peer_id).health


func stamina(peer_id := HOST_ID) -> float:
	return _character(peer_id).stamina


func food(peer_id := HOST_ID) -> float:
	return _character(peer_id).food


func is_hungry(peer_id := HOST_ID) -> bool:
	return food(peer_id) < HUNGRY_FOOD


## From all skill XP together. Nothing gives XP yet, so for now everyone is level 1.
func level(peer_id := HOST_ID) -> int:
	var xp := 0
	for skill_xp: int in _character(peer_id).skills.values():
		xp += skill_xp
	return 1 + floori(float(xp) / XP_PER_LEVEL)


## These three are only called by the server. The HUD reads the values every frame, so there is no signal.
func change_health(amount: float, peer_id := HOST_ID) -> void:
	_character(peer_id).health = clampf(health(peer_id) + amount, 0.0, MAX_HEALTH)


func change_stamina(amount: float, peer_id := HOST_ID) -> void:
	_character(peer_id).stamina = clampf(stamina(peer_id) + amount, 0.0, MAX_STAMINA)


func change_food(amount: float, peer_id := HOST_ID) -> void:
	_character(peer_id).food = clampf(food(peer_id) + amount, 0.0, MAX_FOOD)


## On a guest: the host's latest values for our own character.
func show_vitals(new_health: float, new_stamina: float, new_food: float) -> void:
	player.health = clampf(new_health, 0.0, MAX_HEALTH)
	player.stamina = clampf(new_stamina, 0.0, MAX_STAMINA)
	player.food = clampf(new_food, 0.0, MAX_FOOD)


## For a character that was left while knocked out.
static func _wake_if_down(character: Dictionary) -> void:
	if character.health <= 0.0:
		character.health = MAX_HEALTH
		character.stamina = MAX_STAMINA


## Damage taken off every hit, from everything worn.
func armor(peer_id := HOST_ID) -> float:
	var total := 0.0
	for id: String in _character(peer_id).equipped.values():
		total += Gear.ALL[id].get("armor", 0.0)
	return total


## Empty if there is nothing in that tool slot.
func tool_stats(slot: String, peer_id := HOST_ID) -> Dictionary:
	return Gear.ALL.get(_character(peer_id).equipped.get(slot, ""), {})


func is_armed(peer_id := HOST_ID) -> bool:
	return _character(peer_id).equipped.get("weapon") != null


## The stats a character attacks with: their weapon's, or bare fists.
## Empty if the weapon slot holds something that isn't a weapon. That can't attack at all.
func attack_stats(peer_id := HOST_ID) -> Dictionary:
	if not is_armed(peer_id):
		return Gear.UNARMED
	var id: Variant = _character(peer_id).equipped.weapon
	return Gear.ALL[id] if Gear.ALL.has(id) and Gear.ALL[id].slot == "weapon" else {}


## The right-click skill: the starter gem, with the current weapon's damage and crit chance.
## In the same form as attack_stats(). Empty if they don't have the gem or can't attack.
func skill_stats(peer_id := HOST_ID) -> Dictionary:
	var weapon := attack_stats(peer_id)
	if weapon.is_empty() or STARTER_SKILL not in _character(peer_id).gems:
		return {}
	var stats: Dictionary = SkillGems.ALL[STARTER_SKILL].duplicate()
	stats.damage = weapon.damage * stats.damage_multiplier
	stats.crit = weapon.crit
	return stats


func item_count(id: String, peer_id := HOST_ID) -> int:
	return _count(_character(peer_id).inventory, id)


static func _count(container: Array, id: String) -> int:
	for stack: Dictionary in container:
		if stack.id == id:
			return stack.count
	return 0


## Not saved until the next story flag, craft, or portal. Until then, quitting loses the
## item, but its pickup is back too.
## Returns false, and adds nothing, if they don't all fit.
func add_item(id: String, count: int, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server():
		return false
	if not has_room(id, count, peer_id):
		notify("No room for more %s." % item_name(id), peer_id)
		return false
	_put(_character(peer_id).inventory, id, count, MAX_POCKET_STACK)
	notify("+%d %s" % [count, item_name(id)], peer_id)
	_character_changed(peer_id)
	return true


func has_room(id: String, count: int, peer_id := HOST_ID) -> bool:
	return item_count(id, peer_id) + count <= MAX_POCKET_STACK


## Returns how many fit.
static func _put(container: Array, id: String, count: int, limit := MAX_STACK_COUNT) -> int:
	for stack: Dictionary in container:
		if stack.id == id:
			var added := clampi(limit - stack.count, 0, count)
			stack.count += added
			return added
	container.append({ "id": id, "count": mini(count, limit) })
	return mini(count, limit)


## Returns false, and takes nothing, if there aren't enough.
static func _take(container: Array, id: String, count: int) -> bool:
	for stack: Dictionary in container:
		if stack.id == id and stack.count >= count:
			stack.count -= count
			if stack.count == 0:
				container.erase(stack)
			return true
	return false


## For anything picked up off the floor, drops included. Also completes a matching objective.
## Returns false if it didn't fit and should stay on the floor.
func collect_item(id: String, count: int, peer_id := HOST_ID) -> bool:
	if not add_item(id, count, peer_id):
		return false
	var flag := "gathered_" + id
	if _is_story_flag(flag):
		set_story_flag(flag)
	return true


## Returns false, and removes nothing, if there aren't enough.
func remove_item(id: String, count: int, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server() or not _take(_character(peer_id).inventory, id, count):
		return false
	_character_changed(peer_id)
	return true


static func is_material(id: String) -> bool:
	return Materials.ALL.has(id) and Materials.ALL[id].type == "material"


static func count_materials(container: Array) -> int:
	var total := 0
	for stack: Dictionary in container:
		if is_material(stack.id):
			total += stack.count
	return total


## Between a player's own pockets and the chest at Home, which everyone in this world shares.
## Food and gear stay in pockets. An empty ID means every material, and count is the most to move
## of each. Whatever doesn't fit stays where it was. If either side can't be saved, everything
## is put back, so the two files can't end up with the same items.
func move_materials(storing: bool, id: String, count: int, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server():
		return
	var pockets: Array = _character(peer_id).inventory
	var stash: Array = world.stash
	var before := _backup(peer_id)
	var from := pockets if storing else stash
	var to := stash if storing else pockets
	var limit := MAX_STACK_COUNT if storing else MAX_POCKET_STACK
	var wanted := 0
	var moved := 0
	for stack: Dictionary in from.duplicate():
		var stack_id: String = stack.id
		if is_material(stack_id) and (id.is_empty() or id == stack_id):
			var asked := mini(count, stack.count)
			var added := _put(to, stack_id, asked, limit)
			_take(from, stack_id, added)
			wanted += asked
			moved += added
	if wanted == 0:
		notify("Nothing to store, and the stash is empty." if id.is_empty() else "There is no %s to move." % item_name(id), peer_id)
		return
	if moved == 0:
		notify("The stash is full." if storing else "Your pockets are full.", peer_id)
		return
	if not _commit(peer_id, before, not storing):
		return
	var text := ("Stored %d %s." if storing else "Took %d %s.") % [moved, "materials" if id.is_empty() else item_name(id)]
	notify(text if moved == wanted else text + " No room for the rest.", peer_id)
	_character_changed(peer_id)
	stash_changed.emit()


## Take this before changing one character, the world, or both, then call _commit().
func _backup(peer_id: int) -> Array:
	return [_character(peer_id).duplicate(true), world.duplicate(true)]


## Saves the character and the world as one step. If either can't be written, both go back to how
## they were, and this returns false. "world_first" says which side lost items: that one is
## written first, so a crash in between can lose them but never double them.
func _commit(peer_id: int, before: Array, world_first := false) -> bool:
	var saved := _write(_world_path, world) and _write_pockets(peer_id) if world_first \
			else _write_pockets(peer_id) and _write(_world_path, world)
	if not saved:
		_character(peer_id).assign(before[0])
		world.assign(before[1])
		_write_pockets(peer_id)
		_write(_world_path, world)
		notify("Could not save, so nothing was changed.", peer_id)
	return saved


func _write_pockets(peer_id: int) -> bool:
	return _write(_player_path, player) if peer_id == HOST_ID else _write_guests()


## Recycles one, for part of its materials. Only from pockets, so nothing worn is lost by mistake.
func recycle_item(id: String, peer_id := HOST_ID) -> void:
	var parts: Dictionary = Recipes.salvage(id)
	if not multiplayer.is_server() or parts.is_empty():
		return
	for part: String in parts:
		if not has_room(part, parts[part], peer_id):
			notify("No room for more %s." % item_name(part), peer_id)
			return
	var before := _backup(peer_id)
	var pockets: Array = _character(peer_id).inventory
	if not _take(pockets, id, 1):
		notify("You have no %s to recycle." % item_name(id), peer_id)
		return
	for part: String in parts:
		_put(pockets, part, parts[part], MAX_POCKET_STACK)
	if not _commit(peer_id, before):
		return
	notify("Recycled %s into %s." % [item_name(id), parts_text(parts)], peer_id)
	_character_changed(peer_id)


## Gone for good. The trash can's panel asks first.
func trash_item(id: String, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server():
		return
	var count := item_count(id, peer_id)
	var before := _backup(peer_id)
	if count == 0 or not _take(_character(peer_id).inventory, id, count):
		notify("You have no %s to delete." % item_name(id), peer_id)
	elif _commit(peer_id, before):
		notify("Deleted %d %s." % [count, item_name(id)], peer_id)
		_character_changed(peer_id)


## Furniture and building pieces. Empty if it is something else.
static func placeable(id: String) -> Dictionary:
	return Furniture.ALL.get(id, Building.ALL.get(id, {}))


## From pockets into the world. Net picks the spot and checks that it is free.
func place_furniture(id: String, map_id: String, position: Vector3, yaw: float, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server() or placeable(id).is_empty():
		return
	if world.furniture.size() >= MAX_FURNITURE:
		notify("There is too much furniture already.", peer_id)
		return
	var before := _backup(peer_id)
	if not _take(_character(peer_id).inventory, id, 1):
		notify("You have no %s to place." % item_name(id), peer_id)
		return
	var uid := 1
	for piece: Dictionary in world.furniture:
		uid = maxi(uid, piece.uid + 1)
	world.furniture.append({ "uid": uid, "id": id, "map": map_id, "pos": [position.x, position.y, position.z], "yaw": yaw })
	if _commit(peer_id, before):
		notify("%s placed." % item_name(id), peer_id)
		_character_changed(peer_id)
		furniture_changed.emit()


## Net has checked the new spot. It stays in the world the whole time, so it can't get lost.
func move_furniture(uid: int, position: Vector3, yaw: float, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server():
		return
	for piece: Dictionary in world.furniture:
		if piece.uid == uid:
			var before := _backup(peer_id)
			piece.pos = [position.x, position.y, position.z]
			piece.yaw = yaw
			if _commit(peer_id, before, true):
				notify("%s moved." % item_name(piece.id), peer_id)
				furniture_changed.emit()
			return


## Back into the pockets of whoever picks it up. Like the stash, it belongs to everyone here.
func take_furniture(uid: int, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server():
		return
	for piece: Dictionary in world.furniture:
		if piece.uid == uid:
			if not has_room(piece.id, 1, peer_id):
				notify("No room for more %s." % item_name(piece.id), peer_id)
				return
			var before := _backup(peer_id)
			world.furniture.erase(piece)
			_put(_character(peer_id).inventory, piece.id, 1, MAX_POCKET_STACK)
			if _commit(peer_id, before, true):
				notify("+1 %s" % item_name(piece.id), peer_id)
				_character_changed(peer_id)
				furniture_changed.emit()
			return


## What crafting can use: a player's own pockets, plus the stash if it is on the map they are on.
func craft_supply(id: String, peer_id := HOST_ID) -> int:
	return item_count(id, peer_id) + (_count(world.stash, id) if Net.is_stash_on_map(peer_id) else 0)


## Why this can't be crafted right now, or empty if it can. The recipe list shows the same
## answer that the host decides by.
func craft_problem(id: String, peer_id := HOST_ID) -> String:
	var missing: Array[String] = []
	var ingredients: Dictionary = Recipes.ALL[id].ingredients
	for ingredient: String in ingredients:
		var short: int = ingredients[ingredient] - craft_supply(ingredient, peer_id)
		if short > 0:
			missing.append("%d %s" % [short, item_name(ingredient)])
	if not missing.is_empty():
		return "Missing " + ", ".join(missing)
	return "" if has_room(id, 1, peer_id) else "No room for more"


## Uses up the player's pockets first, then the stash. Returns false, and changes nothing but
## telling the player why, if it can't be made.
func craft(id: String, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server() or not Recipes.ALL.has(id):
		return false
	var problem := craft_problem(id, peer_id)
	if not problem.is_empty():
		notify("%s: %s." % [item_name(id), problem], peer_id)
		return false
	var recipe: Dictionary = Recipes.ALL[id]
	var pockets: Array = _character(peer_id).inventory
	var before := _backup(peer_id)
	for ingredient: String in recipe.ingredients:
		var needed: int = recipe.ingredients[ingredient]
		var carried := mini(needed, item_count(ingredient, peer_id))
		_take(pockets, ingredient, carried)
		_take(world.stash, ingredient, needed - carried)
	_put(pockets, id, 1, MAX_POCKET_STACK)
	if not _commit(peer_id, before, true):
		return false
	notify("Crafted %s." % item_name(id), peer_id)
	_character_changed(peer_id)
	stash_changed.emit()
	if Gear.ALL.has(id) and _character(peer_id).equipped.get(Gear.ALL[id].slot) != id: # Spares stay in pockets.
		_equip(id, peer_id)
	if not set_story_flag(recipe.get("story_flag", "")):
		save_all()
	return true


func has_tool(slot: String, peer_id := HOST_ID) -> bool:
	return _character(peer_id).equipped.has(slot) or _pocketed_gear(slot, peer_id) != ""


## Call before gathering. Puts a carried tool in its slot if that is empty; the weapon stays
## where it is. Returns false if the player has no such tool.
func use_tool(slot: String, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server() or not has_tool(slot, peer_id):
		return false
	if not _character(peer_id).equipped.has(slot):
		_equip(_pocketed_gear(slot, peer_id), peer_id)
	return true


func _pocketed_gear(slot: String, peer_id: int) -> String:
	for stack: Dictionary in _character(peer_id).inventory:
		if Gear.ALL.has(stack.id) and Gear.ALL[stack.id].slot == slot:
			return stack.id
	return ""


## Moves gear from the inventory to its slot, and whatever was there back. Returns false, and
## changes nothing, if that isn't possible.
func _equip(id: String, peer_id: int) -> bool:
	var pockets: Array = _character(peer_id).inventory
	var equipped: Dictionary = _character(peer_id).equipped
	if not multiplayer.is_server() or not Gear.ALL.has(id) or not _take(pockets, id, 1):
		return false
	var slot: String = Gear.ALL[id].slot
	var old: Variant = equipped.get(slot)
	if old != null and _put(pockets, old, 1, MAX_POCKET_STACK) == 0:
		_put(pockets, id, 1)
		notify("No room to put away your %s." % item_name(old), peer_id)
		return false
	equipped[slot] = id
	notify("%s equipped" % item_name(id), peer_id)
	_character_changed(peer_id)
	return true


func equip_item(id: String, peer_id := HOST_ID) -> void:
	if _equip(id, peer_id):
		save_all()


func unequip_item(id: String, peer_id := HOST_ID) -> void:
	var equipped: Dictionary = _character(peer_id).equipped
	if not multiplayer.is_server() or not Gear.ALL.has(id) or equipped.get(Gear.ALL[id].slot) != id:
		return
	if not has_room(id, 1, peer_id):
		notify("No room to put away your %s." % item_name(id), peer_id)
		return
	equipped.erase(Gear.ALL[id].slot)
	_put(_character(peer_id).inventory, id, 1, MAX_POCKET_STACK)
	notify("%s put away" % item_name(id), peer_id)
	_character_changed(peer_id)
	save_all()


## Combat.request_eat() has the rules for when. Returns false if they have none.
func eat_item(id: String, peer_id := HOST_ID) -> bool:
	if not multiplayer.is_server() or not is_food(id) or not remove_item(id, 1, peer_id):
		return false
	change_food(Materials.ALL[id].food, peer_id)
	var before := health(peer_id)
	change_health(Materials.ALL[id].health, peer_id)
	var healed := roundi(health(peer_id) - before)
	if healed > 0:
		log_combat("%s healed you for %d." % [item_name(id), healed], peer_id)
	change_stamina(Materials.ALL[id].stamina, peer_id)
	return true


static func is_food(id: String) -> bool:
	return Materials.ALL.has(id) and Materials.ALL[id].type == "food"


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


## For example: "1 Stone, 2 Wood".
static func parts_text(parts: Dictionary) -> String:
	var texts: Array[String] = []
	for id: String in parts:
		texts.append("%d %s" % [parts[id], item_name(id)])
	return ", ".join(texts)


## What this machine's player can use of each ingredient, for example: "Wood 1/1, Stone 0/2".
func recipe_text(id: String) -> String:
	var parts: Array[String] = []
	for ingredient: String in Recipes.ALL[id].ingredients:
		parts.append("%s %d/%d" % [item_name(ingredient), craft_supply(ingredient), Recipes.ALL[id].ingredients[ingredient]])
	return ", ".join(parts)


static func new_player() -> Dictionary:
	return {
		"version": VERSION,
		"skills": {}, # Skill ID -> XP.
		"gems": ["slash"], # Owned gem IDs.
		"equipped": {}, # Slot -> gear ID. No weapon means bare fists.
		"inventory": [{ "id": "wooden_chair", "count": 1 }], # Materials, food, unequipped gear, unplaced furniture.
		"health": MAX_HEALTH,
		"stamina": MAX_STAMINA,
		"food": MAX_FOOD,
		"checkpoint": "home", # Map ID.
		"map_id": "home", # Where they were last seen in co-op. Guests rejoin there.
		"last_pos": null, # [x, y, z] on that map, or null for its entrance.
	}


static func new_world() -> Dictionary:
	return {
		"version": VERSION,
		"story": { "step": 1, "flags": [], "completed": false }, # Flag IDs are in data/story.gd.
		"stash": [], # Materials in the chest at Home, as { id, count }.
		"furniture": [], # Placed pieces, as { uid, id, map, pos: [x, y, z], yaw }.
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
		clean.inventory = _clean_container(raw.inventory)
	# Older saves, which have no stamina either, may keep tools in the pockets. In newer ones
	# a tool is only there because the player put it away.
	if not raw.has("stamina"):
		for slot: String in Gear.TOOL_SLOTS:
			if not clean.equipped.has(slot) and _take(clean.inventory, slot, 1): # The basic tools are named after their slot.
				clean.equipped[slot] = slot
	clean.health = _to_float(raw.get("health"), MAX_HEALTH)
	clean.stamina = _to_float(raw.get("stamina"), MAX_STAMINA)
	clean.food = _to_float(raw.get("food"), MAX_FOOD)
	_wake_if_down(clean)
	if _known(raw.get("checkpoint", "home"), Maps.ALL):
		clean.checkpoint = raw.get("checkpoint", "home")
	if _known(raw.get("map_id", "home"), Maps.ALL):
		clean.map_id = raw.get("map_id", "home")
		if _is_position(raw.get("last_pos")):
			clean.last_pos = raw.last_pos
	return clean


static func _clean_container(raw: Array) -> Array:
	var clean := []
	for stack: Variant in raw.slice(0, MAX_STACKS):
		if stack is Dictionary and _known_item(stack.get("id")):
			var count := _to_int(stack.get("count"), 0, 0, MAX_STACK_COUNT)
			if count > 0:
				_put(clean, stack.id, count)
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
	if raw.get("furniture") is Array:
		clean.furniture = _clean_furniture(raw.furniture)
	if raw.get("stash") is Array:
		clean.stash = _clean_container(raw.stash).filter(func(stack: Dictionary) -> bool: return is_material(stack.id))
	if raw.get("story") is Dictionary:
		clean.story.step = _to_int(raw.story.get("step"), 1, 1, LAST_STORY_STEP)
		if raw.story.get("flags") is Array:
			for step: Dictionary in Story.STEPS.values():
				for flag: String in step.flags:
					if flag in raw.story.flags:
						clean.story.flags.append(flag)
		clean.story.completed = raw.story.get("completed") is bool and raw.story.completed
	return clean


static func _clean_furniture(raw: Array) -> Array:
	var clean := []
	var uids := {}
	for piece: Variant in raw.slice(0, MAX_FURNITURE):
		if not piece is Dictionary or not piece.get("id") is String or placeable(piece.id).is_empty():
			continue
		var uid := _to_int(piece.get("uid"), 0, 0, MAX_UID)
		var yaw: Variant = piece.get("yaw")
		if uid > 0 and not uids.has(uid) and _known(piece.get("map"), Maps.ALL) and _is_position(piece.get("pos")) \
				and (yaw is float or yaw is int) and is_finite(yaw):
			uids[uid] = true
			clean.append({ "uid": uid, "id": piece.id, "map": piece.map, "pos": piece.pos, "yaw": wrapf(yaw, -PI, PI) })
	return clean


static func is_item(id: String) -> bool:
	return ITEM_SETS.any(func(items: Dictionary) -> bool: return items.has(id))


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


## From 0 to the maximum, which is also the fallback.
static func _to_float(value: Variant, maximum: float) -> float:
	if (value is float or value is int) and is_finite(value):
		return clampf(value, 0.0, maximum)
	return maximum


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
