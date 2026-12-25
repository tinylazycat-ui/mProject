extends RefCounted
## Active and support skill gem definitions. Placeholder values.
## A support gem works on active gems that share at least one of its tags.

const ALL := {
	"slash": { "name": "Slash", "type": "active", "tags": ["melee"], "damage": 5.0, "cooldown": 0.6 },
	"firebolt": { "name": "Firebolt", "type": "active", "tags": ["projectile"], "damage": 4.0, "cooldown": 0.9 },
	"swiftness": { "name": "Swiftness", "type": "support", "tags": ["melee", "projectile"], "cooldown_multiplier": 0.8 },
	"extra_projectile": { "name": "Extra Projectile", "type": "support", "tags": ["projectile"], "projectiles_added": 1 },
}
