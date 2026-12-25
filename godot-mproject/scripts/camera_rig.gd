extends Node3D
## v0.2 feel test: orbit camera that follows a target.
## The rig holds position and yaw; the child Camera3D holds pitch and distance.

enum Preset { ISOMETRIC, TOP_DOWN }

## Yaw and pitch in degrees. Pitch is how far the camera looks down.
const PRESETS := {
	Preset.ISOMETRIC: { "yaw": 45.0, "pitch": 35.0 },
	Preset.TOP_DOWN: { "yaw": 0.0, "pitch": 90.0 },
}
const YAW_STEP := 45.0
## Keeps the horizon out of view.
const MIN_PITCH := 30.0
const MAX_PITCH := 90.0
## Orthogonal view keeps anything up to this many meters above the target unsliced.
const ORTHOGONAL_HEADROOM := 10.0

@export var target: Node3D
@export var default_distance := 16.0
@export_range(1.0, 100.0, 0.5, "suffix:m") var min_distance := 8.0
@export_range(1.0, 100.0, 0.5, "suffix:m") var max_distance := 30.0
## Anything closer to the camera than this is not drawn.
@export_range(0.05, 5.0, 0.05, "suffix:m") var near_clip := 0.3
## Anything farther from the camera than this is not drawn.
@export_range(10.0, 1000.0, 1.0, "suffix:m") var far_draw_distance := 120.0
@export var zoom_step := 1.5
@export var orbit_sensitivity := 0.3
@export var turn_smoothing := 12.0
@export var follow_smoothing := 10.0
@export var orbit_enabled := true
@export var orbit_button := MOUSE_BUTTON_RIGHT

var _preset := Preset.ISOMETRIC
var _dragging := false

# Goal values; the current values below ease toward them. Yaw is left unwrapped.
var _goal_yaw := 0.0
var _goal_pitch := 0.0
var _goal_distance := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _distance := 0.0

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	reset_view()
	_yaw = _goal_yaw
	_pitch = _goal_pitch
	_distance = _goal_distance
	_update_camera()


func _process(delta: float) -> void:
	var turn := 1.0 - exp(-turn_smoothing * delta)
	_yaw = lerpf(_yaw, _goal_yaw, turn)
	_pitch = lerpf(_pitch, _goal_pitch, turn)
	_distance = lerpf(_distance, _goal_distance, turn)
	global_position = global_position.lerp(_target_position(), 1.0 - exp(-follow_smoothing * delta))
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("camera_rotate_left"):
		rotate_step(-1)
	elif event.is_action_pressed("camera_rotate_right"):
		rotate_step(1)
	elif event.is_action_pressed("camera_snap"):
		quick_snap()
	elif event.is_action_pressed("camera_reset"):
		reset_view()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			orbit_button:
				_dragging = orbit_enabled
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(-zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(zoom_step)


# Drags start in _unhandled_input (never on the HUD) but continue here, so they
# keep working when the pointer passes over the HUD.
func _input(event: InputEvent) -> void:
	if not _dragging:
		return
	if event is InputEventMouseMotion:
		# Also catches a release that happened outside the window.
		if event.button_mask & (1 << (orbit_button - 1)):
			_orbit(event.relative)
		else:
			_dragging = false
	elif event is InputEventMouseButton and event.button_index == orbit_button and not event.pressed:
		_dragging = false


func set_orthogonal(enabled: bool) -> void:
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL if enabled else Camera3D.PROJECTION_PERSPECTIVE


func set_top_down(enabled: bool) -> void:
	apply_preset(Preset.TOP_DOWN if enabled else Preset.ISOMETRIC)


func set_orbit_enabled(enabled: bool) -> void:
	orbit_enabled = enabled
	if not enabled:
		_dragging = false


func apply_preset(preset: Preset) -> void:
	_preset = preset
	# Take the short way round to the preset's yaw.
	_goal_yaw += wrapf(PRESETS[preset].yaw - _goal_yaw, -180.0, 180.0)
	_goal_pitch = PRESETS[preset].pitch


## Rotates to the next 45-degree step in the given direction (-1 or 1).
func rotate_step(direction: int) -> void:
	var steps := _goal_yaw / YAW_STEP
	# The small offset stops float error from counting an aligned yaw as a step.
	if direction > 0:
		_goal_yaw = (floorf(steps + 0.001) + 1.0) * YAW_STEP
	else:
		_goal_yaw = (ceilf(steps - 0.001) - 1.0) * YAW_STEP


## Tidies up after a free orbit: nearest 45-degree yaw and the preset's pitch. Keeps the zoom.
func quick_snap() -> void:
	_goal_yaw = snappedf(_goal_yaw, YAW_STEP)
	_goal_pitch = PRESETS[_preset].pitch


## Restores the active preset's yaw and pitch, the default distance, and re-centers on the target.
## Leaves the projection and orbit toggles alone.
func reset_view() -> void:
	apply_preset(_preset)
	_goal_distance = clampf(default_distance, min_distance, max_distance)
	global_position = _target_position()


func _orbit(motion: Vector2) -> void:
	var pitch_before := _goal_pitch
	_goal_yaw -= motion.x * orbit_sensitivity
	_goal_pitch = clampf(_goal_pitch + motion.y * orbit_sensitivity, MIN_PITCH, MAX_PITCH)
	# Move the current values too, so dragging tracks the mouse without lag.
	_yaw -= motion.x * orbit_sensitivity
	_pitch += _goal_pitch - pitch_before


func _zoom(amount: float) -> void:
	_goal_distance = clampf(_goal_distance + amount, min_distance, max_distance)


func _target_position() -> Vector3:
	return target.get_global_transform_interpolated().origin


func _update_camera() -> void:
	rotation.y = deg_to_rad(_yaw)
	var pitch := deg_to_rad(_pitch)
	_camera.rotation.x = -pitch
	# Match the perspective framing at the target, so toggling projection keeps the same scale.
	var half_height := _distance * tan(deg_to_rad(_camera.fov) * 0.5)
	_camera.size = 2.0 * half_height

	# Orthogonal rays start across the whole view, so the lower ones can begin inside the
	# ground or a building. Backing the camera up fixes that without changing the picture.
	var pullback := 0.0
	if _camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var clear_distance := near_clip + half_height / tan(pitch) + ORTHOGONAL_HEADROOM / sin(pitch)
		pullback = maxf(clear_distance - _distance, 0.0)
	_camera.position = Vector3(0.0, sin(pitch), cos(pitch)) * (_distance + pullback)
	_camera.near = near_clip
	_camera.far = far_draw_distance + pullback
