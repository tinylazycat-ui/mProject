extends Node
## Autoload "Combat". The only place that spawns mobs, decides hits, and creates drops.
## Players and UI only ask, through Net; the server checks everything itself.
## In single-player, multiplayer.is_server() is always true.

const Mobs := preload("res://data/mobs.gd")
const MOB_SCENE := preload("res://scenes/prefabs/mob.tscn")
const PICKUP_SCENE := preload("res://scenes/prefabs/pickup.tscn")

## A little more than the range mobs start their attack from, so backing off dodges it.
const MOB_REACH := 1.7
const RESPAWN_SECONDS := 1.5
const CRIT_MULTIPLIER := 2.0
## Moving farther than this ends a rest.
const REST_DISTANCE := 0.3
## Per second. Each starts again this long after stamina was last used, or health was last lost.
const STAMINA_REGEN := 30.0
const STAMINA_LOCKOUT_MS := 800
const HEALTH_REGEN := 1.0
const HEALTH_LOCKOUT_MS := 5000
const TIRED_NOTICE_MS := 1500
## Per second, so a full bar lasts about 8 minutes. Hunger never hurts: while hungry, stamina
## comes back slower and health not at all.
const FOOD_DRAIN := 0.2
const HUNGRY_STAMINA_FACTOR := 0.5
const EAT_COOLDOWN_MS := 5000
const FULL_MARGIN := 1.0 # Food this close to the maximum counts as full.

var _next_id := 1 # For unique mob and drop names, which guests use to match them up.
var _next_action_ms := {} # Player instance ID -> time of their next allowed attack or tool use.
# Peer ID -> time. By peer, so changing maps doesn't cut a lockout short.
var _stamina_lock_ms := {}
var _health_lock_ms := {}
var _tired_notice_ms := {}
var _next_meal_ms := {} # Only while waiting for it.
var _resting := {} # Peer ID -> [recovery multiplier, where they rest].


func _ready() -> void:
	SaveManager.progress_reset.connect(_clear_timers)


func _clear_timers() -> void:
	_next_action_ms.clear()
	for timers in _peer_timers():
		timers.clear()


## For a guest who left.
func forget_peer(peer_id: int) -> void:
	for timers in _peer_timers():
		timers.erase(peer_id)


func _peer_timers() -> Array[Dictionary]:
	return [_stamina_lock_ms, _health_lock_ms, _tired_notice_ms, _next_meal_ms, _resting]


## Regeneration and hunger. Guests get theirs from the host.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or Net.state == Net.State.JOINED:
		return
	var now := Time.get_ticks_msec()
	for peer_id: int in Net.players:
		if is_down(Net.players[peer_id]):
			continue
		var was_hungry := SaveManager.is_hungry(peer_id)
		SaveManager.change_food(-FOOD_DRAIN * delta, peer_id)
		var hungry := SaveManager.is_hungry(peer_id)
		if hungry and not was_hungry:
			SaveManager.notify("You are hungry. Eat something (Tab).", peer_id)
		if _next_meal_ms.has(peer_id) and now >= _next_meal_ms[peer_id]:
			_next_meal_ms.erase(peer_id)
			SaveManager.notify("You can eat again.", peer_id)
		var recovery := _rest_factor(Net.players[peer_id])
		if now >= _stamina_lock_ms.get(peer_id, 0):
			SaveManager.change_stamina(STAMINA_REGEN * (HUNGRY_STAMINA_FACTOR if hungry else 1.0) * recovery * delta, peer_id)
		if not hungry and now >= _health_lock_ms.get(peer_id, 0):
			SaveManager.change_health(HEALTH_REGEN * recovery * delta, peer_id)


## Every attack and tool use goes through here. Checks the cooldown and stamina from the item's
## stats, and uses them up. If it returns false nothing was spent, and the action must not happen.
func begin_action(player: Node3D, stats: Dictionary) -> bool:
	if not multiplayer.is_server() or is_down(player) or player.is_rolling() or stats.is_empty():
		return false
	var now := Time.get_ticks_msec()
	var peer_id: int = player.peer_id
	if now < _next_action_ms.get(player.get_instance_id(), 0):
		return false
	if not _use_stamina(peer_id, stats.stamina):
		return false
	_next_action_ms[player.get_instance_id()] = now + int(stats.cooldown * 1000.0)
	return true


