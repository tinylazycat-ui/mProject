extends RefCounted
## Per-map metadata.
## danger_level 1 is safe: passive floor pickups only, no enemies or harvest nodes.
## The reset fields are placeholders. Nothing reads them yet; for now a map's pickups and
## nodes simply come back whenever the map is loaded.

## Used for any field a map doesn't set, and for maps with no entry.
const DEFAULTS := {
	"name": "Unknown",
	"danger_level": 2,
	"pickups": [], # Item IDs that can lie on the floor.
	"night_check": false, # Story Step 3 happens here.
	"resets": false,
	"reset_minutes": 0,
}

const ALL := {
	"home": { "name": "Home", "danger_level": 1, "pickups": ["stone", "wood", "fiber", "egg"] },
	"wild": { "name": "Wild", "danger_level": 2, "night_check": true, "resets": true, "reset_minutes": 60 },
}


static func get_map(id: String) -> Dictionary:
	return ALL.get(id, {}).merged(DEFAULTS)
