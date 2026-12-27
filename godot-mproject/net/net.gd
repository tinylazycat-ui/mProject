extends Node
## Autoload "Net". Runs the co-op session, and holds every RPC in the game, so all checks on
## incoming messages are in this one file.
##
## Offline and hosting are the same to the rest of the game: multiplayer.is_server() is true
## and changes apply directly. Guests only send requests (move, attack, interact, reset) and
## show what the host sends back.
##
## Players travel separately. The host's own map is the current scene, as in single-player.
## Any other map with guests on it runs unseen in a SubViewport with a 3D world of its own,
## and is unloaded when the last of them leaves.
##
## Test options, after "--" on the command line: --host, --join, --port=28450, --profile=name

signal session_changed

enum State { OFFLINE, HOSTING, JOINING, JOINED }
enum AttackAction { NONE, PRIMARY, SKILL }
## What the item panels can ask for.
enum ItemAction { EQUIP, UNEQUIP, EAT, STORE, TAKE, CRAFT, RECYCLE, TRASH }

const Maps := preload("res://data/maps.gd")
const Mobs := preload("res://data/mobs.gd")
const Materials := preload("res://data/materials.gd")
const Interactable := preload("res://scripts/interactable.gd")
const Portal := preload("res://scripts/portal.gd")
const HarvestNode := preload("res://scripts/harvest_node.gd")
const FurniturePiece := preload("res://scripts/furniture.gd")
const PLAYER_SCENE := preload("res://scenes/prefabs/player.tscn")
const PLAY_RIG_SCENE := preload("res://scenes/prefabs/play_rig.tscn")

## Shown on the HUD and compared before anyone can join. Change it for every build you share.
const GAME_VERSION := "v0.6.5"
const HOST_ID := 1
## Bump when RPCs change. Mismatched guests are turned away.
const PROTOCOL := 10
const LOCAL_ADDRESS := "127.0.0.1"
## Lets other PCs on the LAN connect. Only used when asked for; hosting is local by default.
const ALL_INTERFACES := "*"
const DEFAULT_PORT := 28450
const MAX_CLIENTS := 3
const JOIN_TIMEOUT := 5.0
const HELLO_TIMEOUT_MS := 5000
## Without fresh input for this long, a guest's character stops.
const INPUT_TIMEOUT_MS := 300
const MAX_MOVES_PER_SECOND := 120
const MAX_ACTIONS_PER_SECOND := 15
## Going this many times over a limit is flooding, and gets the guest disconnected.
const FLOOD_FACTOR := 10
const MAX_PATH_LENGTH := 64
const MAX_ID_LENGTH := 32
const SNAPSHOT_SECONDS := 1.0 / 30.0
const GUEST_SMOOTHING := 20.0
## Farther than this is a teleport (respawn), so don't glide there.
const SNAP_DISTANCE := 3.0
## How far around a blocked spot to look for a clear one.
const SEARCH_RADIUS := 8.0
const SEARCH_STEP := 0.5
const SEARCH_DIRECTIONS := 12
## Longest pause a swing can have, in seconds.
const MAX_HIT_STOP := 0.2
const TOOL_HIT_STOP := 0.06
const TOOL_REACH := 2.4
const TOOL_ARC := 60.0
## Limits for showing a swing on a guest.
const MAX_REACH := 10.0
const MAX_ARC := 180.0
## Furniture must stay this far from where players arrive, and turns in steps of this angle.
const ENTRANCE_CLEARANCE := 1.5
const FURNITURE_YAW_STEP := PI / 4.0
## How far from the player furniture can be put, and how much more the host accepts, because a
## guest sees themselves slightly behind.
const PLACE_REACH := 4.0
const PLACE_TOLERANCE := 0.75
## By session slot: the host is slot 0, and each guest gets the lowest free one.
const SLOT_COLORS: Array[Color] = [
	Color(0.25, 0.5, 0.85), # Blue
	Color(0.9, 0.5, 0.2), # Orange
	Color(0.3, 0.7, 0.35), # Green
	Color(0.65, 0.4, 0.8), # Purple
]

var state := State.OFFLINE
var port := DEFAULT_PORT
var players := {} # Peer ID -> their character. The host has everyone; guests only who is on their map.

var roster := {} # Peer ID -> [slot, name], for everyone in the session. The host decides it.

var _peers := {} # Host only: peer ID -> connection record, see _on_peer_connected.
var _refused := {} # Host only: peer IDs with another game version, until they are gone.
var _map: Node3D = null # The map this machine's own player is on. Null while it loads.
var _map_id := "home"
var _maps := {} # Server only: map ID -> every loaded map, including the one above.
var _map_serial := -1 # Guest only: which of the host's _load_map calls we are on.
var _held_direction := Vector3.ZERO # Guest only: see hold_attack().
var _held_action: int = AttackAction.NONE
var _snapshot_timer := 0.0
var _targets := {} # Guest only: node -> latest [position, yaw] from the host.


func _ready() -> void:
	# Guests can't message each other, and no message can carry an object.
	multiplayer.server_relay = false
	multiplayer.allow_object_decoding = false
	# Versions are compared before a peer is let in. Until then, RPCs don't work in either direction.
	multiplayer.auth_callback = _on_version_received
	multiplayer.peer_authenticating.connect(_send_version)
	multiplayer.peer_authentication_failed.connect(func(peer_id: int) -> void: _refused.erase(peer_id))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_drop_peer)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_end_session.bind("Could not join."), CONNECT_DEFERRED)
	multiplayer.server_disconnected.connect(_on_host_lost, CONNECT_DEFERRED)
	SaveManager.story_changed.connect(_send_world)
	SaveManager.stash_changed.connect(_send_world)
	SaveManager.furniture_changed.connect(_send_world)
	SaveManager.guest_changed.connect(_send_guest)
	SaveManager.guest_notified.connect(_send_notice)
	_reset_roster()
	_read_command_line()


func _exit_tree() -> void:
	if state == State.HOSTING:
		SaveManager.save_all() # Guests keep what they picked up, as when hosting is stopped.
	multiplayer.multiplayer_peer.close() # Tell the others right away instead of timing out.


#region Session

func is_supported() -> bool:
	return not OS.has_feature("web")


func is_online() -> bool:
	return state == State.HOSTING or state == State.JOINED


