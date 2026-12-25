extends "res://scripts/interactable.gd"
## A rock or tree that needs the right tool. Gone until the map is loaded again.

@export var tool := "pickaxe"
@export var item := "stone"
@export var amount := 3


func interact() -> void:
	if SaveManager.item_count(tool) == 0:
		SaveManager.notify("You need: %s" % SaveManager.item_name(tool))
		return
	SaveManager.add_item(item, amount)
	SaveManager.set_story_flag("harvested_node")
	queue_free()
