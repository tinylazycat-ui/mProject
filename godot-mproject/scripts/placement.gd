extends Node3D
## The ghost shown while placing or moving furniture: green where it fits, red where it doesn't.
## Only a preview. The click sends a request, and the host decides.
## Last in play_rig.tscn, so that it gets clicks and keys before attacks and the camera do.

const FITS_COLOR := Color(0.35, 0.95, 0.45, 0.5)
const BLOCKED_COLOR := Color(0.95, 0.3, 0.25, 0.5)

var _item := "" # Empty while not placing.
var _is_move := false # Moving a placed piece, not placing one from the pockets.
var _moving: Node3D = null # That piece. Can be freed at any time, which also looks like null.
var _yaw := 0.0
var _problem := ""
var _material := StandardMaterial3D.new()

@onready var _ghost: MeshInstance3D = $Ghost
@onready var _hint: Label3D = $Hint


func _ready() -> void:
	add_to_group("placement") # The inventory and furniture reach it this way.
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.mesh = BoxMesh.new()
	_ghost.material_override = _material
	cancel()


func begin(item: String, moving: Node3D = null) -> void:
	_item = item
	_moving = moving
	_is_move = moving != null
	_yaw = moving.global_rotation.y if moving != null else 0.0
	var size: Vector3 = SaveManager.placeable(item).size
	_ghost.mesh.size = size * 1.02 # So it also shows on top of the piece it moves.
	_ghost.position.y = size.y / 2.0
	_hint.position.y = size.y + 0.6
	get_viewport().gui_release_focus()
	set_physics_process(true)
	show()
	_update() # Hides it again if this can't be placed.


func cancel() -> void:
	_item = ""
	_moving = null
	set_physics_process(false)
	hide()


func _physics_process(_delta: float) -> void:
	_update()


func _unhandled_input(event: InputEvent) -> void:
	if _item.is_empty():
		return
	if event.is_action_pressed("attack"):
		_confirm()
	elif event.is_action_pressed("camera_reset") or _is_click(event, MOUSE_BUTTON_WHEEL_UP):
		_turn(1.0) # R and the wheel turn the piece, not the camera, for as long as the ghost is shown.
	elif _is_click(event, MOUSE_BUTTON_WHEEL_DOWN):
		_turn(-1.0)
	elif event.is_action_pressed("ui_cancel") or _is_click(event, MOUSE_BUTTON_RIGHT):
		cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func _is_click(event: InputEvent, button: MouseButton) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == button


## Counterclockwise for positive steps.
func _turn(steps: float) -> void:
	_yaw = wrapf(_yaw + steps * Net.FURNITURE_YAW_STEP, -PI, PI)


func _confirm() -> void:
	_update()
	if _item.is_empty():
		return
	if not _problem.is_empty():
		SaveManager.notify(_problem)
		return
	if _is_move:
		Net.request_move_piece(_moving, global_position, _yaw)
	else:
		Net.request_place(_item, global_position, _yaw)
	cancel()


func _update() -> void:
	var player := Net.local_player()
	# Someone else may have picked it up, or the last one was recycled or deleted.
	var gone: bool
	if _is_move:
		gone = not is_instance_valid(_moving) or not _moving.is_inside_tree()
	else:
		gone = SaveManager.item_count(_item) == 0
	if player == null or gone or Combat.is_down(player):
		cancel()
		return
	global_position = _spot(player)
	global_rotation = Vector3(0.0, _yaw, 0.0)
	_problem = Net.placement_problem(player, _item, global_position, _yaw, _moving)
	_material.albedo_color = FITS_COLOR if _problem.is_empty() else BLOCKED_COLOR
	_hint.text = "Click: place   Wheel: turn   Right-click: cancel" if _problem.is_empty() else _problem


## Under the cursor, but never out of reach.
func _spot(player: Node3D) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var cursor := get_viewport().get_mouse_position()
	var ground := Plane(Vector3.UP, player.global_position)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	if point == null:
		return player.global_position
	return player.global_position + (point - player.global_position).limit_length(Net.PLACE_REACH)