func guest_count() -> int:
	return SaveManager.guests.size()


func host(address := LOCAL_ADDRESS) -> bool:
	if state != State.OFFLINE or not is_supported():
		return false
	var peer: MultiplayerPeer = _make_transport().create_host(address, port, MAX_CLIENTS)
	if peer == null:
		SaveManager.notify("Could not host on port %d. Is it already in use?" % port)
		return false
	multiplayer.multiplayer_peer = peer
	_reset_roster()
	_set_state(State.HOSTING)
	SaveManager.notify("Hosting on %s, port %d" % ["all interfaces" if address == ALL_INTERFACES else address, port])
	return true


func join(address := LOCAL_ADDRESS) -> bool:
	if state != State.OFFLINE or not is_supported():
		return false
	var peer: MultiplayerPeer = _make_transport().create_client(address, port)
	if peer == null:
		SaveManager.notify("Could not join.")
		return false
	multiplayer.multiplayer_peer = peer
	_set_state(State.JOINING)
	SaveManager.notify("Joining %s:%d..." % [address, port])
	get_tree().create_timer(JOIN_TIMEOUT).timeout.connect(_on_join_timeout.bind(peer))
	return true


func leave() -> void:
	_end_session("You left the session." if state == State.JOINED else "Stopped hosting." if state == State.HOSTING else "Cancelled.")


func _make_transport() -> RefCounted:
	# Loaded only when needed, because web builds may not have ENet at all.
	return load("res://net/enet_transport.gd").new()


func _read_command_line() -> void:
	var arguments := OS.get_cmdline_user_args()
	for argument in arguments:
		if argument.begins_with("--port="):
			var value := argument.trim_prefix("--port=")
			if value.is_valid_int() and int(value) >= 1024 and int(value) <= 65535:
				port = int(value)
			else:
				push_warning("Net: ignored bad port %s" % value.left(16))
	if "--host" in arguments:
		host()
	elif "--join" in arguments:
		join()


func _set_state(new_state: State) -> void:
	state = new_state
	session_changed.emit()


## Host and guest both send theirs, so each can tell its own player about a mismatch.
func _send_version(peer_id: int) -> void:
	multiplayer.send_auth(peer_id, GAME_VERSION.to_utf8_buffer())


func _on_version_received(peer_id: int, data: PackedByteArray) -> void:
	if _refused.has(peer_id):
		return
	if data == GAME_VERSION.to_utf8_buffer():
		multiplayer.complete_auth(peer_id)
		return
	var other: String = SaveManager.clean_name(data.slice(0, SaveManager.MAX_NAME_LENGTH).get_string_from_ascii())
	if state == State.HOSTING:
		# Never let in. The guest leaves once it has our version, or is dropped after auth_timeout.
		# Disconnecting it right here could lose the message that tells it why.
		_refused[peer_id] = true
		SaveManager.notify("Turned a player away: they have %s, you have %s." % [other, GAME_VERSION])
	else:
		# Deferred: the connection can't be replaced while it is being read.
		_on_version_mismatch.call_deferred(other)


func _on_version_mismatch(host_version: String) -> void:
	if state != State.JOINING:
		return
	var message := "Version mismatch: the host has %s, you have %s. You both need the same version." % [host_version, GAME_VERSION]
	_end_session(message)
	_show_dialog(message)


func _on_connected() -> void:
	SaveManager.begin_guest_session()
	_map_serial = -1 # Until the host says which map to load.
	_maps.clear()
	roster.clear()
	_set_state(State.JOINED)
	_hello.rpc_id(HOST_ID, PROTOCOL, SaveManager.guest_token(), SaveManager.settings.name)


func _on_join_timeout(peer: MultiplayerPeer) -> void:
	if state == State.JOINING and multiplayer.multiplayer_peer == peer:
		_end_session("Could not join. Is the host running?")


## Guest only: the host quit, stopped hosting, dropped out, or turned us away.
func _on_host_lost() -> void:
	if state == State.OFFLINE:
		return
	var message := "Host left the session. You are back in your own world."
	if state == State.JOINING or _map_serial < 0: # Never let in, so most likely turned away.
		message = "The host ended the connection before you got in. Are both copies the same version?"
	_end_session(message)
	_show_dialog(message)


