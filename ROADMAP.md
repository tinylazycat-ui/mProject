# mProject Roadmap

> **Engine:** Godot 4.8 (GDScript, Compatibility renderer for HTML5 prototyping)
> **Status:** Brainstorming / Pre-production
> **Inspirations:** *Elin* (everything is a skill, cozy sandbox/housing, crafting) × *Path of Exile 2* (real-time action combat, active/support skill gems, multi-currency economy)
> **Target Pipeline:** Fast HTML5/Web 3D core prototypes → Migrate to native PC + Steam (**GodotSteam**) once core loop feels great

## Design Pillars (Locked In)
- **Combat & Pacing:** Real-time action combat. **Pause allowed in Single-Player**; no pause in Multiplayer.
- **Camera & Perspective:** Basic 3D top-down / quarter-view (isometric-ish) with **rotatable camera** angles.
- **World & Multiplayer Structure:**
  - Hangout-focused co-op where each player owns their own persistent world and others can join with their characters.
  - Supports **Host / Join** and future **self-hosted dedicated server** (story progression tied to the host/server world, similar to *No Rest for the Wicked*).
  - **Untethered exploration:** Players are not locked to the same map and can move between `Home` and `Wild` independently.
- **Skills & Progression:**
  - *"Everything is a skill"* progression (inspired by *Elin*).
  - **Skill Gems:** Active gems + Support gems (inspired by *Path of Exile 2*).
  - Regular gear + persistent character inventory.
- **Housing & Building:** Persistent base building and decoration with **3D directional placement/rotation**.

---

## Core Milestones

- [ ] **v0.1 — Repo, Security & Agent Setup**
  - Clone `mProject`, add `AGENTS.md` (with mandatory multiplayer/connection security rules), `SPEC.md`, and `ROADMAP.md`
  - Create Godot 4.8 project set to **GDScript + Compatibility renderer** for fast HTML5 web exports
  - Configure Claude Code sandbox (`sbx`) and review workflow

- [ ] **v0.2 — HTML5 3D Sandbox Feel Test (Single Map)**
  - Singular test map with basic 3D placeholder models
  - Top-down/quarter-view **rotatable camera** + core movement
  - Confirm controls, scale, and camera angles feel good in the browser

- [ ] **v0.3 — Core Gameplay Loop (2 Maps Only: `Home` & `Wild`)**
  - Map switching between **`Home`** and **`Wild`**
  - Real-time action combat with **single-player pause**
  - Basic **skill system** (active + support gem prototype) and initial *"everything is a skill"* XP hooks
  - Regular gear + **persistent inventory**
  - Basic **housing / decoration** with **3D directional placement**
  - First **3 steps of the story** (stop here until core loop is rock-solid)

- [ ] **v0.4 — Core Polish & HTML5 Gate**
  - Tune combat feel, camera rotation, inventory UX, and building controls via fast HTML5 test builds
  - Lock down data structures so multiplayer integration doesn't require a rewrite

- [ ] **v0.5 — Native Migration & Secure Multiplayer (`ENet` / `GodotSteam`)**
  - Add Host/Join (and design for self-hosted dedicated server) using **strict server/host authority**, inputs-only RPCs, sender validation, and rate limits
  - Support **untethered player movement** across `Home` and `Wild`
  - Disable pause during multiplayer sessions
  - Tie world story progression to the host/server world
  - Wire up **GodotSteam** (Steam Networking Sockets / test App ID `480`) for relay-based IP privacy

- [ ] **v0.6 — Expansion Phase**
  - Additional maps beyond `Home` and `Wild`
  - Expanded crafting systems, new active/support skill gems, and additional story steps past step 3
  - Expanded housing furniture and building pieces

- [ ] **v1.0 — Playtest & Release Prep**
  - Full security & code-review agent audit pass
  - Private playtests → Public release prep

---

## Ideas Parking Lot (Explore & Test Later)
- **Cross-World Player Market / Economy (Maybe):**
  - Only enabled for characters/worlds played **online at all times** to prevent offline item duping/tampering.
  - Multi-currency system inspired by *Path of Exile 2* (functional currencies + gold); decide later which items are tradable as currency vs. regular items.
- **Dedicated Server Hosting:** Package a headless Linux server export for friends who want a persistent always-on world.
