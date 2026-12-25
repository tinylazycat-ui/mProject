extends Node
## Turns left-clicks into attack requests and shows the swing. Combat decides what gets hit.

const SWING_SECONDS := 0.18

@onready var _player: CharacterBody3D = get_parent()
@onready var _visual: Node3D = $"../Visual"
@onready var _swing: Node3D = $"../Visual/Swing"


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("attack"):
		return
	var direction := _aim(event.position)
	if Combat.request_attack(_player, direction):
		_show_swing(direction)


## From the player toward the ground point under the cursor.
func _aim(cursor: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var ground := Plane(Vector3.UP, _player.global_position)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	if point != null and point.distance_to(_player.global_position) > 0.1:
		return point - _player.global_position
	return -_visual.global_basis.z


func _show_swing(direction: Vector3) -> void:
	_visual.rotation.y = atan2(-direction.x, -direction.z)
	_swing.rotation.y = 1.0
	_swing.show()
	var tween := create_tween()
	tween.tween_property(_swing, "rotation:y", -1.0, SWING_SECONDS)
	tween.tween_callback(_swing.hide)