## Stays up until dismissed. A child of Net, so it survives the map change.
func _show_dialog(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Co-op"
	dialog.dialog_text = message
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


## Every way a session can end, for host and guest alike. Safe to call twice.
func _end_session(message: String) -> void:
	if state == State.OFFLINE:
		return
	var was_joined := state == State.JOINED
	var was_hosting := state == State.HOSTING
	if was_hosting:
		for peer_id: int in _peers.keys():
			_drop_peer(peer_id)
		SaveManager.save_all()
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_peers.clear()
	_refused.clear()
	_reset_roster()
	_set_state(State.OFFLINE)
	if was_joined:
		# The current map belongs to the host's world, so go back to our own Home.
		SaveManager.end_guest_session()
		players.clear()
		change_map("home")
		get_tree().scene_changed.connect(SaveManager.notify.bind(message), CONNECT_ONE_SHOT)
	else:
		SaveManager.notify(message)

#endregion
#region Names and colors

## Takes effect right away offline, otherwise from the next session.
func set_player_name(text: String) -> void:
	var cleaned: String = SaveManager.clean_name(text)
	if cleaned == SaveManager.settings.name:
		return
	SaveManager.settings.name = cleaned
	SaveManager.save_settings()
	if state == State.OFFLINE:
		_reset_roster()
		_dress_all()


## Only changes this screen.
func set_nametags(enabled: bool) -> void:
	SaveManager.settings.nametags = enabled
	SaveManager.save_settings()
	_dress_all()


## Just this machine's player, as the host of its own world.
func _reset_roster() -> void:
	roster = { HOST_ID: _roster_entry(0, SaveManager.settings.name) }


func _roster_entry(slot: int, wanted_name: String) -> Array:
	var cleaned: String = SaveManager.clean_name(wanted_name)
	return [slot, "Player %d" % (slot + 1) if cleaned.is_empty() else cleaned]


func local_name() -> String:
	var entry: Array = roster.get(multiplayer.get_unique_id(), [])
	return entry[1] if not entry.is_empty() else _roster_entry(0, SaveManager.settings.name)[1]


func _free_slot() -> int:
	var taken := roster.values().map(func(entry: Array) -> int: return entry[0])
	var slot := 1
	while slot in taken:
		slot += 1
	return slot


func _dress(peer_id: int) -> void:
	var entry: Array = roster.get(peer_id, [0, ""]) # Missing only until the host's list arrives.
	players[peer_id].tint(SLOT_COLORS[entry[0]])
	players[peer_id].set_nametag(entry[1], SaveManager.settings.nametags)


func _dress_all() -> void:
	for peer_id: int in players:
		_dress(peer_id)

#endregion
#region Host: guests coming and going

func _on_peer_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		_peers[peer_id] = {
			"welcomed": false, # Said hello with the right protocol.
			"connected_ms": Time.get_ticks_msec(),
			"map_id": "", # The map they are on, or are loading.
			"map_serial": 0, # Goes up with each map they load, so late messages about old ones are ignored.
			"map_loaded": false,
			"direction": Vector3.ZERO,
			"direction_ms": 0,
			"aim": Vector3.ZERO, # As old as the direction.
			"action": AttackAction.NONE,
			"rates": {}, # Message kind -> [second, count].
		}


func _drop_peer(peer_id: int) -> void:
	if not _peers.has(peer_id):
		return
	var welcomed: bool = _peers[peer_id].welcomed
	var map_id: String = _peers[peer_id].map_id
	_peers.erase(peer_id)
	_remove_avatar(peer_id)
	_unload_if_empty(map_id)
	SaveManager.remove_guest(peer_id)
	Combat.forget_peer(peer_id)
	roster.erase(peer_id)
	if welcomed:
		_send_roster()
		SaveManager.save_all()
		SaveManager.notify_all("A player left.")
		session_changed.emit()


func _kick(peer_id: int, reason: String) -> void:
	push_warning("Net: disconnecting peer %d: %s" % [peer_id, reason])
	multiplayer.multiplayer_peer.disconnect_peer(peer_id)
	_drop_peer(peer_id)


## Puts a guest's character on the map, once both sides have it loaded. Tried every tick.
func _admit(peer_id: int) -> void:
	var map: Node3D = _maps.get(_peers[peer_id].map_id)
	if map == null or players.has(peer_id) or not _peers[peer_id].map_loaded or not map.is_settled():
		return
	_add_avatar(map, peer_id, _arrival_position(map, peer_id))
	_send_map_state(map, peer_id)
	map.greet(peer_id)


## A guest's last spot on this map, or the nearest clear one. If there is none, or they came
## by portal, the same around the entrance.
func _arrival_position(map: Node3D, peer_id: int) -> Vector3:
	var entrance := spawn_position(peer_id)
	for origin: Variant in [SaveManager.last_position(peer_id), entrance]:
		if origin == null:
			continue
		if _is_clear(map, origin):
			return origin
		var radius := SEARCH_STEP
		while radius <= SEARCH_RADIUS:
			for i in SEARCH_DIRECTIONS:
				var spot: Vector3 = origin + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / SEARCH_DIRECTIONS) * radius
				if _is_clear(map, spot):
					return spot
			radius += SEARCH_STEP
	return entrance


## True if a character fits here: on the ground, touching nothing solid, and not in a portal.
func _is_clear(map: Node3D, spot: Vector3) -> bool:
	var ground: Variant = _ground_below(map, spot)
	if ground == null:
		return false
	var body := CapsuleShape3D.new() # Like player.tscn's, but slimmer, so standing against a wall is fine.
	body.radius = 0.38
	body.height = 1.8
	return not _is_blocked(map, body, Transform3D(Basis.IDENTITY, ground + Vector3.UP * 1.0)) # Just off the ground.


## The point on the ground at a spot, or null if something else than "ignored" is standing there.
func _ground_below(map: Node3D, spot: Vector3, ignored: Node = null) -> Variant:
	# From high above, because _is_blocked() can't tell when it is deep inside a big
	# prop: those are hollow to the physics engine. This hits their top instead of the ground.
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 20.0, spot + Vector3.DOWN)
	var ground := map.get_world_3d().direct_space_state.intersect_ray(ray)
	if ignored != null and not ground.is_empty() and ignored.is_ancestor_of(ground.collider):
		ray.exclude = [ground.rid]
		ground = map.get_world_3d().direct_space_state.intersect_ray(ray)
	if ground.is_empty() or absf(ground.position.y - spot.y) > 0.3:
		return null
	return ground.position


## True if the shape touches anything solid but "ignored", or a portal.
func _is_blocked(map: Node3D, shape: Shape3D, where: Transform3D, ignored: Node = null) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = where
	query.collide_with_areas = true
	for hit in map.get_world_3d().direct_space_state.intersect_shape(query):
		if ignored != null and ignored.is_ancestor_of(hit.collider):
			continue
		if not hit.collider is Area3D or hit.collider is Portal:
			return true
	return false


func _add_avatar(map: Node3D, peer_id: int, position: Vector3) -> void:
	var avatar := PLAYER_SCENE.instantiate()
	avatar.name = "Player%d" % peer_id
	avatar.peer_id = peer_id
	avatar.position = position
	map.add_child(avatar)
	players[peer_id] = avatar
	_dress(peer_id)


func _remove_avatar(peer_id: int) -> void:
	if players.has(peer_id):
		_targets.erase(players[peer_id])
		players[peer_id].queue_free()
		players.erase(peer_id)

#endregion
#region Maps

## Moves one player to another map; everyone else stays put. Host or offline only.
func change_map(map_id: String, peer_id := HOST_ID) -> void:
	if not multiplayer.is_server() or not Maps.ALL.has(map_id):
		return
	if peer_id == HOST_ID:
		_move_self(map_id)
	elif _peers.has(peer_id):
		SaveManager.set_location(map_id, null, peer_id)
		_move_guest(peer_id, map_id)


## Starts everyone over on one map. Call unload_maps() first.
func gather(map_id: String) -> void:
	_move_self(map_id)
	for peer_id: int in _peers:
		if _peers[peer_id].welcomed:
			_move_guest(peer_id, map_id)


## Frees every map at once. Not safe to call from a map's own code.
func unload_maps() -> void:
	for map: Node3D in _maps.values():
		if map != _map:
			map.get_parent().free()
	get_tree().unload_current_scene()
	_map = null
	_maps.clear()
	players.clear()