## Returns true if the roll starts. It is free; its only cooldown is the roll itself, so the next
## one can start as soon as it ends. It also cuts short an attack's cooldown, so that attacks
## continue right out of it. Nothing else is allowed until it ends, and mobs miss in the meantime.
func request_roll(player: Node3D, direction: Vector3) -> bool:
	if not multiplayer.is_server() or is_down(player) or player.is_rolling() or not direction.is_finite():
		return false
	direction.y = 0.0
	if direction.is_zero_approx():
		return false
	_resting.erase(player.peer_id)
	_next_action_ms.erase(player.get_instance_id())
	return true


## Returns false, and uses nothing, if there isn't enough. Any effort also ends a rest.
func _use_stamina(peer_id: int, cost: float) -> bool:
	if cost <= 0.0:
		_resting.erase(peer_id)
		return true
	var now := Time.get_ticks_msec()
	if SaveManager.stamina(peer_id) < cost:
		if now >= _tired_notice_ms.get(peer_id, 0): # Not for every click.
			_tired_notice_ms[peer_id] = now + TIRED_NOTICE_MS
			SaveManager.notify("Too tired. Rest a moment.", peer_id)
		return false
	SaveManager.change_stamina(-cost, peer_id)
	_stamina_lock_ms[peer_id] = now + STAMINA_LOCKOUT_MS
	_resting.erase(peer_id)
	return true


## Furniture calls this. Recovery is multiplied until the player moves, acts, or is hit.
func rest(player: Node3D, multiplier: float) -> void:
	if multiplayer.is_server() and not is_down(player):
		_resting[player.peer_id] = [multiplier, player.global_position]
		SaveManager.notify("You rest. Health and stamina return faster until you move.", player.peer_id)


func _rest_factor(player: Node3D) -> float:
	if not _resting.has(player.peer_id):
		return 1.0
	var resting: Array = _resting[player.peer_id]
	if player.global_position.distance_to(resting[1]) > REST_DISTANCE:
		_resting.erase(player.peer_id)
		return 1.0
	return resting[0]


## A refused meal uses nothing up and doesn't start the cooldown.
func request_eat(player: Node3D, id: String) -> void:
	if not multiplayer.is_server() or is_down(player) or not SaveManager.is_food(id):
		return
	var peer_id: int = player.peer_id
	var wait: int = _next_meal_ms.get(peer_id, 0) - Time.get_ticks_msec()
	if wait > 0:
		SaveManager.notify("You just ate. You can eat again in %d s." % ceili(wait / 1000.0), peer_id)
	elif SaveManager.food(peer_id) >= SaveManager.MAX_FOOD - FULL_MARGIN \
			and SaveManager.health(peer_id) >= SaveManager.MAX_HEALTH and SaveManager.stamina(peer_id) >= SaveManager.MAX_STAMINA:
		SaveManager.notify("You are full.", peer_id)
	elif SaveManager.eat_item(id, peer_id):
		_next_meal_ms[peer_id] = Time.get_ticks_msec() + EAT_COOLDOWN_MS
		SaveManager.notify("You ate %s." % SaveManager.item_name(id), peer_id)
		SaveManager.save_all()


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


## Returns how many mobs were hit, or -1 if the attack isn't allowed right now.
## The stats come from SaveManager.attack_stats() or skill_stats(), and alone decide reach and arc.
func request_attack(player: Node3D, direction: Vector3, stats: Dictionary) -> int:
	if not multiplayer.is_server() or is_down(player) or not direction.is_finite():
		return -1
	direction.y = 0.0
	direction = direction.normalized()
	if direction.is_zero_approx() or not begin_action(player, stats):
		return -1
	var hits := 0
	for mob: Node3D in get_tree().get_nodes_in_group("mobs"):
		var offset := _flat_offset(player, mob)
		if _same_map(player, mob) and offset.length() <= stats.reach and offset.normalized().dot(direction) >= cos(deg_to_rad(stats.arc)):
			_hit_mob(mob, player.peer_id, stats, offset.normalized())
			hits += 1
	return hits


