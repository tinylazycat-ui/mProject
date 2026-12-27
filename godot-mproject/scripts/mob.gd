extends CharacterBody3D
## Chases the nearest player, winds up, then attacks. Combat decides whether it hits.

const Mobs := preload("res://data/mobs.gd")
const ATTACK_RANGE := 1.3
const WINDUP_SECONDS := 0.5
const RECOVER_SECONDS := 0.8
## Once chasing, a mob gives up at this many times its aggro range.
const LEASH := 1.5
## After a hit, a mob is pushed back and does nothing else for this long.
const STAGGER_SECONDS := 0.3
const WINDUP_STRETCH := 1.6
const PUSH_FRICTION := 25.0

@export var type := "slime"

var hp := 1.0: # Only the server's copy counts. Setting it updates the bar.
	set(value):
		hp = value
		_show_health()

var _stagger := 0.0
var _push := Vector3.ZERO
var _flash: Tween
var _chasing := false
var _windup := 0.0
var _recover := 0.0
var _bar_width := 0.0

@onready var _body: MeshInstance3D = $Body
@onready var _bar_fill: Sprite3D = $HealthBar/Fill
@onready var _definition: Dictionary = Mobs.ALL[type]


func _ready() -> void:
	var mesh := BoxMesh.new()
	mesh.size = _definition.size
	mesh.material = StandardMaterial3D.new()
	mesh.material.albedo_color = _definition.color
	_body.mesh = mesh
	_body.position.y = _definition.size.y / 2.0
	_bar_width = _bar_fill.region_rect.size.x
	$HealthBar.position.y = _definition.size.y * WINDUP_STRETCH + 0.35
	hp = _definition.hp


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if _stagger > 0.0:
		_stagger -= delta
		if _stagger > STAGGER_SECONDS: # Hit-stop comes first.
			_move(Vector3.ZERO, delta)
		else:
			_move(_push, delta)
			_push = _push.move_toward(Vector3.ZERO, PUSH_FRICTION * delta)
		return
	var aggro_range: float = _definition.aggro_range * (LEASH if _chasing else 1.0)
	var player := Combat.nearest_player(self, aggro_range)
	_chasing = player != null
	var direction := Vector3.ZERO
	_recover = maxf(_recover - delta, 0.0)

	if player == null:
		_windup = 0.0
	else:
		var offset := player.global_position - global_position
		offset.y = 0.0
		if not offset.is_zero_approx():
			rotation.y = atan2(-offset.x, -offset.z)
		if _windup > 0.0:
			_windup -= delta
			if _windup <= 0.0:
				_recover = RECOVER_SECONDS
				Combat.mob_attack(self, player)
		elif offset.length() > ATTACK_RANGE:
			direction = offset.normalized()
		elif _recover == 0.0:
			_windup = WINDUP_SECONDS

	show_windup(_windup > 0.0)
	_move(direction * _definition.speed, delta)


func _move(horizontal: Vector3, delta: float) -> void:
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()


## Server only: a hit that didn't defeat it. Interrupts its attack.
func stagger(push: Vector3, hit_stop: float) -> void:
	_push = push
	_stagger = STAGGER_SECONDS + hit_stop
	_windup = 0.0
	show_windup(false)


## Hidden until the mob has been hurt.
func _show_health() -> void:
	$HealthBar.visible = hp < _definition.hp
	_bar_fill.region_rect.size.x = _bar_width * clampf(hp / _definition.hp, 0.0, 1.0)


func show_hit() -> void:
	var material: StandardMaterial3D = _body.mesh.material
	if _flash:
		_flash.kill()
	material.albedo_color = Color.WHITE
	_flash = create_tween()
	_flash.tween_property(material, "albedo_color", _definition.color, 0.25)


func is_winding_up() -> bool:
	return _windup > 0.0


## Rears up during the wind-up, so the attack can be seen coming. Guests call this directly.
func show_windup(active: bool) -> void:
	_body.scale.y = WINDUP_STRETCH if active else 1.0