## The server's own player. If guests are still on the old map, it keeps running unseen.
func _move_self(map_id: String) -> void:
	var old := _map
	if old != null and _has_guests(_map_id):
		if map_id == _map_id:
			return
		_send_to_background(old)
		old = null
	else:
		_maps.erase(_map_id)
	players.erase(HOST_ID)
	_map_id = map_id
	if not _maps.has(map_id):
		_load_current_map()
		return
	if old != null:
		get_tree().root.remove_child(old)
		old.queue_free()
	_bring_to_front(_maps[map_id])


func _move_guest(peer_id: int, map_id: String) -> void:
	var peer: Dictionary = _peers[peer_id]
	var old_id: String = peer.map_id
	_remove_avatar(peer_id)
	peer.map_id = map_id
	peer.map_serial += 1
	peer.map_loaded = false
	_unload_if_empty(old_id)
	if map_id != _map_id and not _maps.has(map_id):
		_open_in_background(map_id)
	_load_map.rpc_id(peer_id, map_id, peer.map_serial)


func _load_current_map() -> void:
	_map = null
	_targets.clear()
	get_tree().change_scene_to_file(Maps.ALL[_map_id].scene)


func _open_in_background(map_id: String) -> void:
	var map: Node3D = load(Maps.ALL[map_id].scene).instantiate()
	map.get_node("PlayRig").free() # The host's player, camera, and HUD aren't there.
	_maps[map_id] = map
	_add_background_world().add_child(map)


func _send_to_background(map: Node3D) -> void:
	var rig := map.get_node("PlayRig")
	map.remove_child(rig)
	rig.queue_free()
	get_tree().current_scene = null
	get_tree().root.remove_child(map)
	_add_background_world().add_child(map)


func _bring_to_front(map: Node3D) -> void:
	var world := map.get_parent()
	world.remove_child(map)
	world.queue_free()
	var rig: Node3D = PLAY_RIG_SCENE.instantiate()
	rig.position = map.spawn_point
	map.add_child(rig)
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	_arrive(map)


## A place for a map to run without being drawn, or touching the maps around it.
func _add_background_world() -> SubViewport:
	var world := SubViewport.new()
	world.own_world_3d = true
	world.size = Vector2i(2, 2)
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(world)
	return world


func _has_guests(map_id: String) -> bool:
	return _peers.values().any(func(peer: Dictionary) -> bool: return peer.map_id == map_id)


func _unload_if_empty(map_id: String) -> void:
	if map_id != _map_id and _maps.has(map_id) and not _has_guests(map_id):
		_maps[map_id].get_parent().queue_free()
		_maps.erase(map_id)


## Called by every map once it's ready.
func map_ready(map: Node3D) -> void:
	if map.has_node("PlayRig"): # Not when it opens in the background.
		_arrive(map)


## This machine's own player is now on the map.
func _arrive(map: Node3D) -> void:
	_map = map
	var player: Node3D = map.get_node("PlayRig/Player")
	player.peer_id = multiplayer.get_unique_id()
	if multiplayer.is_server():
		_map_id = map.map_id
		_maps[_map_id] = map
		players[HOST_ID] = player
		_dress(HOST_ID)
		map.greet(HOST_ID)
	else:
		players = { player.peer_id: player }
		_dress(player.peer_id)
		if state == State.JOINED and _map_serial >= 0:
			_map_loaded.rpc_id(HOST_ID, _map_serial)


## Which loaded map a node is on.
func map_of(node: Node) -> Node3D:
	for map: Node3D in _maps.values():
		if map.is_ancestor_of(node):
			return map
	return _map


## Server only: peer IDs of the players on a map.
func players_on(map: Node3D) -> Array[int]:
	var here: Array[int] = []
	for peer_id: int in players:
		if map.is_ancestor_of(players[peer_id]):
			here.append(peer_id)
	return here


## Guests line up beside the entrance, so nobody spawns inside anyone else.
func spawn_position(peer_id: int) -> Vector3:
	var map: Node3D = _map if peer_id == HOST_ID else _maps[_peers[peer_id].map_id]
	return map.spawn_point + Vector3(1.2 * (_peers.keys().find(peer_id) + 1), 0.0, 0.0)


## This machine's own character, or null while there is none.
func local_player() -> Node3D:
	return players.get(multiplayer.get_unique_id())


func is_local_player(node: Node) -> bool:
	return players.get(multiplayer.get_unique_id()) == node


## For harvest nodes that were used up or grew back: tells guests on that map.
func node_changed(node: HarvestNode) -> void:
	var map := map_of(node)
	var path := String(map.get_path_to(node))
	map.removed.erase(path)
	if node.is_gone:
		map.removed.append(path)
	map.changed = true


## For pickups: removes them here and for guests.
func remove_from_map(node: Node) -> void:
	var map := map_of(node)
	if not node.is_in_group("drops"):
		map.removed.append(String(map.get_path_to(node)))
	node.queue_free()
	map.changed = true

#endregion
#region Requests. Called by local input and UI; on a guest they go to the host.

## Called every physics frame with what the player is holding down right now, if anything.
func hold_attack(direction: Vector3, action: int) -> void:
	if multiplayer.is_server():
		_attack(HOST_ID, direction, action)
	else:
		_held_direction = direction # Goes out with the next send_move().
		_held_action = action


func request_roll(direction: Vector3) -> void:
	if multiplayer.is_server():
		_roll(HOST_ID, direction)
	elif state == State.JOINED:
		_ask_roll.rpc_id(HOST_ID, direction)


func request_place(id: String, spot: Vector3, yaw: float) -> void:
	if multiplayer.is_server():
		_place(HOST_ID, id, spot, yaw)
	elif state == State.JOINED:
		_ask_place.rpc_id(HOST_ID, id, spot, yaw)


func request_move_piece(node: Node, spot: Vector3, yaw: float) -> void:
	if multiplayer.is_server():
		_move_piece(HOST_ID, node, spot, yaw)
	elif state == State.JOINED and _map != null:
		_ask_move_piece.rpc_id(HOST_ID, String(_map.get_path_to(node)), spot, yaw)


func request_pick_up(node: Node) -> void:
	if multiplayer.is_server():
		_pick_up(HOST_ID, node)
	elif state == State.JOINED and _map != null:
		_ask_pick_up.rpc_id(HOST_ID, String(_map.get_path_to(node)))


