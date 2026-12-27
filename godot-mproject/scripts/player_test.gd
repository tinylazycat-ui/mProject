extends CharacterBody3D
## v0.2 feel test: camera-relative WASD/arrow movement.

@export var camera_rig: Node3D
@export var speed := 6.0
@export var acceleration := 40.0
@export var turn_rate := 14.0

@onready var _visual: Node3D = $Visual


func _physics_process(delta: float) -> void:
	move(read_direction(), delta)


func read_direction() -> Vector3:
	if get_viewport().gui_get_focus_owner() is LineEdit: # Typing, not walking.
		return Vector3.ZERO
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Only the rig's yaw matters, so "up" stays screen-up at any pitch, including top-down.
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, camera_rig.rotation.y)


func move(direction: Vector3, delta: float) -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	horizontal = horizontal.move_toward(direction * speed, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()

	if not direction.is_zero_approx():
		var facing := atan2(-direction.x, -direction.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, facing, 1.0 - exp(-turn_rate * delta))
