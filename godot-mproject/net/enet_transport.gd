extends "res://net/transport.gd"
## ENet (UDP). Native builds only: browsers can't use it.


func create_host(address: String, port: int, max_clients: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(address) # Before create_server. "*" listens on all interfaces.
	return peer if peer.create_server(port, max_clients) == OK else null


func create_client(address: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	return peer if peer.create_client(address, port) == OK else null
