extends VBoxContainer
## "Reset progress" button. It only opens the confirmation; Erase asks SaveManager to do it.
## The confirmation opens below the button, so a double-click just closes it again.


func _ready() -> void:
	$Open.toggled.connect($Confirm.set_visible)
	$Confirm/Choices/Cancel.pressed.connect($Open.set_pressed.bind(false))
	$Confirm/Choices/Erase.pressed.connect(SaveManager.reset_progress)
