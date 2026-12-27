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
	$Prompt.position.y = size.y + 0.5
	$Prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM # Longer prompts grow upward.
	$Prompt.hide()
	body_entered.connect(_on_body_changed.bind(true))
	body_exited.connect(_on_body_changed.bind(false))
	set_process(false) # Only while the player is near.


func _process(_delta: float) -> void:
	refresh_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and can_use():
		get_viewport().set_input_as_handled()
		use()


## On this machine only. Override it for things that open a panel instead.
func use() -> void:
	Net.request_interact(self)


func interact(_peer_id: int) -> void:
	pass


## What F would do right now for this machine's player. Only a hint: the server decides.
func prompt_text() -> String:
	return "F: " + prompt


func is_usable() -> bool:
	return true


## With several in reach, only the closest one reacts.
func can_use() -> bool:
	return _player_near and is_usable() and _is_closest()


func _is_closest() -> bool:
	var player := Net.local_player()
	if player == null:
		return false
	var distance := global_position.distance_squared_to(player.global_position)
	for other: Node3D in get_tree().get_nodes_in_group("in_reach"):
		if other != self and other.is_usable() and other.global_position.distance_squared_to(player.global_position) < distance:
			return false
	return true


func refresh_prompt() -> void:
	$Prompt.visible = can_use()
	if $Prompt.visible:
		$Prompt.text = prompt_text()


func _on_body_changed(body: Node3D, near: bool) -> void:
	if Net.is_local_player(body):
		_player_near = near
		set_process(near)
		if near:
			add_to_group("in_reach")
		else:
			remove_from_group("in_reach")
		refresh_prompt()
