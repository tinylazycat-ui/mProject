extends "res://scripts/interactable.gd"
## A rock or tree that needs the right tool. Gone until the map is loaded again.

@export var tool := "pickaxe"
@export var item := "stone"
@export var amount := 3


func interact(peer_id: int) -> void:
	if SaveManager.item_count(tool, peer_id) == 0:
		SaveManager.notify("You need: %s" % SaveManager.item_name(tool), peer_id)
		return
	SaveManager.add_item(item, amount, peer_id)
	SaveManager.set_story_flag("harvested_node")
	Net.remove_from_map(self)
