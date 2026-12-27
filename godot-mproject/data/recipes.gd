extends RefCounted
## Crafting recipes, keyed by the item they make. Placeholder costs.
## "story_flag" is the story objective (see story.gd) that crafting the item completes, if any.

const Materials := preload("res://data/materials.gd")

const ALL := {
	"herb_broth": { "ingredients": { "wood": 1, "fiber": 1 }, "story_flag": "cooked_food" },
	"cooked_egg": { "ingredients": { "wood": 1, "egg": 1 }, "story_flag": "cooked_food" },
	"pickaxe": { "ingredients": { "wood": 1, "stone": 2 }, "story_flag": "crafted_tool" },
	"axe": { "ingredients": { "wood": 1, "stone": 1, "fiber": 1 }, "story_flag": "crafted_tool" },
	"short_sword": { "ingredients": { "wood": 1, "stone": 2 }, "story_flag": "crafted_sword" },
	"cloth_tunic": { "ingredients": { "fiber": 2, "rat_hide": 1 } },
	"fiber_bedroll": { "ingredients": { "fiber": 4 } },
	"trash_can": { "ingredients": { "wood": 1, "stone": 2 } },
}

## What the recycler gives for things that have no recipe.
const SALVAGE_ONLY := {
	"wooden_chair": { "wood": 1 },
	"wooden_sword": { "wood": 1 },
}


## What recycling one gives back: half of each ingredient, rounded down, but at least one item.
## Empty if it can't be recycled.
static func salvage(id: String) -> Dictionary:
	if SALVAGE_ONLY.has(id):
		return SALVAGE_ONLY[id]
	if not ALL.has(id) or Materials.ALL.has(id): # Food can't be taken apart.
		return {}
	var parts := {}
	var ingredients: Dictionary = ALL[id].ingredients
	for ingredient: String in ingredients:
		var count: int = ingredients[ingredient] / 2
		if count > 0:
			parts[ingredient] = count
	if parts.is_empty():
		parts[ingredients.keys()[0]] = 1
	return parts
