extends Area3D
## Floor pickup, collected by walking over it.

const Materials := preload("res://data/materials.gd")

@export var item := "stone"


func _ready() -> void:
	var definition: Dictionary = Materials.ALL[item]
	var body: CSGBox3D = $Body
	body.size = definition.size
	body.position.y = definition.size.y / 2.0
	body.material = StandardMaterial3D.new()
	body.material.albedo_color = definition.color
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	# The deletion check stops two players from both getting the same item.
	if not multiplayer.is_server() or not body.is_in_group("player") or is_queued_for_deletion():
		return
	if SaveManager.collect_item(item, 1, body.peer_id): # Otherwise it stays on the floor.
		Net.remove_from_map(self)
