extends RefCounted
## Materials and food. Placeholder values. Eating restores food, health, and stamina. Size and color are for the placeholder pickup boxes.

const ALL := {
	"stone": { "name": "Stone", "type": "material", "size": Vector3(0.45, 0.3, 0.4), "color": Color(0.6, 0.6, 0.63) },
	"wood": { "name": "Wood", "type": "material", "size": Vector3(1.0, 0.2, 0.2), "color": Color(0.45, 0.3, 0.18) },
	"fiber": { "name": "Fiber", "type": "material", "size": Vector3(0.8, 0.6, 0.8), "color": Color(0.25, 0.6, 0.2) },
	"egg": { "name": "Egg", "type": "material", "size": Vector3(0.25, 0.3, 0.25), "color": Color(0.95, 0.9, 0.8) },
	"rat_hide": { "name": "Rat Hide", "type": "material", "size": Vector3(0.6, 0.08, 0.5), "color": Color(0.7, 0.5, 0.4) },
	"herb_broth": { "name": "Herb Broth", "type": "food", "food": 35.0, "health": 8.0, "stamina": 50.0 },
	"cooked_egg": { "name": "Cooked Egg", "type": "food", "food": 50.0, "health": 12.0, "stamina": 30.0 },
}
