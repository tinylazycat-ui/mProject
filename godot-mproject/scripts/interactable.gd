extends Area3D
## Base for things used with the interact key while standing close. Override interact(),
## which only ever runs on the server, after Net has checked the player is in range.

@export var prompt := ""
@export var size := Vector3.ONE
@export var color := Color.WHITE

var _player_near := false


func _ready() -> void:
	var body: CSGBox3D = $Body
	body.size = size
	body.position.y = size.y / 2.0
	body.material = StandardMaterial3D.new()
	body.material.albedo_color = color
	$Prompt.text = "F: " + prompt
	$Prompt.position.y = size.y + 0.5
	$Prompt.hide()
	body_entered.connect(_on_body_changed.bind(true))
	body_exited.connect(_on_body_changed.bind(false))


func _unhandled_input(event: InputEvent) -> void:
	if _player_near and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		Net.request_interact(self)


func interact(_peer_id: int) -> void:
	pass


func _on_body_changed(body: Node3D, near: bool) -> void:
	if Net.is_local_player(body):
		_player_near = near
		$Prompt.visible = near
