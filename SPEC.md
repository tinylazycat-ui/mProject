# SPEC

**Current version: v0.4.x** (see the end of this file). Older sections stay as the baseline; where they conflict, the newest wins.

The current build contract. Scope and milestones are in `ROADMAP.md`; agent and security rules are in `AGENTS.md`.

## v0.1 Goal
Bootstrap only: project docs plus an empty Godot 4.8 project that opens cleanly. No gameplay.

## v0.1 In Scope
- `AGENTS.md`, `SPEC.md`, `ROADMAP.md`
- A Godot 4.8 project in `godot-mproject/` using GDScript and the Compatibility renderer, with no third-party plugins
- Placeholder folders for the layout below

## v0.1 Out of Scope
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

## v0.1 Done When
- [ ] `godot-mproject/` opens in Godot 4.8 without errors and shows the Compatibility renderer
- [ ] All six reserved folders exist
- [ ] `git status` shows only the expected files

## v0.2: HTML5 3D Sandbox Feel Test
One test map (`scenes/test_feel.tscn`, the main scene) for judging movement, camera, and scale. No combat, items, saves, map switching, or networking.

**Controls:** WASD/arrows move relative to the camera. Q/E rotate 45°. Right-drag orbits (when Drag orbit is on). Wheel zooms.
**Default camera:** Isometric-ish (45° yaw, 35° pitch), perspective, Drag orbit on.
**Snap (C):** nearest 45° yaw and the current view's pitch; keeps zoom.
**Reset (R):** the current view's yaw and pitch, default distance, re-centered on the player. HUD toggles stay as set.
**Experimental (HUD toggle):** Orthogonal (with a motion-comfort note) and Top-Down. Turning Experimental off also turns both off.
**Tuning:** `min_distance`, `max_distance`, `near_clip`, and `far_draw_distance` are set on the `CameraRig` node (8, 30, 0.3, and 120 m). Orthogonal backs the camera up automatically so nearby ground and buildings aren't sliced.

### Verification
- [ ] Opens and runs in Godot 4.8 with no errors, using the Compatibility renderer
- [ ] Movement follows the camera at every angle, including Top-Down; walls and props block the player
- [ ] Every HUD option works, plus C, R, Q, and E
- [ ] Web export (add a Web preset in Project > Export) runs in a browser: no console errors, and right-drag, wheel, and keys all work
- [ ] Preferred projection, angle, distance, and move speed chosen for v0.3

## v0.3: Home & Wild + Data/Save Boundaries
First slice of the v0.3 milestone: two maps, travel between them, starter data, and separate saves. `scenes/home.tscn` is now the main scene; run `test_feel.tscn` on its own with F6.

- **Shared setup:** `scenes/prefabs/play_rig.tscn` holds the player, camera, and HUD for both maps.
- **Travel:** walking into a portal saves, then loads the other map. You arrive where that map places its `PlayRig`.
- **Data:** definitions in `data/` are keyed by ID. Saves store only IDs and amounts.
- **Saves:** `user://player.json` (skills, gems, equipped gear, inventory) and `user://world.json` (story, placed furniture). Damaged files are kept as `.bad`.
- **Story:** the world save starts on Step 1. Nothing completes it yet.

**Not built yet (later v0.3 tasks):** combat and pause, using gems, gaining XP, inventory UI, furniture placement, story steps 1–3.

### Checklist
- [ ] Game starts in Home; movement, camera, and HUD feel the same as v0.2
- [ ] Portals work both ways, repeatedly, with no errors
- [ ] After using a portal, both save files exist, and player and world data are in the right one
- [ ] `test_feel.tscn` still runs
- [ ] Portals and saves also work in a Web export, including after a page reload

## v0.4: Home Tutorial & Story Steps 1–3
The 3-step opening as placeholders: floor pickups, two stations, two harvest nodes, one night. The top-left HUD panel shows only the step and its objectives. Pickups and other messages go to a separate log at the bottom left (newest last, 8 at most, hidden after 6 quiet seconds) and to the console. **F** uses stations and nodes; floor items are picked up by walking over them.

1. **Settle in (Home):** pick up stone, wood, and fiber; cook at the bonfire. Eggs are optional.
2. **Make tools:** craft a pickaxe or axe, and a short sword, at the workbench; harvest a rock (pickaxe) or tree (axe) in Wild.
3. **Survive (Wild):** night falls for 15 seconds. You need one cooked food at the end. If you leave or have none, re-enter Wild to retry.

- **Maps:** `data/maps.gd` holds `danger_level`, pickups, and reset fields. Home is danger level 1: floor pickups only, no enemies or nodes. The reset fields are placeholders; pickups and nodes come back whenever a map loads.
- **Story state:** `world.json` stores the step, objective flags, and whether the opening is complete. Objectives done early still count.
- **Saving:** on each new objective, each craft, and each portal trip.

**Not built yet:** map reset timers, enemies and damage, gear stats and equipping, inventory UI, and anything after Step 3.

### Checklist
- [ ] A new game can be played from Step 1 to "Opening complete"
- [ ] Quitting and restarting mid-step keeps the step, objectives, and items
- [ ] A v0.3 save still loads
- [ ] The night check fails without cooked food and can be retried
- [ ] Each action shows a HUD message and prints to the console
- [ ] `test_feel.tscn` still runs
- [ ] The opening and restart both work in a Web export

## v0.4.x Polish: Inventory, Attack, Night Mobs
Replaces the v0.4 notes above where they differ.

- **Inventory (Tab):** read-only list of materials, food, gear, and furniture. The game keeps running while it's open.
- **Attack (left-click):** a short swing toward the cursor. Orbit is middle-drag in Home and Wild; `test_feel.tscn` keeps right-drag.
- **Wild:** always night while visiting, with 2 slimes and 2 rats at random spawn points. They chase when close, wind up, then strike. During Step 3, surviving 15 seconds brings morning; mobs stay.
- **One hit kills,** both ways. A knocked-out player wakes up at Home and keeps everything. Stats and HP come later.
- **Drops:** slime → egg, rat → rat hide, as normal floor pickups.
- **Authority:** `SaveManager` is the only place that changes inventory and story; `Combat` is the only place that spawns mobs, decides hits, and creates drops. Both act only on the server. Players and UI only send requests or read.
- **Reset progress:** a button at the bottom of the controls panel, with a confirmation. `SaveManager.reset_progress()` removes the current map, replaces both saves with new ones, clears combat state (`progress_reset` signal), then loads Home at its spawn point.
- **HUD:** the controls and inventory panels are opaque, so map labels like "Wild" don't show through them. The inventory is kept narrow so it clears the "Wild" label in Home's starting view.
- **Still single-player only:** one inventory, and knockouts reload the map. Both need per-player handling in v0.5.

### Checklist
- [ ] Tab shows and hides the inventory, and it updates live after pickups, crafting, and eating
- [ ] Left-click attacks toward the cursor, never through the HUD; middle-drag orbits
- [ ] Entering Wild turns it dark and spawns 4 mobs, never next to the player
- [ ] Mobs chase, give up when outrun, and can be dodged during the wind-up
- [ ] Mobs and players go down in one hit; the player wakes up at Home with items intact
- [ ] Each kill gives exactly one drop, and it shows in the inventory after pickup
- [ ] Steps 1–3 can still be completed
- [ ] Reset progress needs a confirmation, always ends at Home's spawn point as a new game (from Home, Wild, a night check, or a knockout), and stays reset after a restart
- [ ] Map labels never show through the inventory or controls panels
- [ ] Left-click, middle-drag, and Tab work in a Web export without triggering browser actions
