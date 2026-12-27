extends Label
## Shows "<version> · <stamp>" in the corner of the screen, to tell test builds apart.
## The stamp is only for people to read. Joining compares GAME_VERSION alone.

## Worked out once per launch, because every map has its own HUD.
static var _stamp := _make_stamp()


func _ready() -> void:
	text = "%s · %s" % [Net.GAME_VERSION, _stamp]


## Local time as "12-27 07:26": when this build was exported, or when the game was started if
## it runs from the editor or the export time can't be read.
static func _make_stamp() -> String:
	var built := 0
	if not OS.has_feature("editor") and not OS.has_feature("web"):
		var executable := OS.get_executable_path()
		for path: String in [executable.get_basename() + ".pck", executable]: # The game data, unless it's embedded.
			if built == 0 and FileAccess.file_exists(path):
				built = FileAccess.get_modified_time(path)
	var time := Time.get_datetime_dict_from_system()
	if built > 0:
		time = Time.get_datetime_dict_from_unix_time(built + Time.get_time_zone_from_system().bias * 60)
	return "%02d-%02d %02d:%02d" % [time.month, time.day, time.hour, time.minute]
