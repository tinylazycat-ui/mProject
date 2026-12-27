# SPEC

**Current version: v0.6.5** (see the end of this file). Older sections stay as the baseline; where they conflict, the newest wins.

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
- **Game version:** `GAME_VERSION` in `net/net.gd`, shown at the bottom right. Host and guest compare it before the guest is let in. If it differs, the host never admits the guest, and both are told which versions they have. Change it for every build you share.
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
- [ ] The version shows at the bottom right, and clicks pass through it
- [ ] With a different `GAME_VERSION`, Join is refused with a message naming both versions; the guest stays in their own world and the host's session carries on
- [ ] Join with no host gives up after 5 seconds, and the game stays playable

## v0.6: Core Loop — Gather, Craft, Stash, Fight
Replaces the notes above where they differ. No new maps, story steps, or mob types. `GAME_VERSION` is now "v0.6", so v0.5 builds can't join.

- **Prompts:** say what F will do right now: what gets made, what is missing, which tool is needed, or how much the stash will store or give. They update as items change. They are only hints; the host decides.
- **Failed actions:** cost nothing and give nothing. There is still no XP; when it is added, only successful actions may give it.
- **Harvest nodes:** Wild has two rocks and two trees. A used one regrows after 45 seconds, once no player or mob is within reach, and also whenever the map is loaded again.
- **Tool slots:** pickaxe and axe each have their own slot. Crafting a tool puts it there, gathering picks the right one by itself, and the weapon stays equipped. Older saves are updated when loaded.
- **Pockets and stash:** each character has their own pockets. The chest at Home is part of the world save and shared by everyone in that world, guests included. F stores all carried materials, or takes everything out if none are carried. Food, gear, and furniture stay in pockets. Crafting uses pockets only. The inventory panel lists the stash too.
- **Mob HP:** slime 6, rat 4. Fists do 2, Wooden Sword 3, Short Sword 5. Players still go down in one hit.
- **Hits:** knock the mob back, interrupt its attack, and stagger it for 0.3 seconds, with a flash on every screen on that map. Fists are faster (0.35 s) than swords (0.5 s) but push less. The numbers are in `data/gear.gd` and `data/mobs.gd`.
- **Hit-stop:** briefly holds only the attacker and the mob. Never use `Engine.time_scale` for it: the host runs the game for everyone.

### Smoke test (one PC, about 5 minutes)
Alone, starting from a save made before v0.6 if you have one:
- [ ] No errors in the Output panel; old items are still there, and tools show as "(equipped)"
- [ ] The bonfire and workbench prompts show what is missing, then what F will make once you can afford it
- [ ] F without enough materials changes nothing in the inventory (Tab)
- [ ] Stash: F stores all materials, F again takes them back, and the counts match
- [ ] Store materials, restart the game: they are still in the stash
- [ ] In Wild, a node without its tool says what it needs; with it, you swing, get 3, and the node disappears. Step back and it returns after about 45 seconds
- [ ] Fists: slime falls in 3 hits, rat in 2. Short Sword: slime in 2, rat in 1. Hits push the mob back and stop its attack
- [ ] Take a portal with Tab open, mid-swing, and right after a hit: no errors, and the panel stays open
- [ ] Get knocked out in Wild: you wake up at Home with your items
- [ ] Reset progress empties the pockets and the stash

With a second copy (`--join --profile=guest`):
- [ ] Hits, flashes, tool swings, and used or regrown nodes look the same on both screens
- [ ] What one player stores, the other sees and can take; pockets stay separate
- [ ] The guest rejoins with their items and tools; closing the host still shows the "Host left the session" pop-up

## v0.6.1: Inventory Actions, Health & Stamina, Item Stats
Replaces the notes above where they differ. `GAME_VERSION` is "v0.6.1", so older builds can't join.

