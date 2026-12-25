extends Node
## Autoload "Combat". The only place that spawns mobs, decides hits, and creates drops.
## Players and UI only ask (request_attack); the server checks everything itself.
## In single-player, multiplayer.is_server() is always true. When RPCs arrive in v0.5, they
## should find the player from get_remote_sender_id() and then call these same functions.

const Mobs := preload("res://data/mobs.gd")
const MOB_SCENE := preload("res://scenes/prefabs/mob.tscn")
const PICKUP_SCENE := preload("res://scenes/prefabs/pickup.tscn")
const RESPAWN_MAP := "res://scenes/home.tscn"

const PLAYER_REACH := 2.4
## Half-angle of the swing, as a dot product: 0.5 is 60 degrees to each side.
const PLAYER_ARC := 0.5
const PLAYER_COOLDOWN_MS := 450
## A little more than the range mobs start their attack from, so backing off dodges it.
const MOB_REACH := 1.7
const RESPAWN_SECONDS := 1.5

var _next_attack_ms := {} # Player instance ID -> time of their next allowed attack.


func _ready() -> void:
	SaveManager.progress_reset.connect(func() -> void: _next_attack_ms.clear())


func spawn_mobs(map: Node3D, counts: Dictionary, points: Array[Vector3]) -> void:
	if not multiplayer.is_server():
		return
	var free_points := points.duplicate()
	free_points.shuffle()
	for type: String in counts:
		for i: int in counts[type]:
			if free_points.is_empty():
				push_warning("Combat: not enough mob spawn points")
				return
			var mob := MOB_SCENE.instantiate()
			mob.type = type
			mob.position = free_points.pop_back()
			map.add_child(mob)


## Returns true if the swing happened, whether or not it hit anything.
func request_attack(player: Node3D, direction: Vector3) -> bool:
	if not multiplayer.is_server() or is_down(player) or not direction.is_finite():
		return false
	direction.y = 0.0
	direction = direction.normalized()
	var now := Time.get_ticks_msec()
	if direction.is_zero_approx() or now < _next_attack_ms.get(player.get_instance_id(), 0):
		return false
	_next_attack_ms[player.get_instance_id()] = now + PLAYER_COOLDOWN_MS
	for mob: Node3D in get_tree().get_nodes_in_group("mobs"):
		var offset := _flat_offset(player, mob)
		if offset.length() <= PLAYER_REACH and offset.normalized().dot(direction) >= PLAYER_ARC:
			_kill_mob(mob)
	return true


## A mob finished its wind-up. It only hits if the player is still in reach.
func mob_attack(mob: Node3D, player: Node3D) -> void:
	if not multiplayer.is_server() or is_down(player):
		return
	if _flat_offset(mob, player).length() <= MOB_REACH:
		_knock_out(player, Mobs.ALL[mob.type].name)


func is_down(player: Node3D) -> bool:
	return player.is_in_group("downed")


## The closest standing player within range, or null.
func nearest_player(mob: Node3D, max_distance: float) -> Node3D:
	var nearest: Node3D = null
	for player: Node3D in get_tree().get_nodes_in_group("player"):
		var distance := _flat_offset(mob, player).length()
		if distance <= max_distance and not is_down(player):
			nearest = player
			max_distance = distance
	return nearest


func _kill_mob(mob: Node3D) -> void:
	var definition: Dictionary = Mobs.ALL[mob.type]
	mob.remove_from_group("mobs") # So one mob can't be killed, and drop, twice.
	SaveManager.notify("%s defeated" % definition.name)
	_drop_item(mob.get_parent(), definition.drop, mob.position)
	mob.queue_free()


## Drops are ordinary floor pickups, so they reach the inventory the same way.
func _drop_item(map: Node3D, item: String, position: Vector3) -> void:
	var pickup := PICKUP_SCENE.instantiate()
	pickup.item = item
	pickup.position = Vector3(position.x, 0.0, position.z)
	map.add_child.call_deferred(pickup)


## Placeholder for dying: no penalty, back to Home after a moment.
func _knock_out(player: Node3D, attacker: String) -> void:
	player.add_to_group("downed")
	player.set_physics_process(false)
	player.rotation.x = -PI / 2.0
	SaveManager.notify("Knocked out by a %s!" % attacker)
	get_tree().create_timer(RESPAWN_SECONDS).timeout.connect(_respawn.bind(player.get_instance_id()))


func _respawn(player_id: int) -> void:
	_next_attack_ms.erase(player_id)
	if is_instance_id_valid(player_id): # Otherwise the map already changed.
		SaveManager.save_all()
		get_tree().change_scene_to_file(RESPAWN_MAP)


func _flat_offset(from: Node3D, to: Node3D) -> Vector3:
	var offset := to.global_position - from.global_position
	offset.y = 0.0
	return offset
