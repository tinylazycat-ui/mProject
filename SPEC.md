# SPEC

**Current version: v0.5** (see the end of this file). Older sections stay as the baseline; where they conflict, the newest wins.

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

## v0.5: Local Co-Op Skeleton (LAN / local)
Two to four copies of the native game on one PC or the same LAN, all running the same version of the project (close and reopen every copy after an update; a mismatched guest is turned away). Playing alone is unchanged and opens no network port. No GodotSteam, Tailscale, or web co-op yet.

- **Layers:** `net/net.gd` (autoload `Net`) runs the session and holds every RPC. `net/transport.gd` is what a transport must provide; `net/enet_transport.gd` is the ENet one. Game code never touches ENet.
- **Connection:** port 28450, up to 3 guests. The Host button listens on all interfaces so PCs on the same LAN can join; `--host` listens on 127.0.0.1 only. Join connects to the IP typed in the panel (default 127.0.0.1); `--join` always uses 127.0.0.1.
- **Game version:** `GAME_VERSION` in `net/net.gd`, shown at the bottom right with a local date and time, like "v0.5 · 12-27 07:26": when the build was exported, or when the game was started if run from the editor. Host and guest compare `GAME_VERSION` before the guest is let in, never the time. If it differs, the host never admits the guest, and both are told which versions they have. Change it for every build you share.
- **Host decides everything:** guests send a move direction, attack, interact, or reset request. The host checks sender, NaN/inf, bounds, range, cooldown, and rate, then sends back the results. Flooding, a wrong protocol version, or never saying hello gets a guest disconnected. Guests can't message each other.
- **Guests:** play a character that belongs to the host's world, and share the host's story. The host keeps it in `user://guests.json` and brings it back when they rejoin; the first time, they start new. Guests never send items, only a random private ID (`user://guest_token.txt`); the host stores just its hash. Joining again with the same ID replaces the earlier connection. Their own saves are put aside untouched and come back when they leave.
- **Reset progress:** host only. It also erases every guest's character in that world, connected or not.
- **Knockouts:** alone or in co-op, you wake up at your checkpoint after a moment. It is saved with the character, starts as Home, and is set when you take a portal out of a safe map (danger level 1). Beds can set it too once they exist.
- **Inventory panel:** stays open or closed when you change maps.
- **Colors:** the host gives each player a session slot, and the slot sets the color on every screen: host blue, then orange, green, and purple. A guest gets the lowest free slot, so their color can change when they rejoin.
- **Names:** set in the controls panel before hosting or joining, 16 characters at most. Left blank, you are "Player" and your slot number. The host cleans every name and sends the list of slots and names to all guests.
- **Name tags:** a "Name tags" switch in the controls panel shows names above all characters on your screen only. Off by default. The name and switch are kept in `user://settings.json`, which Reset progress leaves alone.
- **Night check in co-op:** everyone standing in Wild eats one cooked food; one fed player is enough to pass. If it fails, the next player to enter Wild starts another try.
- **Separate travel:** a portal moves only the player who walks in, and only the host can move anyone. The host keeps running every map that has players on it, unseen if it isn't there itself. An empty map unloads and starts fresh next time.
- **Rejoining:** while hosting, the host records every player's map and position with their character. A guest rejoins on the map they left, wherever the host is; first-time guests start at Home. They get their last position if it's clear, otherwise the nearest clear ground within 8 m, otherwise clear ground at that map's portal entrance. Leaving while knocked out means rejoining at the checkpoint. The host's own location is recorded but not used: the game still starts at Home.
- **Unarmed punch:** new characters start with no weapon, and left-click punches. Punches reach 1.6 m, weapons 2.4 m, with the same cooldown. Any hit still knocks a mob out; the lower punch damage is only data until HP exists. Crafting the Short Sword equips it.
- **Attack checks (host):** no attacks while knocked out, during the cooldown, with a bad direction, or with a non-weapon in the weapon slot.
- **Inventories are per player,** not shared. Story progress is shared.

**Known limits:** Guests can't bring their own character or take items home. The private ID is sent unencrypted, so only join hosts and networks you trust. Guest movement isn't predicted, so it will feel delayed on a real network.

### Running two copies
Use the Host and Join buttons in the controls panel, or in PowerShell (`godot` is your Godot 4.8 executable):
```
godot --path godot-mproject -- --host
godot --path godot-mproject -- --join --profile=guest
```
`--port=28451` changes the port (use it on both). `--profile=name` gives that copy its own saves. Without it, both copies share the same save files, and whichever saves last wins. Each guest on one PC needs a different profile, or the second one to join takes the first one's place.

### Checklist
- [ ] Playing alone works as before, with no Host or Join
- [ ] Host, then Join: both see each other move, with the same colors on both screens (host blue, first guest orange)
- [ ] A guest's pickups, crafting, and drops go only to that guest; story progress is shared
- [ ] A guest can kill mobs and be knocked out, and both screens agree
- [ ] A portal moves only the player who uses it, whether host or guest; the other one can keep moving, picking things up, and fighting
- [ ] Meeting again on either map works, and both see the same pickups and mobs
- [ ] A new character punches, and has to get closer than with a sword; both screens show the punch
- [ ] Crafting the Short Sword equips it (Tab), and left-click swings it. After Reset progress, you punch again
- [ ] A new copy can join while the host is in Wild, and starts at Home
- [ ] A guest who leaves in Wild or at Home rejoins there in the same spot, with the host on either map, also after the host restarts
- [ ] If someone stands on that spot, the guest appears beside them, never inside a wall, tree, or prop
- [ ] A guest who leaves while knocked out rejoins at Home
- [ ] A guest's Reset progress is refused; the host's resets both
- [ ] Guest leaves: the character disappears for the host, and the guest is back Home with their own items
- [ ] Host leaves or closes the window: the guest is back in their own Home, offline and with their own items, and a "Host left the session" notice stays up until dismissed
- [ ] A guest who leaves and rejoins has the same items, also after the host restarts
- [ ] An open inventory panel stays open through a portal, for host and guest
- [ ] Knocked out in Wild, host or guest wakes up at Home with items intact, and the other player stays where they are
- [ ] Names and colors match on every screen, including after a portal and for someone who joins late
- [ ] Name tags are off at first; the switch works offline and in co-op, and stays set after a portal and a restart
- [ ] Typing a name with W, A, S, or D in it doesn't move the character
- [ ] The version and time show at the bottom right, the time stays the same through a portal, and clicks pass through
- [ ] Two builds with the same `GAME_VERSION` but different times can play together
- [ ] With a different `GAME_VERSION`, Join is refused with a message naming both versions; the guest stays in their own world and the host's session carries on
- [ ] Join with no host gives up after 5 seconds, and the game stays playable