- **Inventory panel (Tab):** click gear to equip it or put it away, and food to eat one. Next to the stash, click a material to store or take the whole stack; Shift+click moves one. Hover for stats. F at the stash still moves everything. Clicks only send a request; the host checks the item, the distance to the stash, and the space.
- **Stacks:** up to 99 of each item in pockets and 999 in the stash. Bigger pocket stacks from older saves are kept but can't grow. If something doesn't fit, the player is told, and nothing is lost: pickups stay on the floor, nodes stay unharvested, and the rest of a transfer stays where it was.
- **Transfers:** pockets and stash are saved together. If either can't be written, both are put back. The side that lost items is written first, so a crash in between can't double them.
- **Health (20):** slimes hit for 8, rats for 6, minus armor, but always at least 1. At 0 you are knocked out and wake up rested at your checkpoint. Regrows 1 per second after 5 seconds without a hit. Kept with the character, so rejoining doesn't heal.
- **Stamina (100):** every attack and tool use has a cost. Regrows 30 per second, starting 0.8 seconds after the last use. Without enough of it the action doesn't happen: no swing, no cooldown, no cost, no items. The bar turns red when the next attack isn't affordable.
- **Food:** Herb Broth gives 8 health and 50 stamina, Cooked Egg 12 and 30. It isn't eaten if both bars are full. The Step 3 night check still needs one left at the end.
- **Item stats:** in `data/gear.gd`, shown in the tooltips and used as they are by `combat.gd` and `harvest_node.gd`. Attacks and tools share one cooldown check, `Combat.begin_action()`.
- **Cloth Tunic:** made at the workbench from 2 fiber and 1 rat hide. Armor 2.

### Smoke test (one PC, about 5 minutes)
Alone:
- [ ] No errors in the Output panel, and an older save still has its items, tools, and stash
- [ ] Both bars show at the bottom. Attacking and mining drain stamina, and it refills shortly after you stop
- [ ] Punch until the bar is red: no swing happens, "Too tired" shows, and it works again after a rest. A node used while too tired stays, and gives nothing
- [ ] Tab: put the sword away (you punch), then equip it again (you swing). Tooltips show each item's stats
- [ ] Put the pickaxe away, then mine: it is equipped again by itself
- [ ] At the stash, click and Shift+click move all or one, and the totals always add up. Away from it, you are told to go there
- [ ] Clicking the panel never attacks
- [ ] Take hits from a slime: three knock you out, and you wake up at Home with full bars. With the Cloth Tunic it takes four
- [ ] Food heals, and is refused when both bars are full
- [ ] Portals keep both bars and the open panel. After a restart, items, gear, stash, and health are as you left them
- [ ] Full pockets (use `--profile=test` and set `MAX_POCKET_STACK` to 3 for the test): the pickup stays on the floor and you are told why

With a second copy (`--join --profile=guest`):
- [ ] The guest's bars, equipping, eating, and stash clicks all work, and only change the guest
- [ ] Both click the same stash stack at once: only one gets it
- [ ] The guest rejoins with the same items, gear, health, and place. Name tags and the "Host left the session" pop-up still work

## v0.6.2: Mob Health Bars, Hunger, Stash & Recipe Lists, Character Screen
Replaces the notes above where they differ. `GAME_VERSION` is "v0.6.2", so older builds can't join. New save fields have defaults, so older saves still load.

