extends RefCounted
## Active and support skill gem definitions. Placeholder values.
## A skill's damage is its multiplier times the damage of the current weapon or fists.
## A support gem works on active gems that share at least one of its tags.

const ALL := {
	"slash": { "name": "Slash", "type": "active", "tags": ["melee"], "damage_multiplier": 2.0, "reach": 3.0, "arc": 100.0, "cooldown": 0.9, "knockback": 12.0, "hit_stop": 0.1, "stamina": 30.0 },
	"firebolt": { "name": "Firebolt", "type": "active", "tags": ["projectile"], "damage": 4.0, "cooldown": 0.9 },
	"swiftness": { "name": "Swiftness", "type": "support", "tags": ["melee", "projectile"], "cooldown_multiplier": 0.8 },
	"extra_projectile": { "name": "Extra Projectile", "type": "support", "tags": ["projectile"], "projectiles_added": 1 },
}
