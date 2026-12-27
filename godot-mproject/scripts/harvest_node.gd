extends "res://scripts/interactable.gd"
## A rock or tree that needs the right tool. Regrows after a while, once nobody is close.

const REGROW_SECONDS := 45.0
const REGROW_RETRY_SECONDS := 2.0

@export var tool := "pickaxe" # A tool slot, see gear.gd.
@export var item := "stone"

var is_gone := false


func _ready() -> void:
	super()
	add_to_group("harvest_nodes")


func interact(peer_id: int) -> void:
	if is_gone:
		return
	if not SaveManager.use_tool(tool, peer_id):
		SaveManager.notify("You need: %s" % SaveManager.item_name(tool), peer_id)
		return
	var stats := SaveManager.tool_stats(tool, peer_id)
	if not SaveManager.has_room(item, stats.power, peer_id):
		SaveManager.notify("No room for more %s." % SaveManager.item_name(item), peer_id)
		return
	if not Combat.begin_action(Net.players[peer_id], stats):
		return
	Net.show_tool_use(peer_id, self)
	SaveManager.add_item(item, stats.power, peer_id)
	SaveManager.set_story_flag("harvested_node")
	set_gone(true)
	Net.node_changed(self)
	_regrow_after(REGROW_SECONDS)


func prompt_text() -> String:
	return "F: " + prompt if SaveManager.has_tool(tool) else "Needs: " + SaveManager.item_name(tool)


func is_usable() -> bool:
	return not is_gone


## Guests call this with what the host sends.
func set_gone(gone: bool) -> void:
	if gone == is_gone:
		return
	is_gone = gone
	visible = not gone
	$Body.use_collision = not gone
	refresh_prompt()


# The tween belongs to this node, so it ends with the map.
func _regrow_after(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(_try_regrow)


func _try_regrow() -> void:
	for body in get_overlapping_bodies():
		if body is CharacterBody3D: # Never grow back around a player or mob.
			_regrow_after(REGROW_RETRY_SECONDS)
			return
	set_gone(false)
	Net.node_changed(self)
