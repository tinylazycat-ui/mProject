extends Node
## Autoload "SaveManager". Keeps two separate saves:
## - player: skills, gems, gear, inventory. Travels with the player into other worlds.
## - world: story and placed furniture. Belongs to whoever hosts the world.
## Files are plain JSON, and everything read from disk is checked before use.

const Skills := preload("res://data/skills.gd")
const SkillGems := preload("res://data/skill_gems.gd")
const Gear := preload("res://data/gear.gd")
const Furniture := preload("res://data/furniture.gd")

const PLAYER_PATH := "user://player.json"
const WORLD_PATH := "user://world.json"
const VERSION := 1
const MAX_FILE_BYTES := 1024 * 1024
const MAX_XP := 1_000_000_000
const MAX_STACKS := 200
const MAX_STACK_COUNT := 999
const LAST_STORY_STEP := 3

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


static func new_player() -> Dictionary:
	return {
		"version": VERSION,
		"skills": {}, # Skill ID -> XP.
		"gems": ["slash"], # Owned gem IDs.
		"equipped": { "weapon": "wooden_sword" }, # Slot -> gear ID.
		"inventory": [{ "id": "wooden_chair", "count": 1 }], # Unequipped gear and unplaced furniture.
	}


static func new_world() -> Dictionary:
	return {
		"version": VERSION,
		"story": { "step": 1, "completed": false }, # Step 1 stub: nothing completes it yet.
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
			if stack is Dictionary and (_known(stack.get("id"), Gear.ALL, false) or _known(stack.get("id"), Furniture.ALL)):
				var count := _to_int(stack.get("count"), 0, 0, MAX_STACK_COUNT)
				if count > 0:
					clean.inventory.append({ "id": stack.id, "count": count })
	return clean


static func _clean_world(raw: Dictionary) -> Dictionary:
	var clean := new_world()
	# "furniture" is not read back yet: add its checks here together with placement.
	if raw.get("story") is Dictionary:
		clean.story.step = _to_int(raw.story.get("step"), 1, 1, LAST_STORY_STEP)
		clean.story.completed = raw.story.get("completed") is bool and raw.story.completed
	return clean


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
