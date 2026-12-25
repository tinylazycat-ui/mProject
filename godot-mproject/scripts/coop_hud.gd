extends VBoxContainer
## Host / Join test buttons for two copies of the game on this PC.


func _ready() -> void:
	visible = Net.is_supported()
	$Start/Host.pressed.connect(Net.host)
	$Start/Join.pressed.connect(Net.join)
	$Leave.pressed.connect(Net.leave)
	Net.session_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	$Start.visible = Net.state == Net.State.OFFLINE
	$Leave.visible = not $Start.visible
	match Net.state:
		Net.State.OFFLINE:
			$Status.text = "Co-op test (this PC only)"
		Net.State.HOSTING:
			$Status.text = "Hosting, guests: %d" % Net.guest_count()
		Net.State.JOINING:
			$Status.text = "Joining..."
		Net.State.JOINED:
			$Status.text = "Joined as guest"