func request_interact(node: Node) -> void:
	if multiplayer.is_server():
		_interact(HOST_ID, node)
	elif state == State.JOINED and _map != null:
		_ask_interact.rpc_id(HOST_ID, String(_map.get_path_to(node)))


## An ItemAction. Stores and takes move one item or the whole stack, or with an empty ID, all materials.
func request_item(action: int, id: String, whole_stack := true) -> void:
	if multiplayer.is_server():
		_item_action(HOST_ID, action, id, whole_stack)
	elif state == State.JOINED:
		_ask_item.rpc_id(HOST_ID, action, id, whole_stack)


func request_reset() -> void:
	if multiplayer.is_server():
		SaveManager.reset_progress()
	elif state == State.JOINED:
		_ask_reset.rpc_id(HOST_ID)


func send_move(direction: Vector3) -> void:
	if state == State.JOINED:
		_move.rpc_id(HOST_ID, direction, _held_direction, _held_action)


## Host only: where a guest is currently steering.
func guest_direction(peer_id: int) -> Vector3:
	var peer: Dictionary = _peers.get(peer_id, {})
	if peer.is_empty() or Time.get_ticks_msec() - peer.direction_ms > INPUT_TIMEOUT_MS:
		return Vector3.ZERO
	return peer.direction


## Tried every frame while the button is held. Combat allows it once per cooldown.
func _attack(peer_id: int, direction: Vector3, action: int) -> void:
	if action == AttackAction.NONE or not players.has(peer_id):
		return
	var is_skill := action == AttackAction.SKILL
	var stats: Dictionary = SaveManager.skill_stats(peer_id) if is_skill else SaveManager.attack_stats(peer_id)
	var hits: int = Combat.request_attack(players[peer_id], direction, stats)
	if hits >= 0:
		var is_punch: bool = not is_skill and not SaveManager.is_armed(peer_id)
		_swing(peer_id, direction, is_punch, stats.reach, stats.arc, stats.hit_stop if hits > 0 else 0.0)


func _roll(peer_id: int, direction: Vector3) -> void:
	if not players.has(peer_id) or not Combat.request_roll(players[peer_id], direction):
		return
	players[peer_id].start_roll(direction)
	players[peer_id].show_roll(direction)
	for other_id in players_on(map_of(players[peer_id])):
		if other_id != HOST_ID:
			_show_roll.rpc_id(other_id, peer_id, direction)


## Server only: a tool swing at something that was just harvested.
func show_tool_use(peer_id: int, node: Node3D) -> void:
	_swing(peer_id, node.global_position - players[peer_id].global_position, false, TOOL_REACH, TOOL_ARC, TOOL_HIT_STOP)


## Hit-stop holds only this character and their swing. The game itself never slows down,
## because the host is running it for everyone.
func _swing(peer_id: int, direction: Vector3, is_punch: bool, reach: float, arc: float, hit_stop: float) -> void:
	players[peer_id].hold(hit_stop)
	_animate_attack(players[peer_id], direction, is_punch, reach, arc, hit_stop)
	for other_id in players_on(map_of(players[peer_id])):
		if other_id != HOST_ID:
			_show_attack.rpc_id(other_id, peer_id, direction, is_punch, reach, arc, hit_stop)


func _animate_attack(player: Node3D, direction: Vector3, is_punch: bool, reach: float, arc: float, hit_stop: float) -> void:
	if is_punch:
		player.show_punch(direction, hit_stop)
	else:
		player.show_swing(direction, reach, arc, hit_stop)


## SaveManager checks that the player really has the item.
func _item_action(peer_id: int, action: int, id: String, whole_stack: bool) -> void:
	if not players.has(peer_id) or Combat.is_down(players[peer_id]):
		return
	match action:
		ItemAction.EQUIP:
			SaveManager.equip_item(id, peer_id)
		ItemAction.UNEQUIP:
			SaveManager.unequip_item(id, peer_id)
		ItemAction.EAT:
			Combat.request_eat(players[peer_id], id)
		ItemAction.STORE, ItemAction.TAKE:
			if _is_at_station(peer_id, "stash"):
				var count: int = SaveManager.MAX_STACK_COUNT if whole_stack else 1
				SaveManager.move_materials(action == ItemAction.STORE, id, count, peer_id)
			else:
				SaveManager.notify("Stand next to the stash at Home first.", peer_id)
		ItemAction.CRAFT:
			if _is_at_station(peer_id, "recipes", id):
				SaveManager.craft(id, peer_id)
			else:
				SaveManager.notify("Stand next to the bonfire or workbench first.", peer_id)
		ItemAction.RECYCLE:
			if _is_at_station(peer_id, "recycle"):
				SaveManager.recycle_item(id, peer_id)
			else:
				SaveManager.notify("Stand next to the recycler first.", peer_id)
		ItemAction.TRASH:
			if _is_at_station(peer_id, "trash"):
				SaveManager.trash_item(id, peer_id)
			else:
				SaveManager.notify("Stand next to a trash can first.", peer_id)


func _is_at_station(peer_id: int, kind: String, recipe := "") -> bool:
	return get_tree().get_nodes_in_group("stations").any(func(station: Area3D) -> bool:
		return station.kind == kind and (recipe.is_empty() or recipe in station.recipes) and station.overlaps_body(players[peer_id]))


## Whether a player is on the same map as the stash. On a guest this is about themselves.
func is_stash_on_map(peer_id := HOST_ID) -> bool:
	var map := _map
	if multiplayer.is_server():
		if not players.has(peer_id):
			return false
		map = map_of(players[peer_id])
	return map != null and get_tree().get_nodes_in_group("stations").any(func(station: Area3D) -> bool:
		return station.kind == "stash" and map.is_ancestor_of(station))


