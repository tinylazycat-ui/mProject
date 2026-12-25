# mProject Roadmap

> **Engine:** Godot 4.8 (GDScript)
> **Status:** Brainstorming / Pre-production
> **Target:** Prototype on itch.io ($0) → Optional Steam release (GodotSteam)

## Core Milestones
- [ ] **v0.1 — Repo & Agent Setup**
  - Initialize GitHub repo, `AGENTS.md` (with mandatory security rules), `SPEC.md`, and `ROADMAP.md`
  - Configure Claude Code sandbox (`sbx`) and review workflow
- [ ] **v0.2 — Core Loop Prototype**
  - Minimum playable single-player / local core mechanic
  - Basic greybox visuals & controls
- [ ] **v0.3 — Multiplayer Foundation**
  - Integrate transport (`ENetMultiplayerPeer` for local/Tailscale tests, or `GodotSteam` / Steam Networking Sockets using test App ID `480`)
  - Strict host/server authority, inputs-only RPCs, sender validation, and rate limits
- [ ] **v0.4 — Content & Progression**
  - Levels / items / rules / win-loss loop
  - Appearance customization (skins / player colors)
- [ ] **v0.5 — Juice, Audio & UI Polish**
  - Sound effects, feedback, menus, settings, error handling
- [ ] **v1.0 — Playtest & Release Prep**
  - Build export & private testing (itch.io / Steam playtest)
  - Security & code-review agent audit pass

## Ideas Parking Lot (Unscheduled)
- *Drop new ideas here so they don't derail the current milestone.*
-
