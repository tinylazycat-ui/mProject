extends Node3D
## Root of a playable map. Announces the map, and where the map has nights, brings on the
## dark, the mobs, and the Step 3 night check.

const Maps := preload("res://data/maps.gd")
const Materials := preload("res://data/materials.gd")
const NIGHT_STEP := 3
const FADE_SECONDS := 1.5
## Sun, ambient light, and sky brightness.
const NIGHT_LIGHT := [0.15, 0.3, 0.15]

@export var map_id := ""
## How long the Step 3 night check lasts.
@export var night_seconds := 15.0

var _check_started := false
var _environment: Environment
var _day_light := []

@onready var _sun: DirectionalLight3D = $Sun


func _ready() -> void:
	var map := Maps.get_map(map_id)
	SaveManager.notify("%s (danger level %d)" % [map.name, map.danger_level])
	if not map.night:
		return
	_environment = $WorldEnvironment.environment.duplicate()
	$WorldEnvironment.environment = _environment
	_day_light = [_sun.light_energy, _environment.ambient_light_energy, _environment.background_energy_multiplier]
	_fade_to(NIGHT_LIGHT)
	SaveManager.notify("Night falls. Watch out for mobs.")

	var points: Array[Vector3] = []
	for marker: Node3D in $MobSpawns.get_children():
		points.append(marker.position)
	Combat.spawn_mobs(self, map.mobs, points)

	# Step 3 can also begin while already here, right after Step 2's harvest.
	SaveManager.story_changed.connect(_try_start_check)
	_try_start_check()


func _try_start_check() -> void:
	var story: Dictionary = SaveManager.world.story
	if _check_started or story.completed or story.step != NIGHT_STEP:
		return
	_check_started = true
	SaveManager.set_story_flag("entered_wild")
	SaveManager.notify("Survive for %d seconds." % int(night_seconds))
	# The tween belongs to this map, so leaving early cancels the check.
	var tween := create_tween()
	tween.tween_interval(night_seconds)
	tween.tween_callback(_finish_check)


func _finish_check() -> void:
	if Combat.is_down(get_tree().get_first_node_in_group("player")):
		return
	_fade_to(_day_light)
	for id: String in Materials.ALL:
		if Materials.ALL[id].type == "food" and SaveManager.remove_item(id, 1):
			SaveManager.notify("You ate %s and made it to morning." % Materials.ALL[id].name)
			SaveManager.set_story_flag("survived_night")
			return
	SaveManager.notify("No cooked food! Cook some at Home, then come back to try again.")


func _fade_to(light: Array) -> void:
	var tween := create_tween().set_parallel()
	tween.tween_property(_sun, "light_energy", light[0], FADE_SECONDS)
	tween.tween_property(_environment, "ambient_light_energy", light[1], FADE_SECONDS)
	tween.tween_property(_environment, "background_energy_multiplier", light[2], FADE_SECONDS)
