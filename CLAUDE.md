# Carnegie Strike

A tactical team shooter inspired by Valorant, set on Carnegie Mellon University's
Pittsburgh campus.

- **Engine:** The target is the newest stable Godot 4.x (4.8 as of Dec 2026) with **Jolt** as the
  3D physics engine (built in). As of v0.1, `README.md` says Godot 4.6.3+ and
  `project.godot` doesn't select Jolt yet. Check `project.godot` before assuming either.
- **Multiplayer:** Played over Tailscale. There's no dedicated server: one player
  hosts (Godot high-level multiplayer / ENet, UDP 7000 by default) and others
  connect to the host's Tailscale IP. `game/match.gd` is host-authoritative.
- **Map contract:** The arena scene must follow the "Add your models" section of
  `README.md` (static collision on layer 1, meters, spawn markers under
  `Spawns/Ember` and `Spawns/Tidal`, relay markers at `Relays/A` and `Relays/B`).
- **Platforms:** The team develops on both macOS and Windows. Keep scripts and paths cross-platform
  (provide `.ps1` versions of shell scripts, or make them work under Git Bash).
- **Team split:** One developer owns the **game environment** (the campus map,
  aiming to reproduce CMU's real layout, buildings, and elevation as accurately as
  possible). The other owns **game mechanics** (movement, weapons, abilities,
  rounds, networking).
- No voxel or destructible environments are planned.

## Reference repos

`references/` holds shallow clones of open-source projects (Jolt Physics,
Terrain3D, EffekseerForGodot4, Recast Navigation) to study. It's git-ignored.
Fetch it with `scripts/fetch_references.sh` (or `scripts/fetch_references.ps1` on Windows).

- **Read-only.** Don't edit, build, or install anything from `references/`, and
  don't add it as a dependency.
- **Before implementing physics, terrain, VFX, or navigation**, read
  `docs/REFERENCES.md`. It lists each repo's license, which folders to read, and how
  each relates to Godot (several are already built into the engine).
- Don't copy code from these repos without checking the license in
  `docs/REFERENCES.md` and adding the required credit to `THIRD_PARTY_NOTICES.md`.
