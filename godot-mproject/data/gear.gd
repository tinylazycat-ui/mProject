extends RefCounted
## Gear definitions. Placeholder values. Reach is in meters. Nothing reads damage yet: every
## hit is a knockout until HP exists.

const SLOTS := ["weapon", "body", "tool"]

## Used when the weapon slot is empty.
const UNARMED := { "name": "Fists", "damage": 1.0, "reach": 1.6 }

const ALL := {
	"wooden_sword": { "name": "Wooden Sword", "slot": "weapon", "damage": 3.0, "reach": 2.4 },
	"short_sword": { "name": "Short Sword", "slot": "weapon", "damage": 5.0, "reach": 2.4 },
	"pickaxe": { "name": "Pickaxe", "slot": "tool" },
	"axe": { "name": "Axe", "slot": "tool" },
	"cloth_tunic": { "name": "Cloth Tunic", "slot": "body", "armor": 1.0 },
}
