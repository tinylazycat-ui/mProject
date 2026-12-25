# AGENTS.md

Rules for any coding agent working in this repo.

## Engine & Runtime
- Godot 4.8, standard (non-.NET) build. GDScript only.
- Compatibility renderer (`gl_compatibility`), for fast HTML5 web exports.
- The Godot project lives in `godot-mproject/`.
- No third-party plugins unless `SPEC.md` calls for them.

## Docs
- `ROADMAP.md`: core build scope (Home + Wild + first 3 story steps) and milestones.
- `SPEC.md`: current build contract. If something isn't in it, don't build it.
- Non-core brainstorms stay in Notion: *mProject — Long-Term Project Manager (Non-Core Brainstorm Hub)*. Don't copy them into the repo.

## Git & Scope
- Never run `git commit` or `git push`. The user reviews and commits.
- Only edit files inside `mProject/`.
- Keep changes minimal and within the current `SPEC.md` version.
- List every file created or modified when finishing a task.

## Verification
- In PowerShell, from the repo root: `git status` and `git diff`. New files don't show in `git diff`; open them directly.
- In Godot 4.8: open `godot-mproject/` and confirm there are no errors in the Output panel.
- Once there is a playable scene (v0.2+): run it, then test a Web export in a browser.
- If a check couldn't be run, say so. Never report it as passed.

## Multiplayer & Connection Security (Mandatory)
Networking starts in v0.5. These rules apply to any networking code, including prototypes.

### Connections
- Bind to `127.0.0.1` by default. Godot's ENet peer binds to all interfaces unless told otherwise, so call `set_bind_ip("127.0.0.1")` before `create_server()`.
- Never require or suggest router port forwarding, and don't use UPnP to open ports.
- Private remote tests go over Tailscale: bind explicitly to the host's Tailscale IP, not to all interfaces.
- Later, use GodotSteam relays (Steam Networking Sockets) so players don't see each other's IPs. App ID `480` is for testing only.
- Always pass an explicit, small `max_clients`.

### Authority
- The host/server is the only authority on movement results, combat, inventory, loot, building, and story state.
- Clients send inputs or requests only, never results (no "I dealt 50 damage" or "I now own this item").

### Validating RPCs
Every client-callable (`any_peer`) RPC handler must, on the server and before changing any state:
- Check `multiplayer.get_remote_sender_id()` against a connected peer that owns the target. Never trust a peer ID sent as an argument.
- Reject NaN and infinity in every float and vector component.
- Check types, array/string sizes, and that IDs exist.
- Clamp numeric values to valid bounds.
- Enforce cooldowns and per-peer rate limits using server time.

### Disconnects
- Handle peer disconnect, server loss, and failed connection.
- Free the peer's nodes, clear its rate-limit and session state, and save its data once. Leave no orphaned players or half-finished transactions.

### Serialization
- Keep `allow_object_decoding` off. Never use `bytes_to_var_with_objects()` or `get_var(true)` on network or save data.
- Never `load()` a resource or scene received from a peer or from a shared save; these can contain scripts.
- Exchange plain data (numbers, strings, arrays, dictionaries) and validate it against an expected schema, version, and size limit.
