extends Label
## Shows the game version in the corner of the screen.


func _ready() -> void:
	text = Net.GAME_VERSION
