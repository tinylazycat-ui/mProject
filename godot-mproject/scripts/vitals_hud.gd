extends VBoxContainer
## Health, stamina, and food bars for this machine's player. Only shows what the host decided.

const SMOOTHING := 14.0
const TIRED_TINT := Color(1.0, 0.5, 0.45)

@onready var _health: ProgressBar = $Health
@onready var _stamina: ProgressBar = $Stamina
@onready var _food: ProgressBar = $Food


func _ready() -> void:
	_health.max_value = SaveManager.MAX_HEALTH
	_stamina.max_value = SaveManager.MAX_STAMINA
	_food.max_value = SaveManager.MAX_FOOD
	_health.value = SaveManager.health()
	_stamina.value = SaveManager.stamina()
	_food.value = SaveManager.food()


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-SMOOTHING * delta)
	_health.value = lerpf(_health.value, SaveManager.health(), weight)
	_stamina.value = lerpf(_stamina.value, SaveManager.stamina(), weight)
	_food.value = lerpf(_food.value, SaveManager.food(), weight)
	$Health/Text.text = "Health %d / %d" % [ceili(SaveManager.health()), int(SaveManager.MAX_HEALTH)]
	$Stamina/Text.text = "Stamina %d / %d" % [int(SaveManager.stamina()), int(SaveManager.MAX_STAMINA)]
	var hungry := SaveManager.is_hungry()
	$Food/Text.text = "Food %d / %d%s" % [ceili(SaveManager.food()), int(SaveManager.MAX_FOOD), " - hungry" if hungry else ""]
	_food.modulate = TIRED_TINT if hungry else Color.WHITE
	# Red while there isn't enough for the right-click skill.
	var too_tired: bool = SaveManager.stamina() < SaveManager.skill_stats().get("stamina", 0.0)
	_stamina.modulate = TIRED_TINT if too_tired else Color.WHITE
