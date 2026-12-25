# SPEC: v0.1 (Repo, Security & Agent Setup)

The current build contract. Scope and milestones are in `ROADMAP.md`; agent and security rules are in `AGENTS.md`.

## Goal
Bootstrap only: project docs plus an empty Godot 4.8 project that opens cleanly. No gameplay.

## In Scope
- `AGENTS.md`, `SPEC.md`, `ROADMAP.md`
- A Godot 4.8 project in `godot-mproject/` using GDScript and the Compatibility renderer, with no third-party plugins
- Placeholder folders for the layout below

## Out of Scope
- Scenes, scripts, movement, camera, combat, UI, or game data
- Save/load code
- Any networking
- Web export presets (added in v0.2 with the first playable scene)

## Scope Guardrails (from `ROADMAP.md`)
These hold until the core loop is solid:
- Two maps only: `Home` and `Wild`. The v0.2 test map is a temporary feel test, not a third map.
- Story stops after the first 3 steps.
- More maps, story steps, and expanded crafting wait for v0.6.

## Folder & Data Layout (Reserved)
All folders are empty placeholders in v0.1.

| Folder | Reserved for |
| --- | --- |
| `godot-mproject/scenes/` | Maps (home, wild) and prefabs |
| `godot-mproject/scripts/` | Movement, camera, combat, UI |
| `godot-mproject/data/` | Definitions: Elin-style skills, active/support skill gems, gear, furniture |
| `godot-mproject/saves/` | Save formats and the character/world boundary below |
| `godot-mproject/net/` | Future RPC validation and transport; unused in v0.1–v0.4 |
| `godot-mproject/assets/` | Models, materials, audio, icons |

### Save boundaries
- **Character:** skills and XP, gems, gear, inventory. Travels with the player into other worlds.
- **World:** story progress, placed furniture and buildings, map state. Belongs to the host/server.
- Store them separately, so joining another world never overwrites either player's world.
- Player save files go in `user://`, not `saves/`: `res://` is read-only in exported builds.

## Done When
- [ ] `godot-mproject/` opens in Godot 4.8 without errors and shows the Compatibility renderer
- [ ] All six reserved folders exist
- [ ] `git status` shows only the expected files
