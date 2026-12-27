extends RefCounted
## Per-map metadata.
## danger_level 1 is safe: passive floor pickups only, no enemies or harvest nodes.
## The reset fields are placeholders. Nothing reads them yet; for now a map's pickups and
## nodes simply come back whenever the map is loaded. Harvest nodes also regrow while it stays loaded.

## Used for any field a map doesn't set, and for maps with no entry.
const DEFAULTS := {
	"name": "Unknown",
	"scene": "",
	"danger_level": 2,
	"pickups": [], # Item IDs that can lie on the floor.
	"night": false, # Always night while visiting, and Story Step 3 happens here.
	"mobs": {}, # Mob ID -> how many spawn when the map loads.
	"resets": false,
	"reset_minutes": 0,
}

const ALL := {
	"home": { "name": "Home", "scene": "res://scenes/home.tscn", "danger_level": 1, "pickups": ["stone", "wood", "fiber", "egg"] },
	"wild": { "name": "Wild", "scene": "res://scenes/wild.tscn", "danger_level": 2, "night": true, "mobs": { "slime": 2, "rat": 2 }, "resets": true, "reset_minutes": 60 },
}


static func get_map(id: String) -> Dictionary:
	return ALL.get(id, {}).merged(DEFAULTS)


## The map ID for a scene path, or "" if it isn't a registered map.
static func id_for_scene(scene: String) -> String:
	for id: String in ALL:
		if ALL[id].scene == scene:
			return id
	return ""
