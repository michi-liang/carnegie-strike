# Reference Repos

Open-source projects we keep as **read-only reference material**. They live in
`references/`, which is git-ignored. Fetch them with:

```bash
./scripts/fetch_references.sh                                           # macOS / Linux / Git Bash
powershell -ExecutionPolicy Bypass -File scripts\fetch_references.ps1   # Windows
```

The scripts shallow-clone each repo (`--depth 1`) and skip Git LFS binaries, so
some image and model files are small placeholder files. Nothing is built or installed. They also add `references/.gdignore`, so Godot doesn't treat the
repos as part of the game. Without it, Godot tries to load Effekseer's addon from `references/`.

**Rules**
- Read them to learn patterns and APIs. Don't edit them, build them, or add them as dependencies.
- Don't copy code into the game without checking the license section below and
  adding the required credit to a `THIRD_PARTY_NOTICES.md` (which we'll create the
  first time we copy anything).
- If we decide to *use* an addon (Terrain3D, Effekseer), install it from its official
  release (Godot Asset Library or GitHub Releases) into `addons/`. Don't install it from `references/`.

**Engine:** The target is the newest stable Godot 4.x (4.8 as of Dec 2026) with Jolt as the 3D physics engine. See CLAUDE.md for the current project settings.

| Repo | License | Can we copy code? | Godot relationship |
|---|---|---|---|
| JoltPhysics | MIT | Yes, with credit | **Built into Godot 4.4+** (engine module) |
| Terrain3D | MIT | Yes, with credit | **GDExtension addon** (drop-in, no engine rebuild) |
| EffekseerForGodot4 | MIT (+ third-party libs) | Yes, with credit | **GDExtension addon** + external effect editor |
| recastnavigation | zlib | Yes; credit appreciated, not required | **Built into Godot** (used inside `NavigationServer3D`) |

> Not included: Zylann/godot_voxel. We don't plan voxel environments, and it
> mainly ships as a C++ module that needs a custom engine build.

---

## JoltPhysics — `references/JoltPhysics`

**What it is:** A fast, multithreaded C++ rigid-body physics library, used in
Horizon Forbidden West and Death Stranding 2. Godot 4.4+ includes it as a built-in 3D
physics engine (Project Settings → Physics → 3D → Physics Engine = `Jolt Physics`).

**License:** MIT, © 2021 Jorrit Rouwe. We can copy code if we include the
copyright notice and MIT license text with the game.

**Godot relationship:** Built in. We use it through Godot's normal nodes
(`CharacterBody3D`, `RigidBody3D`, `Area3D`, `PhysicsDirectSpaceState3D`
raycasts). We never call this C++ code directly. Godot's `CharacterBody3D.move_and_slide()`
is Godot's own character logic running on top of the physics server. It isn't Jolt's
`CharacterVirtual`.

**Most useful to read:**
- `Docs/Architecture.md`: how bodies, layers, broadphase, and collision queries
  work. Helps explain Godot+Jolt behavior such as collision margins, ghost collisions, and sleeping.
- `Samples/Tests/Character/CharacterVirtualTest.cpp`, `CharacterBaseTest.cpp`:
  kinematic character handling for stairs, slopes, and step-up. Useful ideas for FPS movement.
- `Samples/Tests/BroadPhase/BroadPhaseCastRayTest.cpp`: ray casts, the basis of hitscan
  weapons (in Godot this is `PhysicsDirectSpaceState3D.intersect_ray`).
- `Docs/ReleaseNotes.md`: behavior changes between versions.

---

## Terrain3D — `references/Terrain3D`

**What it is:** A high-performance editable terrain system for Godot 4 (clipmap
LOD, sculpting, texture painting, foliage instancer, holes, navigation baking).

**License:** MIT, © 2023–2026 Cory Petkovsek, Roope Palmroos, and contributors.
We can copy code if we keep the copyright and license notice.

