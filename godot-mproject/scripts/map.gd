extends Node3D
## Root of a playable map. Announces the map and runs the Step 3 night check where it applies.

const Maps := preload("res://data/maps.gd")
const Materials := preload("res://data/materials.gd")
const NIGHT_STEP := 3

@export var map_id := ""
@export var night_seconds := 15.0

var _night_started := false


func _ready() -> void:
	var map := Maps.get_map(map_id)
	SaveManager.notify("%s (danger level %d)" % [map.name, map.danger_level])
	if map.night_check:
		# Step 3 can also begin while already here, right after Step 2's harvest.
		SaveManager.story_changed.connect(_try_start_night)
		_try_start_night()


func _try_start_night() -> void:
	var story: Dictionary = SaveManager.world.story
	if _night_started or story.completed or story.step != NIGHT_STEP:
		return
	_night_started = true
	SaveManager.set_story_flag("entered_wild")
	SaveManager.notify("Night falls. Last %d seconds." % int(night_seconds))

	var sun: DirectionalLight3D = $Sun
	var environment: Environment = $WorldEnvironment.environment.duplicate()
	$WorldEnvironment.environment = environment
	var day := [sun.light_energy, environment.ambient_light_energy, environment.background_energy_multiplier]
	# The tween belongs to this map, so leaving early cancels the night.
	var tween := create_tween()
	_fade(tween, sun, environment, [0.05, 0.2, 0.1])
	tween.tween_interval(night_seconds)
	tween.tween_callback(_finish_night)
	_fade(tween, sun, environment, day)


func _fade(tween: Tween, sun: DirectionalLight3D, environment: Environment, levels: Array) -> void:
	tween.tween_property(sun, "light_energy", levels[0], 1.5)
	tween.parallel().tween_property(environment, "ambient_light_energy", levels[1], 1.5)
	tween.parallel().tween_property(environment, "background_energy_multiplier", levels[2], 1.5)


func _finish_night() -> void:
	for id: String in Materials.ALL:
		if Materials.ALL[id].type == "food" and SaveManager.remove_item(id, 1):
			SaveManager.notify("You ate %s and made it to morning." % Materials.ALL[id].name)
			SaveManager.set_story_flag("survived_night")
			return
	SaveManager.notify("No cooked food! Cook some at Home, then come back to try again.")
