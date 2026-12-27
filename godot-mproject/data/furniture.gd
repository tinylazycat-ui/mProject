extends RefCounted
## Furniture that can be placed at Home. Placeholder values. Size is width, height, depth in meters.
## Optional: "rest" multiplies recovery while resting on it, and "station" is the panel it opens
## (a kind from station.gd).

const ALL := {
	"wooden_chair": { "name": "Wooden Chair", "size": Vector3(0.6, 1.0, 0.6), "color": Color(0.6, 0.42, 0.25), "rest": 2.0 },
	"wooden_table": { "name": "Wooden Table", "size": Vector3(2.0, 0.8, 1.0), "color": Color(0.55, 0.38, 0.22) },
	"lantern": { "name": "Lantern", "size": Vector3(0.4, 1.6, 0.4), "color": Color(0.9, 0.8, 0.4) },
	"fiber_bedroll": { "name": "Fiber Bedroll", "size": Vector3(0.9, 0.2, 2.0), "color": Color(0.45, 0.65, 0.35), "rest": 4.0 },
	"trash_can": { "name": "Trash Can", "size": Vector3(0.6, 0.9, 0.6), "color": Color(0.4, 0.42, 0.45), "station": "trash" },
}
