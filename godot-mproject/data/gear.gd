extends RefCounted
## Gear definitions. Placeholder values. Reach is in meters, cooldown and hit_stop in seconds,
## knockback in meters per second. Stamina is the cost of one use, power is how much a tool
## gathers per use, arc is how many degrees to each side of the aim a swing reaches, crit is the chance of a critical hit, and armor is taken off every hit. Combat and harvest nodes read these.

## Each kind of tool has a slot of its own, so gathering never touches the weapon.
const TOOL_SLOTS := ["pickaxe", "axe"]
const SLOTS := ["weapon", "body", "pickaxe", "axe"]

## Used when the weapon slot is empty.
const UNARMED := { "name": "Fists", "damage": 2.0, "reach": 1.6, "arc": 45.0, "cooldown": 0.35, "knockback": 5.0, "hit_stop": 0.05, "crit": 0.1, "stamina": 0.0 }

const ALL := {
	"wooden_sword": { "name": "Wooden Sword", "slot": "weapon", "damage": 3.0, "reach": 2.4, "arc": 60.0, "cooldown": 0.5, "knockback": 7.0, "hit_stop": 0.07, "crit": 0.1, "stamina": 0.0 },
	"short_sword": { "name": "Short Sword", "slot": "weapon", "damage": 5.0, "reach": 2.4, "arc": 60.0, "cooldown": 0.5, "knockback": 8.0, "hit_stop": 0.08, "crit": 0.15, "stamina": 0.0 },
	"pickaxe": { "name": "Pickaxe", "slot": "pickaxe", "power": 3, "cooldown": 0.6, "stamina": 20.0 },
	"axe": { "name": "Axe", "slot": "axe", "power": 3, "cooldown": 0.6, "stamina": 20.0 },
	"cloth_tunic": { "name": "Cloth Tunic", "slot": "body", "armor": 2.0 },
}


## For tooltips. Lists only the stats the item has.
static func stats_text(stats: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append(stats.name)
	if stats.has("damage"):
		lines.append("Damage: %.0f" % stats.damage)
	if stats.has("crit"):
		lines.append("Crit chance: %.0f%%" % (stats.crit * 100.0))
	if stats.has("power"):
		lines.append("Gathers: %d per use" % stats.power)
	if stats.has("cooldown"):
		lines.append("Cooldown: %.2f s (%.1f/s)" % [stats.cooldown, 1.0 / stats.cooldown])
	if stats.has("reach"):
		lines.append("Reach: %.1f m, %.0f° wide" % [stats.reach, stats.arc * 2.0])
	if stats.has("knockback"):
		lines.append("Knockback: %.0f" % stats.knockback)
	if stats.get("stamina", 0.0) > 0.0:
		lines.append("Stamina: %.0f per use" % stats.stamina)
	if stats.has("armor"):
		lines.append("Armor: %.0f less damage per hit" % stats.armor)
	return "\n".join(lines)