## Why a piece can't stand at a spot, or empty if it can. The ghost preview asks this on every
## machine; the host asks again before it changes anything. "moving" is the piece itself when it
## is already placed, so that it isn't in its own way.
func placement_problem(player: Node3D, id: String, spot: Vector3, yaw: float, moving: Node3D = null) -> String:
	var map := map_of(player)
	var size: Vector3 = SaveManager.placeable(id).size
	if Maps.get_map(map.map_id).danger_level > 1:
		return "You can only place things at Home."
	if player.global_position.distance_to(spot) > PLACE_REACH + PLACE_TOLERANCE:
		return "That is too far away."
	if moving != null and player.global_position.distance_to(moving.global_position) > PLACE_REACH + PLACE_TOLERANCE:
		return "You are too far from it."
	for i in MAX_CLIENTS + 1: # Where players arrive, see spawn_position().
		if spot.distance_to(map.spawn_point + Vector3(1.2 * i, 0.0, 0.0)) < ENTRANCE_CLEARANCE:
			return "Keep the entrance free."
	for piece: Dictionary in SaveManager.world.furniture:
		# Physics may not know yet about something placed this very moment.
		if piece.map == map.map_id and (moving == null or piece.uid != moving.uid) \
				and spot.distance_to(Vector3(piece.pos[0], piece.pos[1], piece.pos[2])) < 0.5:
			return "Something is in the way."
	var ground: Variant = _ground_below(map, spot, moving)
	var box := BoxShape3D.new()
	box.size = size
	if ground == null or _is_blocked(map, box, Transform3D(Basis(Vector3.UP, yaw), ground + Vector3.UP * (size.y / 2.0 + 0.05)), moving):
		return "Something is in the way."
	return ""


## Places a new piece from the player's pockets, or moves one that is already there.
func _place(peer_id: int, id: String, spot: Vector3, yaw: float, moving: Node3D = null) -> void:
	if not players.has(peer_id) or Combat.is_down(players[peer_id]) or SaveManager.placeable(id).is_empty() \
			or not spot.is_finite() or not is_finite(yaw):
		return
	var player: Node3D = players[peer_id]
	spot.y = player.global_position.y # Always on the ground they stand on, never on top of something.
	yaw = wrapf(snappedf(yaw, FURNITURE_YAW_STEP), -PI, PI)
	var problem := placement_problem(player, id, spot, yaw, moving)
	if not problem.is_empty():
		SaveManager.notify(problem, peer_id)
		return
	var ground: Vector3 = _ground_below(map_of(player), spot, moving)
	if moving == null:
		SaveManager.place_furniture(id, map_of(player).map_id, ground, yaw, peer_id)
	else:
		SaveManager.move_furniture(moving.uid, ground, yaw, peer_id)


func _move_piece(peer_id: int, node: Node, spot: Vector3, yaw: float) -> void:
	if node is FurniturePiece and not node.is_queued_for_deletion():
		_place(peer_id, node.item, spot, yaw, node)


func _pick_up(peer_id: int, node: Node) -> void:
	if not players.has(peer_id) or Combat.is_down(players[peer_id]):
		return
	if node is FurniturePiece and not node.is_queued_for_deletion() and node.overlaps_body(players[peer_id]):
		SaveManager.take_furniture(node.uid, peer_id)


## Server only: Combat calls this for every hit on a mob or player, before a defeated mob is removed.
func show_hit(target: Node3D, damage: float, crit: bool, defeated: bool) -> void:
	var map := map_of(target)
	var on_player := target.is_in_group("player")
	if map == _map:
		_animate_hit(target, target.global_position, damage, on_player, crit, defeated)
	for peer_id in players_on(map):
		if peer_id != HOST_ID:
			_show_hit.rpc_id(peer_id, _peers[peer_id].map_serial, String(target.name), target.global_position, damage, on_player, crit, defeated)


func _animate_hit(mob: Node, position: Vector3, damage: float, on_player: bool, crit: bool, defeated: bool) -> void:
	if mob != null and mob.is_in_group("mobs"):
		mob.show_hit()
	Combat.show_burst(_map, position, defeated)
	Combat.show_damage(_map, position, damage, on_player, crit)


func _interact(peer_id: int, node: Node) -> void:
	if not players.has(peer_id) or Combat.is_down(players[peer_id]):
		return
	if node is Interactable and not node.is_queued_for_deletion() and node.overlaps_body(players[peer_id]):
		node.interact(peer_id)

#endregion
#region Guest -> host RPCs. Nothing in these arguments is trusted.

## The sender's ID if it may act on the map right now, otherwise 0.
func _sender(kind: String, max_per_second: int) -> int:
	var peer_id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _within_rate(peer_id, kind, max_per_second):
		return 0
	return peer_id if players.has(peer_id) else 0


func _within_rate(peer_id: int, kind: String, max_per_second: int) -> bool:
	if not _peers.has(peer_id):
		return false
	var second := Time.get_ticks_msec() / 1000
	var rate: Array = _peers[peer_id].rates.get_or_add(kind, [second, 0])
	if rate[0] != second:
		rate[0] = second
		rate[1] = 0
	rate[1] += 1
	if rate[1] > max_per_second * FLOOD_FACTOR:
		_kick(peer_id, "flooding (%s)" % kind)
	return rate[1] <= max_per_second


@rpc("any_peer", "call_remote", "reliable")
func _hello(protocol: int, token: String, wanted_name: String) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _within_rate(peer_id, "hello", 1) or _peers[peer_id].welcomed:
		return
	if protocol != PROTOCOL:
		_kick(peer_id, "protocol %d, expected %d" % [protocol, PROTOCOL])
		return
	if not SaveManager.is_guest_key(token):
		_kick(peer_id, "bad guest token")
		return
	var key := token.sha256_text() # Only the hash is kept, so the save file can't be used to pose as a guest.
	var earlier_id: int = SaveManager.guest_with_key(key)
	if earlier_id != 0:
		_kick(earlier_id, "joined again from another connection") # One character can't be in two places.
	_peers[peer_id].welcomed = true
	SaveManager.add_guest(peer_id, key)
	roster[peer_id] = _roster_entry(_free_slot(), wanted_name)
	_send_roster()
	_show_world.rpc_id(peer_id, SaveManager.world)
	_send_guest(peer_id)
	_move_guest(peer_id, SaveManager.last_map(peer_id)) # Where they left off, wherever the host is.
	SaveManager.notify("A player joined.")
	session_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _map_loaded(serial: int) -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _within_rate(peer_id, "map", MAX_ACTIONS_PER_SECOND):
		return
	if _peers[peer_id].welcomed and serial == _peers[peer_id].map_serial:
		_peers[peer_id].map_loaded = true


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _move(direction: Vector3, aim: Vector3, action: int) -> void:
	var peer_id := _sender("move", MAX_MOVES_PER_SECOND)
	if peer_id == 0 or not direction.is_finite() or not aim.is_finite() or action not in AttackAction.values():
		return
	_peers[peer_id].aim = aim.limit_length(1.0)
	_peers[peer_id].action = action # Used in _host_tick(). Combat checks cooldown, stamina, and reach.
	direction.y = 0.0
	_peers[peer_id].direction = direction.limit_length(1.0)
	_peers[peer_id].direction_ms = Time.get_ticks_msec()


