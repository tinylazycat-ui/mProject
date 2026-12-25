extends RefCounted
## Crafting recipes, keyed by the item they make. Placeholder costs.
## "story_flag" is the story objective (see story.gd) that crafting the item completes.

const ALL := {
	"herb_broth": { "ingredients": { "wood": 1, "fiber": 1 }, "story_flag": "cooked_food" },
	"cooked_egg": { "ingredients": { "wood": 1, "egg": 1 }, "story_flag": "cooked_food" },
	"pickaxe": { "ingredients": { "wood": 1, "stone": 2 }, "story_flag": "crafted_tool" },
	"axe": { "ingredients": { "wood": 1, "stone": 1, "fiber": 1 }, "story_flag": "crafted_tool" },
	"short_sword": { "ingredients": { "wood": 1, "stone": 2 }, "story_flag": "crafted_sword" },
}