func _hit_mob(mob: Node3D, attacker_id: int, stats: Dictionary, away: Vector3) -> void:
	var crit: bool = randf() < stats.crit
	var damage: float = stats.damage * (CRIT_MULTIPLIER if crit else 1.0)
	mob.hp -= damage
	Net.show_hit(mob, damage, crit, mob.hp <= 0.0)
	SaveManager.log_combat("%sYou hit %s for %d." % ["CRIT! " if crit else "", Mobs.ALL[mob.type].name, roundi(damage)], attacker_id)
	if mob.hp <= 0.0:
		_kill_mob(mob, attacker_id)
	else:
		mob.stagger(away * stats.knockback, stats.hit_stop)


## A quick flash where a hit landed, bigger for a defeat. Only for looks.
func show_burst(map: Node3D, position: Vector3, big: bool) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.9, 0.5, 0.8)
	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	mesh.material = material
	var burst := MeshInstance3D.new()
	burst.mesh = mesh
	burst.position = position + Vector3.UP * 0.5
	burst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # The tween moves it, not physics.
	map.add_child(burst)
	var tween := burst.create_tween().set_parallel()
	tween.tween_property(burst, "scale", Vector3.ONE * (4.0 if big else 2.0), 0.2)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.2)
	tween.chain().tween_callback(burst.queue_free)


## A number that rises and fades. It belongs to the map, not to what was hit, so it outlives
## a defeated mob and goes away with the map at the latest.
func show_damage(map: Node3D, position: Vector3, damage: float, on_player: bool, crit: bool) -> void:
	var label := Label3D.new()
	label.text = "CRIT %d!" % roundi(damage) if crit else str(roundi(damage))
	label.modulate = Color(1.0, 0.25, 0.2) if on_player else Color(1.0, 0.85, 0.1) if crit else Color.WHITE
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.01
	label.font_size = 80 if crit else 48
	label.outline_size = 28 if crit else 12
	label.position = position + Vector3(randf_range(-0.3, 0.3), 1.8, 0.0)
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # As above.
	map.add_child(label)
	var tween := label.create_tween().set_parallel()
	if crit: # Slams in.
		tween.tween_property(label, "pixel_size", label.pixel_size, 0.12).from(label.pixel_size * 2.0)
	tween.tween_property(label, "position:y", label.position.y + 1.0, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.4).set_delay(0.3)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.4).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


## A mob finished its wind-up. It only hits if the player is still in reach.
func mob_attack(mob: Node3D, player: Node3D) -> void:
	if not multiplayer.is_server() or is_down(player):
		return
	if _same_map(mob, player) and _flat_offset(mob, player).length() <= MOB_REACH:
		var peer_id: int = player.peer_id
		var mob_name: String = Mobs.ALL[mob.type].name
		if player.is_rolling():
			SaveManager.log_combat("You dodged %s." % mob_name, peer_id)
			return
		var damage := maxf(Mobs.ALL[mob.type].damage - SaveManager.armor(peer_id), 1.0)
		SaveManager.change_health(-damage, peer_id)
		_health_lock_ms[peer_id] = Time.get_ticks_msec() + HEALTH_LOCKOUT_MS
		_resting.erase(peer_id)
		Net.show_hit(player, damage, false, false)
		SaveManager.log_combat("%s hit you for %d." % [mob_name, roundi(damage)], peer_id)
		if SaveManager.health(peer_id) <= 0.0:
			_knock_out(player, mob_name)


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
	SaveManager.log_combat("%s defeated." % definition.name, killer_id)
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


## Placeholder for dying: no penalty. You wake up rested at your checkpoint, alone or in co-op.
func _knock_out(player: Node3D, attacker: String) -> void:
	player.set_down(true)
	SaveManager.notify("Knocked out by a %s!" % attacker, player.peer_id)
	SaveManager.log_combat("Knocked out by a %s!" % attacker, player.peer_id)
	get_tree().create_timer(RESPAWN_SECONDS).timeout.connect(_respawn.bind(player.get_instance_id()))


func _respawn(player_id: int) -> void:
	_next_action_ms.erase(player_id)
	if not is_instance_id_valid(player_id): # The map changed, or the guest left.
		return
	if not multiplayer.is_server(): # Joined someone else's world in the meantime.
		return
	var player: Node3D = instance_from_id(player_id)
	if not Net.players.has(player.peer_id): # Leaving this very frame.
		return
	SaveManager.change_health(SaveManager.MAX_HEALTH, player.peer_id)
	SaveManager.change_stamina(SaveManager.MAX_STAMINA, player.peer_id)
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
