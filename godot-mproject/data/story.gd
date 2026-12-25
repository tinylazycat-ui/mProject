extends RefCounted
## The 3-step opening. A step is done when all of its flags are set.
## Flags can be set early (crafting during Step 1 counts for Step 2). Saves store the flag IDs.

const STEPS := {
	1: {
		"title": "Settle in at Home",
		"flags": {
			"gathered_stone": "Pick up stone",
			"gathered_wood": "Pick up wood",
			"gathered_fiber": "Pick up fiber from a bush",
			"cooked_food": "Cook food at the bonfire",
		},
	},
	2: {
		"title": "Make your tools",
		"flags": {
			"crafted_tool": "Craft a pickaxe or axe",
			"crafted_sword": "Craft a short sword",
			"harvested_node": "Harvest a rock or tree in the Wild",
		},
	},
	3: {
		"title": "Survive the Wild",
		"flags": {
			"entered_wild": "Enter the Wild",
			"survived_night": "Last the night with cooked food",
		},
	},
}
