extends RefCounted
## What Net needs from a transport. Everything above this only sees a MultiplayerPeer, so
## another transport can be added by extending this, without touching game code.


## Returns a listening peer, or null if it couldn't start.
func create_host(_address: String, _port: int, _max_clients: int) -> MultiplayerPeer:
	return null


## Returns a connecting peer, or null if it couldn't start.
func create_client(_address: String, _port: int) -> MultiplayerPeer:
	return null
