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
	if not body.is_in_group("player"):
		return
	SaveManager.add_item(item, 1)
	if item != "egg": # Eggs are optional, so no objective tracks them.
		SaveManager.set_story_flag("gathered_" + item)
	queue_free()
