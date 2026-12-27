extends Node
## Autoload "Combat". The only place that spawns mobs, decides hits, and creates drops.
## Players and UI only ask, through Net; the server checks everything itself.
## In single-player, multiplayer.is_server() is always true.

const Mobs := preload("res://data/mobs.gd")
const MOB_SCENE := preload("res://scenes/prefabs/mob.tscn")
const PICKUP_SCENE := preload("res://scenes/prefabs/pickup.tscn")

## Half-angle of the swing, as a dot product: 0.5 is 60 degrees to each side.
const PLAYER_ARC := 0.5
const PLAYER_COOLDOWN_MS := 450
## A little more than the range mobs start their attack from, so backing off dodges it.
const MOB_REACH := 1.7
const RESPAWN_SECONDS := 1.5

var _next_id := 1 # For unique mob and drop names, which guests use to match them up.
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
			map.add_child(make_mob("Mob%d" % _take_id(), type, free_points.pop_back()))


## Returns true if the swing happened, whether or not it hit anything.
func request_attack(player: Node3D, direction: Vector3) -> bool:
	if not multiplayer.is_server() or is_down(player) or not direction.is_finite():
		return false
	var stats := SaveManager.attack_stats(player.peer_id)
	if stats.is_empty():
		return false
	direction.y = 0.0
	direction = direction.normalized()
	var now := Time.get_ticks_msec()
	if direction.is_zero_approx() or now < _next_attack_ms.get(player.get_instance_id(), 0):
		return false
	_next_attack_ms[player.get_instance_id()] = now + PLAYER_COOLDOWN_MS
	for mob: Node3D in get_tree().get_nodes_in_group("mobs"):
		var offset := _flat_offset(player, mob)
		if _same_map(player, mob) and offset.length() <= stats.reach and offset.normalized().dot(direction) >= PLAYER_ARC:
			_kill_mob(mob, player.peer_id)
	return true


## A mob finished its wind-up. It only hits if the player is still in reach.
func mob_attack(mob: Node3D, player: Node3D) -> void:
	if not multiplayer.is_server() or is_down(player):
		return
	if _same_map(mob, player) and _flat_offset(mob, player).length() <= MOB_REACH:
		_knock_out(player, Mobs.ALL[mob.type].name)


func is_down(player: Node3D) -> bool:
	return player.is_in_group("downed")


## The closest standing player within range, or null.
func nearest_player(mob: Node3D, max_distance: float) -> Node3D:
	var nearest: Node3D = null
	for player: Node3D in get_tree().get_nodes_in_group("player"):
		var distance := _flat_offset(mob, player).length()
		if distance <= max_distance and _same_map(mob, player) and not is_down(player):
			nearest = player
			max_distance = distance
	return nearest


func _kill_mob(mob: Node3D, killer_id: int) -> void:
	var definition: Dictionary = Mobs.ALL[mob.type]
	mob.remove_from_group("mobs") # So one mob can't be killed, and drop, twice.
	SaveManager.notify("%s defeated" % definition.name, killer_id)
	_drop_item(mob.get_parent(), definition.drop, mob.position)
	mob.queue_free()


## Drops are ordinary floor pickups, so they reach the inventory the same way.
func _drop_item(map: Node3D, item: String, position: Vector3) -> void:
	map.add_child.call_deferred(make_drop("Drop%d" % _take_id(), item, Vector3(position.x, 0.0, position.z)))
	map.changed = true


func make_mob(mob_name: String, type: String, position: Vector3) -> Node3D:
	var mob := MOB_SCENE.instantiate()
	mob.name = mob_name
	mob.type = type
	mob.position = position
	return mob


func make_drop(drop_name: String, item: String, position: Vector3) -> Node3D:
	var drop := PICKUP_SCENE.instantiate()
	drop.name = drop_name
	drop.item = item
	drop.position = position
	drop.add_to_group("drops")
	return drop


func _take_id() -> int:
	_next_id += 1
	return _next_id - 1


## Placeholder for dying: no penalty. You wake up at your checkpoint, alone or in co-op.
func _knock_out(player: Node3D, attacker: String) -> void:
	player.set_down(true)
	SaveManager.notify("Knocked out by a %s!" % attacker, player.peer_id)
	get_tree().create_timer(RESPAWN_SECONDS).timeout.connect(_respawn.bind(player.get_instance_id()))


func _respawn(player_id: int) -> void:
	_next_attack_ms.erase(player_id)
	if not is_instance_id_valid(player_id): # The map changed, or the guest left.
		return
	var player: Node3D = instance_from_id(player_id)
	var checkpoint := SaveManager.checkpoint(player.peer_id)
	if Net.is_online() and checkpoint == Net.map_of(player).map_id:
		player.global_position = Net.spawn_position(player.peer_id)
		player.reset_physics_interpolation()
		player.set_down(false)
	else:
		SaveManager.save_all()
		Net.change_map(checkpoint, player.peer_id)


## On the host, several maps can be loaded at once, all around the same coordinates.
func _same_map(a: Node3D, b: Node3D) -> bool:
	return a.get_world_3d() == b.get_world_3d()


func _flat_offset(from: Node3D, to: Node3D) -> Vector3:
	var offset := to.global_position - from.global_position
	offset.y = 0.0
	return offset