**Godot relationship:** A GDExtension addon (`project/addons/terrain_3d/`), so no
engine rebuild is needed. Its `.gdextension` declares `compatibility_minimum = 4.6`.
Check that its current release supports Godot 4.8 before installing it.

**Relevance to us:** The campus has real elevation changes, like the slope down
the Cut, the stairs toward Flagstaff Hill, and the grade along Forbes and Frew. Terrain3D
can carry the outdoor ground. Buildings stay as modeled meshes on top of it.

**Most useful to read:**
- `doc/docs/heightmaps.md`, `doc/docs/import_export.md`: importing real
  elevation data (e.g. a DEM of the campus area) as a heightmap.
- `doc/docs/collision.md`, `doc/docs/navigation.md`, `doc/docs/occlusion_culling.md`,
  `doc/docs/performance.md`: important for a competitive shooter's frame rate and hit detection.
- `doc/docs/texture_painting.md`, `doc/docs/texture_prep.md`, `doc/docs/instancer.md`:
  painting grass and paths, and placing trees and props.
- `project/demo/Demo.tscn`, `project/demo/NavigationDemo.tscn`,
  `project/demo/CodeGeneratedDemo.tscn` and `project/demo/src/`: working example scenes and scripts.
- `doc/api/`: class reference.

---

## EffekseerForGodot4 — `references/EffekseerForGodot4`

**What it is:** The Godot 4 runtime for **Effekseer**, a particle/VFX tool. You
author effects in the separate Effekseer editor app and play the resulting
`.efkefc` files in Godot. It's a candidate for ability effects, smokes, flashes, muzzle
flashes, and impacts.

**License:** MIT, © 2020 Effekseer. The `Dev/Effekseer` submodule (Effekseer core)
is also MIT, but its `Dev/Cpp/3rdParty/` folder holds other projects (glslang,
libpng, zlib, imgui, etc.) under their own licenses. Check those separately if we
ever copy from them.

**Godot relationship:** A GDExtension addon (`Dev/Godot/addons/effekseer/`), so no
engine rebuild is needed. It needs Godot 4.6+ according to its changelog. The repo was last
updated Aug 2026, so confirm Godot 4.8 compatibility first. Note that Godot's
built-in `GPUParticles3D` may cover many of our needs without any addon.

**Most useful to read:**
- `Demo/scenes/Scene3D.tscn`, `Action3D.tscn` and `Demo/scripts/`: how effects
  are spawned, positioned, and triggered from GDScript.
- `Demo/effects/`: example effect assets (some binaries are LFS placeholders).
- `Docs/source/en/how-to-use.md`, `api-reference.md`, `faq.md`: user docs.
- `Dev/Godot/addons/effekseer/`: the addon as it would be installed.

---

## recastnavigation — `references/recastnavigation`

**What it is:** The industry-standard navmesh generator (Recast) and pathfinding,
crowd, and tile-cache library (Detour).

**License:** zlib, © 2009 Mikko Mononen. We can copy and modify code. We must not
claim we wrote the original and must mark altered versions. Credit in the game is
appreciated but not required.

**Godot relationship:** Built in. Godot's `NavigationServer3D`,
`NavigationRegion3D`, and `NavigationAgent3D` use Recast internally to bake navmeshes.
We'd only need it if we add bots, practice-range targets that move, or AI pathing.

**Most useful to read:**
- `Docs/_1_Introduction.md`, `Docs/_3_FAQ.md`: how navmesh baking works and
  what the parameters mean (agent radius, height, max climb, slope). These map directly
  onto Godot's `NavigationMesh` settings.
- `Recast/Source/Recast.cpp`, `RecastRegion.cpp`: the baking pipeline, if
  Godot's navmesh does something unexpected.
- `DetourCrowd/`: local avoidance for groups of agents.
- `RecastDemo/`: a desktop tool (C++/SDL) that shows each baking step.
