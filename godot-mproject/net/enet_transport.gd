extends "res://net/transport.gd"
## ENet (UDP). Native builds only: browsers can't use it.

const ALL_INTERFACES := ["", "*", "0.0.0.0", "::"]


func create_host(address: String, port: int, max_clients: int) -> MultiplayerPeer:
	if address in ALL_INTERFACES:
		push_error("Net: refusing to listen on all interfaces")
		return null
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(address) # Before create_server: ENet listens everywhere by default.
	return peer if peer.create_server(port, max_clients) == OK else null


func create_client(address: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	return peer if peer.create_client(address, port) == OK else null