- **Mob health bars:** appear over a mob once it has been hurt. The host sends mob HP with the positions, so players who arrive later see them too.
- **Damage numbers:** rise and fade over whatever was hit: yellow on mobs, red on players. They belong to the map, so a defeated mob can't leave one stuck.
- **Food (100):** drains 0.2 per second, and is kept with the character. Below 25 you are hungry: a message says so, the bar turns red, stamina regrows half as fast, and health doesn't regrow. Hunger never hurts or knocks out.
- **Eating:** Herb Broth gives 35 food and Cooked Egg 50, on top of their health and stamina. After a meal there is a 5 second wait, with a message when it is over. Eating too soon, or with all three bars full, is refused and uses nothing up. The Step 3 night meal counts as food but ignores the wait.
- **Home stash:** F opens a panel with what is in the stash and what is in your pockets. Click a material to move the stack, Shift+click for one, or move everything. F again or walking away closes it. Still materials only. The inventory panel shows the contents anywhere, but moving is done here.
- **Containers and owners:** a request only names an action and an item. The host takes the pockets from the sender's peer ID and the stash from its own world, so nobody can name someone else's pockets.
- **Recipe lists:** F at the bonfire or workbench lists its recipes with what you have of each ingredient: white if you can make it, gray if not. Clicking asks the host, which checks the station, distance, ingredients, and space. Gear you already have can't be made again.
- **Character screen (C):** name, level, armor, and the stats of your current attack. Level comes from skill XP, which nothing gives yet, so it is always 1. The C key is ignored while a text field has focus.
- **Camera snap** moved from C to V.

### Smoke test (one PC, about 5 minutes)
For the hunger steps, set `FOOD_DRAIN` in `scripts/combat.gd` to 5.0 for the test, then back to 0.2.

Alone:
- [ ] No errors in the Output panel, and an older save still loads with its items, gear, and stash
- [ ] Hit a slime once: a bar and a number appear, and the bar matches its health. Defeat it: both are gone within a second
- [ ] Take a portal right after a hit: no errors, and nothing is left floating
- [ ] Get hungry: the message shows once and the bar turns red. Eat: it goes up. Eat again at once: refused, no food used, and "You can eat again" follows
- [ ] F at the stash lists its contents. Take one, take a stack, store one, and move everything: the totals always add up. Walking away closes it
- [ ] F at the workbench and bonfire: rows are white or gray as they should be, a white one crafts and updates the list, and a gray one only says why not
- [ ] C opens and closes the character screen, and its attack changes when you put the sword away. Typing "c" in the name or address field doesn't open it. Tab still works on its own, and V snaps the camera
- [ ] Restart: food, health, items, and stash are as you left them

With a second copy (`--join --profile=guest`):
- [ ] Both screens show the same mob bars and damage numbers
- [ ] The guest can eat, craft, and use the stash. Only their own pockets change, and the stash changes for both
- [ ] The guest's character screen shows their own name
- [ ] The guest rejoins in the same place with the same items. Name tags and the "Host left the session" pop-up still work

## v0.6.3: Roll, Crits, Combat Log, Placeables, Recycler
Replaces the notes above where they differ. `GAME_VERSION` is "v0.6.3", so older builds can't join. Older saves still load.

- **Crafting from the stash:** recipes count your pockets plus the stash, if there is a stash on the map you are on. Pockets are used up first. The world and the character are saved as one step: if either fails, both go back, and the side that lost items is written first. Moving, recycling, trashing, and placing work the same way.
- **Spare tools:** gear can be crafted any number of times, up to 99 of each in pockets. A spare of what is already equipped stays in pockets.
- **Aim:** attacks go toward the cursor's spot on the ground.
- **Roll (Space):** along the direction you are moving, or facing if you stand still. 25 stamina, 0.8 seconds between rolls, about 4 m. Mobs miss you during it, and you can't attack or gather until it ends. Without enough stamina nothing happens and nothing is used.
- **Crits:** each weapon has a chance (fists and Wooden Sword 10%, Short Sword 15%) to deal double damage. The host rolls it.
- **Damage numbers:** white for normal hits, large yellow "CRIT 10!" for crits, red for damage you take.
- **Message log:** always visible, with a General and a Combat Log tab, each keeping its last 100 lines until the game closes. The Combat Log records hits, crits, damage taken, dodges, defeats, crafts, and recycling. There is no text chat.
- **Placing:** click furniture in the inventory to put it in front of you, turned the way you face in 45 degree steps. G picks it up. Home only. The request names only the item: the host picks the spot from where it has the player, and refuses blocked spots, portals, and the arrival area. Placed furniture is in the world save and belongs to everyone there.
- **Resting:** F on furniture with a `rest` value multiplies health and stamina recovery until you move, act, or are hit: Wooden Chair 2x, Fiber Bedroll 4x. The usual waits and hunger rules still apply.
- **New recipes (workbench):** Fiber Bedroll from 4 fiber, Trash Can from 1 wood and 2 stone.
- **Recycler (at Home):** takes one item from your pockets apart for half of each ingredient, rounded down, but at least one. Food and equipped gear are left alone.
- **Trash Can:** F lists your pockets. Click an item, then the separate "Yes" row, to delete the whole stack for good. Items can't be dropped on the floor yet.
- **Closest first:** with several usable things in reach, only the closest shows its prompt and reacts.
- **Building hook:** `data/building.gd` is an empty list for floors, walls, and roofs. Entries there would be carried, placed, and saved like furniture. Snapping and stacking are not designed yet.
- No story changes.

