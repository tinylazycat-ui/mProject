extends PanelContainer
## Current story step and its objectives.

const Story := preload("res://data/story.gd")

@onready var _story: Label = $Margin/Story


func _ready() -> void:
	SaveManager.story_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var story: Dictionary = SaveManager.world.story
	if story.completed:
		_story.text = "Opening complete"
		return
	var step: Dictionary = Story.STEPS[story.step]
	var lines := ["Step %d: %s" % [story.step, step.title]]
	for flag: String in step.flags:
		lines.append("%s %s" % ["[x]" if flag in story.flags else "[  ]", step.flags[flag]])
	_story.text = "\n".join(lines)
