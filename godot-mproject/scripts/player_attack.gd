extends Node
## Turns the mouse buttons into attacks toward the cursor, for as long as they are held, and
## Space into rolls. Only says what the player wants; the server decides what happens.

## Input action for each attack, and how long a quick click still counts after it is released.
## That covers a click just before a roll or cooldown ends. It must stay shorter than the
## attack's own cooldown, or one click would attack twice.
var _inputs := {
	Net.AttackAction.SKILL: { "name": "skill", "buffer_ms": 600 },
	Net.AttackAction.PRIMARY: { "name": "attack", "buffer_ms": 300 },
}

var _wanted := {} # Attack action -> when its buffer ends. Only ones that started outside the HUD.

@onready var _player: CharacterBody3D = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	for action: int in _inputs:
		if event.is_action_pressed(_inputs[action].name):
			_wanted[action] = Time.get_ticks_msec() + _inputs[action].buffer_ms
	if event.is_action_pressed("roll") and not (get_viewport().gui_get_focus_owner() is LineEdit):
		_forget_released(true)
		var direction: Vector3 = _player.read_direction()
		if direction.is_zero_approx(): # Standing still: the way they face.
			direction = Vector3.FORWARD.rotated(Vector3.UP, _player.get_yaw())
		Net.request_roll(direction)


func _physics_process(_delta: float) -> void:
	_forget_released(false)
	var current: int = Net.AttackAction.NONE
	for action: int in _inputs: # The skill goes first when both are held.
		if _wanted.has(action):
			current = action
			break
	Net.hold_attack(_aim() if current != Net.AttackAction.NONE else Vector3.ZERO, current)


func _forget_released(ignore_buffer: bool) -> void:
	for action: int in _wanted.keys():
		if not Input.is_action_pressed(_inputs[action].name) and (ignore_buffer or Time.get_ticks_msec() >= _wanted[action]):
			_wanted.erase(action)


## From the player toward the ground point under the cursor.
func _aim() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var cursor := get_viewport().get_mouse_position()
	var ground := Plane(Vector3.UP, _player.global_position)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	if point != null and point.distance_to(_player.global_position) > 0.1:
		return (point - _player.global_position).normalized()
	return Vector3.FORWARD.rotated(Vector3.UP, _player.get_yaw())