### Smoke test (one PC, about 10 minutes)
Alone:
- [ ] No errors in the Output panel, and an older save still loads with everything in it
- [ ] Store all materials at Home. The workbench still shows recipes as craftable, crafting works, and the stash goes down by the right amount
- [ ] Craft two pickaxes: the second stays in your pockets
- [ ] Attacks go toward the cursor while you walk another way
- [ ] Space rolls the way you move, and away from the slime's wind-up it dodges the hit. Roll until out of stamina: "Too tired", and no roll. Typing a space in the name field doesn't roll
- [ ] Numbers are white, crits large and yellow, damage taken red. The Combat Log tab has a line for each, scrolls, and is still there after a portal
- [ ] Craft and place a bedroll and a trash can, and place the chair. Too close to a wall, the portal, or the entrance is refused, and the item stays in your pockets
- [ ] Get hurt, wait 5 seconds, then rest: health returns faster on the bedroll than on the chair, and moving stops it
- [ ] Recycle a pickaxe: you get 1 stone. Trash something: nothing is deleted until you click "Yes"
- [ ] Pick furniture up with G. With the trash can's panel open, picking it up closes the panel
- [ ] Restart: placed furniture is where you left it, and nothing is doubled or missing

With a second copy (`--join --profile=guest`):
- [ ] The guest can roll, craft from the stash, place, rest, recycle, trash, and pick up, and each of these shows on both screens where it should
- [ ] Rejoining shows the furniture and brings the guest back to the same place
- [ ] Portals, name tags, and the "Host left the session" pop-up still work

## v0.6.4: Placement Ghost, Moving Furniture, Free Roll
Replaces the notes above where they differ. `GAME_VERSION` is "v0.6.4", so older builds can't join. The save format hasn't changed.

- **Combat Log:** only fighting: hits, crits, dodges, damage taken, healing from food, defeats, and knockouts. Slow health recovery isn't listed. Crafting, recycling, and everything else go to General.
- **Placing:** clicking furniture in the inventory shows a ghost at the cursor, up to 4 m away: green where it fits, red with the reason where it doesn't. Left-click places it, R turns it 45 degrees, right-click or Esc cancels. The item stays in the pockets until the host has placed it.
- **Moving:** M on a placed piece shows the same ghost for it. The piece stays where it is until the host accepts the new spot, so canceling, disconnecting, or a refusal can't lose it. G still picks it up into pockets.
- **What the host checks:** requests now name a spot and an angle. The host rejects bad numbers, sets the height itself, and repeats every check the ghost made: Home only, distance from where it has the player, arrival area, portals, and anything in the way. For a move it also checks the distance to the piece.
- **Roll:** costs nothing. Its only cooldown is the roll itself (0.3 seconds), so the next one can start as soon as it ends. Stamina keeps refilling during it. `ROLL_SPEED` and `ROLL_SECONDS` are in `scripts/player.gd`.
- **Crafting from the stash** is unchanged.