@rpc("any_peer", "call_remote", "reliable")
func _ask_interact(path: String) -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	var node := _node_for(peer_id, path)
	if node != null:
		_interact(peer_id, node)


@rpc("any_peer", "call_remote", "reliable")
func _ask_pick_up(path: String) -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	var node := _node_for(peer_id, path)
	if node != null:
		_pick_up(peer_id, node)


## _place() checks the numbers, the distance, and the spot.
@rpc("any_peer", "call_remote", "reliable")
func _ask_place(id: String, spot: Vector3, yaw: float) -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	if peer_id != 0 and id.length() <= MAX_ID_LENGTH:
		_place(peer_id, id, spot, yaw)


@rpc("any_peer", "call_remote", "reliable")
func _ask_move_piece(path: String, spot: Vector3, yaw: float) -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	var node := _node_for(peer_id, path)
	if node != null:
		_move_piece(peer_id, node, spot, yaw)


## A node on the sender's own map, or null.
func _node_for(peer_id: int, path: String) -> Node:
	if peer_id == 0 or path.length() > MAX_PATH_LENGTH:
		return null
	var map := map_of(players[peer_id])
	var node := map.get_node_or_null(path)
	return node if node != null and map.is_ancestor_of(node) else null


@rpc("any_peer", "call_remote", "reliable")
func _ask_roll(direction: Vector3) -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	if peer_id != 0:
		_roll(peer_id, direction) # Combat checks the direction and that no roll is going on.


@rpc("any_peer", "call_remote", "reliable")
func _ask_item(action: int, id: String, whole_stack: bool) -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	if peer_id != 0 and id.length() <= MAX_ID_LENGTH and _is_item_request(action, id):
		_item_action(peer_id, action, id, whole_stack)


## Only storing and taking work without an ID.
func _is_item_request(action: int, id: String) -> bool:
	return SaveManager.is_item(id) or (id.is_empty() and action in [ItemAction.STORE, ItemAction.TAKE])


@rpc("any_peer", "call_remote", "reliable")
func _ask_reset() -> void:
	var peer_id := _sender("action", MAX_ACTIONS_PER_SECOND)
	if peer_id != 0:
		SaveManager.notify("Only the host can reset progress.", peer_id)

#endregion
#region Host -> guest RPCs

func _send_world() -> void:
	if state == State.HOSTING:
		for peer_id: int in SaveManager.guests:
			_show_world.rpc_id(peer_id, SaveManager.world)


func _send_roster() -> void:
	for peer_id: int in SaveManager.guests:
		_show_roster.rpc_id(peer_id, roster)


func _send_guest(peer_id: int) -> void:
	_show_player.rpc_id(peer_id, SaveManager.guests[peer_id])


func _send_notice(peer_id: int, text: String, channel: int) -> void:
	if SaveManager.guests.has(peer_id):
		_show_notice.rpc_id(peer_id, text, channel)


func _send_map_state(map: Node3D, peer_id: int) -> void:
	var drops := {}
	for drop: Node3D in get_tree().get_nodes_in_group("drops"):
		if drop.get_parent() == map and not drop.is_queued_for_deletion():
			drops[String(drop.name)] = [drop.item, drop.position]
	_show_map_state.rpc_id(peer_id, _peers[peer_id].map_serial, map.removed, drops, map.is_night)


func _send_snapshot(map: Node3D) -> void:
	var here := players_on(map)
	if here.is_empty() or here == [HOST_ID]:
		return
	var player_states := {}
	for peer_id in here:
		var player: Node3D = players[peer_id]
		player_states[peer_id] = [player.global_position, player.get_yaw(), Combat.is_down(player),
				SaveManager.health(peer_id), SaveManager.stamina(peer_id), SaveManager.food(peer_id)]
	var mob_states := {}
	for mob: Node3D in get_tree().get_nodes_in_group("mobs"):
		if mob.get_parent() == map:
			mob_states[String(mob.name)] = [mob.global_position, mob.rotation.y, mob.type, mob.is_winding_up(), mob.hp]
	for peer_id in here:
		if peer_id != HOST_ID:
			_show_snapshot.rpc_id(peer_id, _peers[peer_id].map_serial, player_states, mob_states)


@rpc("authority", "call_remote", "reliable")
func _load_map(map_id: String, serial: int) -> void:
	if state != State.JOINED or not Maps.ALL.has(map_id): # Never a path from the network.
		return
	_map_id = map_id
	_map_serial = serial
	players.clear() # They go with the old map.
	_load_current_map()


@rpc("authority", "call_remote", "reliable")
func _show_world(world: Dictionary) -> void:
	if state == State.JOINED:
		SaveManager.show_host_world(world)


@rpc("authority", "call_remote", "reliable")
func _show_roster(entries: Dictionary) -> void:
	if state != State.JOINED or entries.size() > SLOT_COLORS.size():
		return
	roster.clear()
	for peer_id: Variant in entries:
		var entry: Variant = entries[peer_id]
		if peer_id is int and entry is Array and entry.size() == 2 and entry[0] is int \
				and entry[0] >= 0 and entry[0] < SLOT_COLORS.size() and entry[1] is String:
			roster[peer_id] = _roster_entry(entry[0], entry[1])
	_dress_all()


@rpc("authority", "call_remote", "reliable")
func _show_player(player: Dictionary) -> void:
	if state == State.JOINED:
		SaveManager.show_host_player(player)


@rpc("authority", "call_remote", "reliable")
func _show_notice(text: String, channel: int) -> void:
	if channel in SaveManager.Channel.values():
		SaveManager.notify(text.left(200), HOST_ID, channel)


