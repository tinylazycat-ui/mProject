extends "res://scripts/interactable.gd"
## Something F opens a panel for, on this machine only (see station_hud.gd). What is done there
## goes to the host as a request, and the host checks that the player is in reach.

## "recipes", "stash" (the shared chest at Home), "recycle", or "trash".
@export var kind := "recipes"
@export var recipes: Array[String] = []


func _ready() -> void:
	super()
	add_to_group("stations")


func use() -> void:
	get_tree().call_group("station_panel", "toggle", self)


func _on_body_changed(body: Node3D, near: bool) -> void:
	super(body, near)
	if not near and is_inside_tree() and Net.is_local_player(body):
		get_tree().call_group("station_panel", "close", self)


## Picked up while someone had it open.
func _exit_tree() -> void:
	get_tree().call_group("station_panel", "close", self)