### Smoke test (one PC, about 5 minutes)
Alone:
- [ ] No errors in the Output panel, and an older save still loads with its furniture in place
- [ ] Craft, recycle, and store something: messages show in General only. Fight, get hit, and eat while hurt: those show in the Combat Log
- [ ] Click the chair in the inventory: a ghost follows the cursor, red near walls, the portal, and the entrance. R turns it, and the camera stays still
- [ ] Click a green spot: it is placed there, turned the same way, and you don't attack. Click a red one: nothing is placed and the reason shows
- [ ] Right-click or Esc cancels, and the chair is still in your pockets
- [ ] M on a placed piece, then click: it moves, also by less than its own size. Cancel: it stays
- [ ] Roll with an empty stamina bar: it works, and stamina doesn't drop. Mashing Space never starts a second roll before the first ends
- [ ] Crafting still uses the stash, and a restart keeps moved furniture where you put it

With a second copy (`--join --profile=guest`):
- [ ] The guest can place, move, and pick up, and both screens match
- [ ] The host picks up a piece while the guest is moving it: the guest's ghost disappears, and there is only one of it
- [ ] Portals, name tags, rejoining in place, and the "Host left the session" pop-up still work

## v0.6.5: Steady Swings, Hold to Attack, Starter Skill
Replaces the notes above where they differ. `GAME_VERSION` is "v0.6.5", so older builds can't join. The save format hasn't changed.

- **Arc and reach:** set per weapon and skill in `data/gear.gd` and `data/skill_gems.gd`. The hit check and the visible swing both use those numbers. The character faces the aim until a swing is over; before, turning to walk dragged the blade past its real arc.
- **Basic attack (left-click):** costs no stamina. Fists reach 1.6 m and 90° wide, swords 2.4 m and 120°.
- **Skill (right-click):** Slash, the starter gem every character has. Twice the weapon's damage (fists included), 3 m reach, 200° wide, strong knockback, 30 stamina, 0.9 second cooldown. Without enough stamina there is no swing, no cost, and no reward, and "Too tired" shows.
- **Holding:** either button keeps attacking toward the cursor. If both are held, the skill goes first. A quick click just before an attack is ready still counts: 0.3 seconds for the attack, 0.6 for the skill.
- **Out of a roll:** a roll ends the current swing and its cooldown, so an attack can start the moment the roll is over.
- **Network:** guests send which button is held and where they aim, together with their movement. The host decides every attack.
- **Stamina** is now used by the skill (30) and tools (20). The bar turns red when the skill isn't affordable.
- **Placing:** the mouse wheel turns the ghost, up for left and down for right, and R still turns it left. The camera's zoom works again once the ghost is gone.
- Chat color settings are left for later.

### Smoke test (one PC, about 5 minutes)
Alone:
- [ ] No errors in the Output panel, and an older save still loads
- [ ] Hold left-click while walking in circles: every swing looks equally wide and points at the cursor, and only mobs inside it are hit
- [ ] Holding left-click never uses stamina, with fists and with a sword
- [ ] One quick click gives exactly one attack
- [ ] Hold left-click and press Space: attacks continue as soon as the roll ends
- [ ] Right-click: a wide, strong swing that uses 30 stamina. Hold it until the bar is red: it stops, "Too tired" shows, and it goes on once there is enough
- [ ] Clicking panels never attacks, and right-click to cancel the ghost doesn't use the skill
- [ ] While the ghost shows, the wheel turns it both ways and the camera doesn't zoom. After placing or canceling, the wheel zooms again
- [ ] The Combat Log still shows only fighting, and crafting still uses the stash

With a second copy (`--join --profile=guest`):
- [ ] The guest can hold both buttons and attack right out of a roll, and swings look the same on both screens
- [ ] Portals, name tags, rejoining in place, and the "Host left the session" pop-up still work
