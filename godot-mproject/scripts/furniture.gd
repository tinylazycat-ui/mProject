extends "res://scripts/station.gd"
## A placed piece of furniture, or later a building piece. The list in the world save decides
## which ones exist (see map.gd). What it does comes from data/furniture.gd.

var uid := 0
var item := ""

var _rest := 0.0


func _ready() -> void:
	var definition := SaveManager.placeable(item)
	size = definition.size
	color = definition.color
	kind = definition.get("station", "")
	_rest = definition.get("rest", 0.0)
	prompt = SaveManager.item_name(item)
	super()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pick_up") and can_use():
		get_viewport().set_input_as_handled()
		Net.request_pick_up(self)
	elif event.is_action_pressed("move_piece") and can_use():
		get_viewport().set_input_as_handled()
		get_tree().call_group("placement", "begin", item, self)
	else:
		super(event)


func use() -> void:
	if not kind.is_empty():
		super()
	elif _rest > 0.0:
		Net.request_interact(self)


func interact(peer_id: int) -> void:
	if _rest > 0.0:
		Combat.rest(Net.players[peer_id], _rest)


func prompt_text() -> String:
	if not kind.is_empty():
		return "F: %s\nG: Pick up, M: Move" % prompt
	return ("F: Rest on %s\nG: Pick up, M: Move" if _rest > 0.0 else "%s\nG: Pick up, M: Move") % prompt
