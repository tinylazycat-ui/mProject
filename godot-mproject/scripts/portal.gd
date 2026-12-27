extends Area3D
## Saves, then moves the player who walked in to another map. Others stay where they are.
## Leaving a safe map this way makes it the player's checkpoint.
## Arrival point: wherever the target map places its PlayRig, so keep that clear of its portal.

const Maps := preload("res://data/maps.gd")

@export_file("*.tscn") var target_map: String
@export var label := ""


func _ready() -> void:
	$Label.text = label
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not multiplayer.is_server() or not body.is_in_group("player"):
		return
	var here: String = Net.map_of(self).map_id
	if Maps.get_map(here).danger_level == 1:
		SaveManager.set_checkpoint(here, body.peer_id)
	SaveManager.save_all()
	# Deferred: a map can't be removed in the middle of a physics callback.
	_travel.call_deferred(body.peer_id)


# A method of the portal, so the trip is dropped if the map is removed first (progress reset).
func _travel(peer_id: int) -> void:
	Net.change_map(Maps.id_for_scene(target_map), peer_id)