@rpc("authority", "call_remote", "reliable")
func _show_attack(peer_id: int, direction: Vector3, is_punch: bool, reach: float, arc: float, hit_stop: float) -> void:
	if players.has(peer_id) and direction.is_finite() and is_finite(reach) and is_finite(arc) and is_finite(hit_stop):
		_animate_attack(players[peer_id], direction, is_punch, clampf(reach, 1.0, MAX_REACH), clampf(arc, 0.0, MAX_ARC),
				clampf(hit_stop, 0.0, MAX_HIT_STOP))


@rpc("authority", "call_remote", "reliable")
func _show_roll(peer_id: int, direction: Vector3) -> void:
	if players.has(peer_id) and direction.is_finite():
		players[peer_id].show_roll(direction)


## The position is sent too, because a defeated mob may already be gone here.
@rpc("authority", "call_remote", "reliable")
func _show_hit(serial: int, mob_name: String, position: Vector3, damage: float, on_player: bool, crit: bool, defeated: bool) -> void:
	if _map != null and serial == _map_serial and position.is_finite() and is_finite(damage):
		_animate_hit(_map.get_node_or_null(mob_name), position, damage, on_player, crit, defeated)


## Everything about the map that changes now and then. Always complete, so it also works for
## someone who just arrived.
@rpc("authority", "call_remote", "reliable")
func _show_map_state(serial: int, removed: Array, drops: Dictionary, night: bool) -> void:
	if _map == null or serial != _map_serial:
		return
	for path: Variant in removed:
		var node := _map.get_node_or_null(str(path))
		if node is Area3D and not node is HarvestNode and _map.is_ancestor_of(node):
			node.queue_free()
	for node: Node in get_tree().get_nodes_in_group("harvest_nodes"):
		if _map.is_ancestor_of(node):
			node.set_gone(String(_map.get_path_to(node)) in removed)
	for drop: Node in get_tree().get_nodes_in_group("drops"):
		if not drops.has(String(drop.name)):
			drop.queue_free()
	for drop_name: Variant in drops:
		var drop: Variant = drops[drop_name]
		if not _map.has_node(str(drop_name)) and drop is Array and drop.size() == 2 \
				and Materials.ALL.has(drop[0]) and drop[1] is Vector3:
			_map.add_child(Combat.make_drop(str(drop_name), drop[0], drop[1]))
	if Maps.get_map(_map_id).night:
		_map.set_night(night)


## Where everyone is. Anything not listed is gone.
@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _show_snapshot(serial: int, player_states: Dictionary, mob_states: Dictionary) -> void:
	if _map == null or serial != _map_serial:
		return
	for peer_id: int in players.keys():
		if not player_states.has(peer_id) and not is_local_player(players[peer_id]):
			_remove_avatar(peer_id)
	for peer_id: Variant in player_states:
		var player: Variant = player_states[peer_id]
		if peer_id is int and _is_pose(player, 6):
			if not players.has(peer_id):
				_add_avatar(_map, peer_id, player[0])
			_targets[players[peer_id]] = player
			players[peer_id].set_down(player[2] == true)
			if is_local_player(players[peer_id]) and player.slice(3).all(_is_number):
				SaveManager.show_vitals(player[3], player[4], player[5])

	for mob: Node in get_tree().get_nodes_in_group("mobs"):
		if not mob_states.has(String(mob.name)):
			_targets.erase(mob)
			mob.remove_from_group("mobs")
			mob.queue_free()
	for mob_name: Variant in mob_states:
		var mob_state: Variant = mob_states[mob_name]
		if _is_pose(mob_state, 5) and Mobs.ALL.has(mob_state[2]) and _is_number(mob_state[4]):
			var mob := _map.get_node_or_null(str(mob_name))
			if mob == null:
				mob = Combat.make_mob(str(mob_name), mob_state[2], mob_state[0])
				_map.add_child(mob)
			if mob.is_in_group("mobs"):
				_targets[mob] = mob_state
				mob.show_windup(mob_state[3] == true)
				mob.hp = mob_state[4]


func _is_number(value: Variant) -> bool:
	return value is float and is_finite(value)


func _is_pose(value: Variant, size: int) -> bool:
	return value is Array and value.size() == size and value[0] is Vector3 and value[0].is_finite() \
			and value[1] is float and is_finite(value[1])

#endregion


func _physics_process(delta: float) -> void:
	if state == State.HOSTING:
		_host_tick(delta)
	elif state == State.JOINED:
		_guest_tick(delta)


func _host_tick(delta: float) -> void:
	for peer_id: int in _peers.keys():
		var peer: Dictionary = _peers[peer_id]
		if not peer.welcomed and Time.get_ticks_msec() - peer.connected_ms > HELLO_TIMEOUT_MS:
			_kick(peer_id, "never said hello")
		else:
			_admit(peer_id)
			if Time.get_ticks_msec() - peer.direction_ms <= INPUT_TIMEOUT_MS:
				_attack(peer_id, peer.aim, peer.action)
	_snapshot_timer += delta
	var snapshot_due := _snapshot_timer >= SNAPSHOT_SECONDS
	if snapshot_due:
		_snapshot_timer = 0.0
		_track_locations()
	for map: Node3D in _maps.values():
		if map.changed:
			map.changed = false
			for peer_id in players_on(map):
				if peer_id != HOST_ID:
					_send_map_state(map, peer_id)
		if snapshot_due:
			_send_snapshot(map)


## Kept up to date all the time, so it is right however a player leaves.
func _track_locations() -> void:
	for peer_id: int in players:
		var player: Node3D = players[peer_id]
		if Combat.is_down(player): # Leaving now must not skip waking up at the checkpoint.
			SaveManager.set_location(SaveManager.checkpoint(peer_id), null, peer_id)
		else:
			SaveManager.set_location(map_of(player).map_id, player.global_position, peer_id)


## Glides characters and mobs toward where the host last said they are.
func _guest_tick(delta: float) -> void:
	var weight := 1.0 - exp(-GUEST_SMOOTHING * delta)
	for node: Node3D in _targets:
		var target: Array = _targets[node]
		if node.global_position.distance_to(target[0]) > SNAP_DISTANCE:
			node.global_position = target[0]
			node.reset_physics_interpolation()
		else:
			node.global_position = node.global_position.lerp(target[0], weight)
		if node.is_in_group("player"):
			node.set_yaw(lerp_angle(node.get_yaw(), target[1], weight))
		else:
			node.rotation.y = lerp_angle(node.rotation.y, target[1], weight)
