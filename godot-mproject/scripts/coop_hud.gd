extends VBoxContainer
## Host / Join test buttons, for copies of the game on this PC or the same LAN.


func _ready() -> void:
	visible = Net.is_supported()
	$Nametags.button_pressed = SaveManager.settings.nametags
	$Nametags.toggled.connect(Net.set_nametags)
	$PlayerName.text = SaveManager.settings.name
	$PlayerName.focus_exited.connect(_apply_name)
	$PlayerName.text_submitted.connect(func(_text: String) -> void: $PlayerName.release_focus())
	$Start/Host.pressed.connect(_host)
	$Start/Join.pressed.connect(_join)
	$Address.text_submitted.connect(func(_text: String) -> void: $Address.release_focus())
	$Leave.pressed.connect(Net.leave)
	Net.session_changed.connect(_refresh)
	_refresh()


## Clicking back into the game stops typing, so keys go to the game again.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		$Address.release_focus()
		$PlayerName.release_focus()


func _apply_name() -> void:
	Net.set_player_name($PlayerName.text)


# Clicking a button doesn't end typing, so take the name as it stands.
func _host() -> void:
	_apply_name()
	Net.host(Net.ALL_INTERFACES)


func _join() -> void:
	_apply_name()
	var address: String = $Address.text.strip_edges()
	if address.is_valid_ip_address():
		Net.join(address)
	else:
		SaveManager.notify("Enter the host's IP address, like 192.168.1.20.")


func _refresh() -> void:
	$Start.visible = Net.state == Net.State.OFFLINE
	$Address.visible = $Start.visible
	$PlayerName.visible = $Start.visible
	$Leave.visible = not $Start.visible
	match Net.state:
		Net.State.OFFLINE:
			$Status.text = "Co-op test (LAN / local)"
		Net.State.HOSTING:
			$Status.text = "Hosting, guests: %d" % Net.guest_count()
		Net.State.JOINING:
			$Status.text = "Joining..."
		Net.State.JOINED:
			$Status.text = "Joined as guest"
