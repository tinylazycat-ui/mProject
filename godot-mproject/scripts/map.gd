extends Node3D
## Root of a playable map. Announces the map, and where the map has nights, brings on the
## dark, the mobs, and the Step 3 night check.
## In co-op the host runs every map that has players on it, so nothing here may assume that
## the host's own player is present.

const Maps := preload("res://data/maps.gd")
const Materials := preload("res://data/materials.gd")
const FurniturePiece := preload("res://scripts/furniture.gd")
const FURNITURE_SCENE := preload("res://scenes/prefabs/furniture.tscn")
const NIGHT_STEP := 3
const FADE_SECONDS := 1.5
## Sun, ambient light, and sky brightness.
const NIGHT_LIGHT := [0.15, 0.3, 0.15]

@export var map_id := ""
## How long the Step 3 night check lasts.
@export var night_seconds := 15.0

var is_night := false
var spawn_point := Vector3.ZERO
var removed: Array[String] = [] # Pickups and nodes from the map scene that are gone.
var changed := false # Set when guests on this map need to hear about a change.

var _entered_frame := 0
var _check_started := false
var _environment: Environment
var _day_light := []

@onready var _sun: DirectionalLight3D = $Sun


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		spawn_point = $PlayRig.position


func _enter_tree() -> void:
	_entered_frame = Engine.get_physics_frames() # Again whenever it moves to or from the background.


## Collision can only be tested a few physics frames after the map is loaded or moved.
func is_settled() -> bool:
	return Engine.get_physics_frames() - _entered_frame >= 3


func _ready() -> void:
	var map := Maps.get_map(map_id)
	if map.night:
		_start_night(map)
	SaveManager.furniture_changed.connect(_sync_furniture)
	_sync_furniture()
	Net.map_ready(self)


## Makes this map match the world save. Guests have a copy of that, so this is the same for them.
func _sync_furniture() -> void:
	var wanted := {}
	for piece: Dictionary in SaveManager.world.furniture:
		if piece.map == map_id:
			wanted["Furniture%d" % piece.uid] = piece
	for node in get_children():
		if node is FurniturePiece and not wanted.has(String(node.name)):
			remove_child(node) # At once, so its name is free again.
			node.queue_free()
	for piece_name: String in wanted:
		var piece: Dictionary = wanted[piece_name]
		var node := get_node_or_null(piece_name)
		var is_new := node == null
		if is_new:
			node = FURNITURE_SCENE.instantiate()
			node.name = piece_name
			node.uid = piece.uid
			node.item = piece.id
		node.position = Vector3(piece.pos[0], piece.pos[1], piece.pos[2]) # Also when it was moved.
		node.rotation.y = piece.yaw
		if is_new:
			add_child(node)
		else:
			node.reset_physics_interpolation()


## Server only: Net calls this for every player who arrives.
func greet(peer_id: int) -> void:
	var map := Maps.get_map(map_id)
	SaveManager.notify("%s (danger level %d)" % [map.name, map.danger_level], peer_id)
	if map.night:
		if is_night:
			SaveManager.notify("Night falls. Watch out for mobs.", peer_id)
		_try_start_check()


func _start_night(map: Dictionary) -> void:
	_environment = $WorldEnvironment.environment.duplicate()
	$WorldEnvironment.environment = _environment
	_day_light = [_sun.light_energy, _environment.ambient_light_energy, _environment.background_energy_multiplier]
	set_night(true)

	if not multiplayer.is_server():
		return
	var points: Array[Vector3] = []
	for marker: Node3D in $MobSpawns.get_children():
		points.append(marker.position)
	Combat.spawn_mobs(self, map.mobs, points)

	# Step 3 can also begin while already here, right after Step 2's harvest.
	SaveManager.story_changed.connect(_try_start_check)


func _try_start_check() -> void:
	var story: Dictionary = SaveManager.world.story
	if _check_started or story.completed or story.step != NIGHT_STEP or Net.players_on(self).is_empty():
		return
	_check_started = true
	set_night(true) # It may be day here, if an earlier try failed.
	SaveManager.set_story_flag("entered_wild")
	_notify_here("Survive for %d seconds." % int(night_seconds))
	_wait_for_morning()


# The tween belongs to this map, so the check is cancelled once everyone has left.
func _wait_for_morning() -> void:
	var tween := create_tween()
	tween.tween_interval(night_seconds)
	tween.tween_callback(_finish_check)


## Everyone on this map still standing eats one cooked food. One fed player is enough to pass.
func _finish_check() -> void:
	var standing: Array[int] = []
	for peer_id in Net.players_on(self):
		if not Combat.is_down(Net.players[peer_id]):
			standing.append(peer_id)
	if standing.is_empty():
		_wait_for_morning() # Alone, the knockout ends this map first.
		return
	set_night(false)
	var fed := false
	for peer_id in standing:
		fed = _eat(peer_id) or fed
	if fed:
		SaveManager.set_story_flag("survived_night")
	else:
		_check_started = false # The next arrival starts another try.
		_notify_here("No cooked food! Cook some at Home, then come back to try again.")


func _notify_here(text: String) -> void:
	for peer_id in Net.players_on(self):
		SaveManager.notify(text, peer_id)


func _eat(peer_id: int) -> bool:
	for id: String in Materials.ALL:
		if SaveManager.eat_item(id, peer_id):
			SaveManager.notify("You ate %s and made it to morning." % Materials.ALL[id].name, peer_id)
			return true
	return false


## Guests call this with what the host sends.
func set_night(night: bool) -> void:
	if night != is_night:
		is_night = night
		_fade_to(NIGHT_LIGHT if night else _day_light)
		changed = true


func _fade_to(light: Array) -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(_sun, "light_energy", light[0], FADE_SECONDS)
	tween.tween_property(_environment, "ambient_light_energy", light[1], FADE_SECONDS)
	tween.tween_property(_environment, "background_energy_multiplier", light[2], FADE_SECONDS)
