extends "res://scripts/player_test.gd"
## A player's character. The server moves every character: its own from local input, guests'
## from the direction they send. On a guest's machine, Net positions all of them.

const SWING_SECONDS := 0.18
const FIST_REST := -0.4
const FIST_OUT := -1.1

var peer_id := 1

@onready var _body: MeshInstance3D = $Visual/Body
@onready var _swing: Node3D = $Visual/Swing
@onready var _fist: Node3D = $Visual/Fist
@onready var _nametag: Label3D = $Nametag


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		if Net.is_local_player(self):
			Net.send_move(read_direction())
	elif not Combat.is_down(self):
		move(read_direction() if Net.is_local_player(self) else Net.guest_direction(peer_id), delta)


func get_yaw() -> float:
	return _visual.rotation.y


func set_yaw(yaw: float) -> void:
	_visual.rotation.y = yaw


func set_down(down: bool) -> void:
	if down == is_in_group("downed"):
		return
	if down:
		add_to_group("downed")
	else:
		remove_from_group("downed")
	velocity = Vector3.ZERO
	rotation.x = -PI / 2.0 if down else 0.0


func show_swing(direction: Vector3) -> void:
	_visual.rotation.y = atan2(-direction.x, -direction.z)
	_swing.rotation.y = 1.0
	_swing.show()
	var tween := create_tween()
	tween.tween_property(_swing, "rotation:y", -1.0, SWING_SECONDS)
	tween.tween_callback(_swing.hide)


func show_punch(direction: Vector3) -> void:
	_visual.rotation.y = atan2(-direction.x, -direction.z)
	_fist.position.z = FIST_REST
	_fist.show()
	var tween := create_tween()
	tween.tween_property(_fist, "position:z", FIST_OUT, SWING_SECONDS / 2.0)
	tween.tween_property(_fist, "position:z", FIST_REST, SWING_SECONDS / 2.0)
	tween.tween_callback(_fist.hide)


func set_nametag(text: String, shown: bool) -> void:
	_nametag.text = text
	_nametag.visible = shown


func tint(color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	_body.material_override = material
