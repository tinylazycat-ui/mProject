extends CharacterBody3D
## Chases the nearest player, winds up, then attacks. Combat decides whether it hits.

const Mobs := preload("res://data/mobs.gd")
const ATTACK_RANGE := 1.3
const WINDUP_SECONDS := 0.5
const RECOVER_SECONDS := 0.8
## Once chasing, a mob gives up at this many times its aggro range.
const LEASH := 1.5

@export var type := "slime"

var _chasing := false
var _windup := 0.0
var _recover := 0.0

@onready var _body: MeshInstance3D = $Body
@onready var _definition: Dictionary = Mobs.ALL[type]


func _ready() -> void:
	var mesh := BoxMesh.new()
	mesh.size = _definition.size
	mesh.material = StandardMaterial3D.new()
	mesh.material.albedo_color = _definition.color
	_body.mesh = mesh
	_body.position.y = _definition.size.y / 2.0


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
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
	velocity.x = direction.x * _definition.speed
	velocity.z = direction.z * _definition.speed
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()


func is_winding_up() -> bool:
	return _windup > 0.0


## Rears up during the wind-up, so the attack can be seen coming. Guests call this directly.
func show_windup(active: bool) -> void:
	_body.scale.y = 1.6 if active else 1.0
