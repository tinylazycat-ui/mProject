extends "res://scripts/player_test.gd"
## A player's character. The server moves every character: its own from local input, guests'
## from the direction they send. On a guest's machine, Net positions all of them.

const SWING_SECONDS := 0.18
const ROLL_SECONDS := 0.3
const ROLL_SPEED := 14.0
const BLADE_TIP := 2.0 # How far out the blade in player.tscn ends.
const MOB_RADIUS := 0.4 # Reach is measured to the middle of a mob.
const FIST_REST := -0.4
const FIST_OUT := -1.1

var peer_id := 1

var _hold := 0.0
var _facing_lock := 0.0 # While a swing shows, so that turning can't drag it past its arc.
var _roll_left := 0.0
var _roll_direction := Vector3.ZERO
var _roll_tween: Tween
var _attack_tween: Tween

@onready var _body: MeshInstance3D = $Visual/Body
@onready var _swing: Node3D = $Visual/Swing
@onready var _fist: Node3D = $Visual/Fist
@onready var _nametag: Label3D = $Nametag


func _physics_process(delta: float) -> void:
	_facing_lock = maxf(_facing_lock - delta, 0.0)
	if not multiplayer.is_server():
		if Net.is_local_player(self):
			Net.send_move(read_direction())
	elif _hold > 0.0:
		_hold -= delta
	elif _roll_left > 0.0:
		_roll(delta)
	elif not Combat.is_down(self):
		var yaw := get_yaw()
		move(read_direction() if Net.is_local_player(self) else Net.guest_direction(peer_id), delta)
		if _facing_lock > 0.0:
			_visual.rotation.y = yaw


func get_yaw() -> float:
	return _visual.rotation.y


## Guests call this with what the host sends.
func set_yaw(yaw: float) -> void:
	if _facing_lock == 0.0:
		_visual.rotation.y = yaw


func set_down(down: bool) -> void:
	if down == is_in_group("downed"):
		return
	if down:
		add_to_group("downed")
	else:
		remove_from_group("downed")
	velocity = Vector3.ZERO
	_roll_left = 0.0
	rotation.x = -PI / 2.0 if down else 0.0


## Server only: stands still for a moment when a hit lands.
func hold(seconds: float) -> void:
	_hold = seconds


## Server only. Combat has already allowed it.
func start_roll(direction: Vector3) -> void:
	_roll_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_roll_left = ROLL_SECONDS
	_hold = 0.0


## Only true on the server.
func is_rolling() -> bool:
	return _roll_left > 0.0


func _roll(delta: float) -> void:
	_roll_left -= delta
	var pace := ROLL_SPEED if _roll_left > 0.0 else speed # Comes out of it at a run.
	velocity.x = _roll_direction.x * pace
	velocity.z = _roll_direction.z * pace
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()


## Tucks in low and comes back up.
func show_roll(direction: Vector3) -> void:
	_stop_attack()
	_visual.rotation.y = atan2(-direction.x, -direction.z)
	if _roll_tween:
		_roll_tween.kill()
	_visual.scale.y = 1.0
	_roll_tween = create_tween()
	_roll_tween.tween_property(_visual, "scale:y", 0.45, ROLL_SECONDS * 0.3)
	_roll_tween.tween_interval(ROLL_SECONDS * 0.4)
	_roll_tween.tween_property(_visual, "scale:y", 1.0, ROLL_SECONDS * 0.3)


## Reach in meters and arc in degrees to each side, the same numbers the hit check uses.
func show_swing(direction: Vector3, reach: float, arc: float, hit_stop := 0.0) -> void:
	var tween := _start_attack(direction, hit_stop)
	var edge := deg_to_rad(arc)
	_swing.scale.z = (reach - MOB_RADIUS) / BLADE_TIP
	_swing.rotation.y = edge
	_swing.show()
	_visual.reset_physics_interpolation() # Start there, without a sweep from the last position.
	tween.tween_property(_swing, "rotation:y", edge * 0.3, SWING_SECONDS / 3.0)
	tween.tween_interval(hit_stop)
	tween.tween_property(_swing, "rotation:y", -edge, SWING_SECONDS * 2.0 / 3.0)
	tween.tween_callback(_swing.hide)


func show_punch(direction: Vector3, hit_stop := 0.0) -> void:
	var tween := _start_attack(direction, hit_stop)
	_fist.position.z = FIST_REST
	_fist.show()
	_visual.reset_physics_interpolation()
	tween.tween_property(_fist, "position:z", FIST_OUT, SWING_SECONDS / 2.0)
	tween.tween_interval(hit_stop)
	tween.tween_property(_fist, "position:z", FIST_REST, SWING_SECONDS / 2.0)
	tween.tween_callback(_fist.hide)


## Faces the target until the swing is over, and cuts short one that is still playing.
func _start_attack(direction: Vector3, hit_stop: float) -> Tween:
	_stop_attack()
	_visual.rotation.y = atan2(-direction.x, -direction.z)
	_facing_lock = SWING_SECONDS + hit_stop
	_attack_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return _attack_tween


func _stop_attack() -> void:
	if _attack_tween:
		_attack_tween.kill()
	_swing.hide()
	_fist.hide()
	_facing_lock = 0.0


func set_nametag(text: String, shown: bool) -> void:
	_nametag.text = text
	_nametag.visible = shown


func tint(color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	_body.material_override = material
