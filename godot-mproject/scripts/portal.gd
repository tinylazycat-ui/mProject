extends Area3D
## Saves, then moves the player to another map.
## Arrival point: wherever the target map places its PlayRig, so keep that clear of its portal.

@export_file("*.tscn") var target_map: String
@export var label := ""


func _ready() -> void:
	$Label.text = label
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	SaveManager.save_all()
	# Deferred: a map can't be removed in the middle of a physics callback.
	_travel.call_deferred()


# A method of the portal, so the trip is dropped if the map is removed first (progress reset).
func _travel() -> void:
	get_tree().change_scene_to_file(target_map)
