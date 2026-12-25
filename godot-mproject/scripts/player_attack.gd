extends Node
## Turns left-clicks into attack requests. The server decides what happens.

@onready var _player: CharacterBody3D = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		Net.request_attack(_aim(event.position))


## From the player toward the ground point under the cursor.
func _aim(cursor: Vector2) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var ground := Plane(Vector3.UP, _player.global_position)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	if point != null and point.distance_to(_player.global_position) > 0.1:
		return point - _player.global_position
	return Vector3.FORWARD.rotated(Vector3.UP, _player.get_yaw())
