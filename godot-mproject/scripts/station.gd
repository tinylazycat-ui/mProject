extends "res://scripts/interactable.gd"
## Bonfire or workbench. Each use makes the first recipe the player can afford,
## skipping gear they already have.

const Gear := preload("res://data/gear.gd")

@export var recipes: Array[String] = []


func interact(peer_id: int) -> void:
	var missing := ""
	for id in recipes:
		if Gear.ALL.has(id) and SaveManager.has_item(id, peer_id):
			continue
		if SaveManager.craft(id, peer_id):
			return
		if missing.is_empty():
			missing = SaveManager.recipe_text(id)
	SaveManager.notify(missing if missing else "Nothing left to make here.", peer_id)
