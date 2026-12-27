extends RefCounted
## Mob definitions. Placeholder values. HP is worn down by weapon damage in gear.gd.
## Damage is what one hit does to a player, before armor.

const ALL := {
	"slime": { "name": "Slime", "hp": 6.0, "damage": 8.0, "speed": 2.2, "aggro_range": 7.0, "drop": "egg", "size": Vector3(0.9, 0.6, 0.9), "color": Color(0.35, 0.85, 0.4) },
	"rat": { "name": "Rat", "hp": 4.0, "damage": 6.0, "speed": 3.8, "aggro_range": 8.0, "drop": "rat_hide", "size": Vector3(0.4, 0.4, 0.9), "color": Color(0.6, 0.48, 0.42) },
}
