extends RefCounted
## Hook for building pieces: floors, walls, and roofs. Empty on purpose until SPEC.md calls for them.
## An entry here has the same fields as in furniture.gd, and is then an item that can be carried,
## crafted (with a recipe), placed, saved, and shown to guests like furniture.
## Still to design: snapping to a grid and to each other, stacking, and walking on floors.

const ALL := {}
