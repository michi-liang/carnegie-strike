# Design: Cohon University Center, 1st Floor Map + Basic Weapon Models

Date: 2026-12-12 · Owner: environment developer · Status: approved 2026-12-12

## Intent

Carnegie Strike is a CS:GO-style tactical shooter set at CMU. The first map is the
**first floor of the Jared L. Cohon University Center (CUC)**. It is built **to real-world
scale**, so a CMU student walking through it recognizes the rooms, distances and
sightlines. This replaces the placeholder box arena (`game/arena.gd`). The work also
adds **visual models for a pistol and an AK-style rifle**. More weapons come later.

The team is split two ways. The environment developer owns the map and visuals. The
other developer owns mechanics: movement, weapons logic, rounds, networking, UI.

## Goals
- A playable map of the whole CUC 1st floor that matches the real building's
  dimensions. Walls should be within about 0.5 m of their real position.
- It meets the existing arena contract in `README.md` ("Add your models"):
  - a Node3D scene, units in meters, static collision on physics layer 1
  - at least 4 `Marker3D` children each under `Spawns/Attack` and `Spawns/Defense`
    (after PR #2), rotated so players face into the map
  - `Marker3D` at `Relays/A` and `Relays/B`
- The measurements live in one data file, so fixing a measurement means editing the
  data and rebuilding. Geometry is never hand-edited.
- Recognizable landmarks: Kirr Commons' ring of seating, McConomy's raked seats and stage,
  Wiegand Gym's courts, the University Store, the Information Desk, and Lee Lobby.
- Pistol and AK-style rifle view models that plug into the `rifle_view_model` /
  `sidearm_view_model` exports in `game/match.gd`.

## Non-goals (for now)
- Other floors, the exterior or the rest of campus. Exterior walls are visible from
  inside, but outside isn't playable.
- Weapon stats and behavior (damage, fire rate, recoil, prices). Those belong to the mechanics developer.
- HUD, menus or `game/interface.gd`.
- Photoreal textures or scanned assets.

## Anti-goals
- A map that looks like CUC but isn't to scale, for example rooms resized "for gameplay"
  without telling anyone. Any deliberate change from reality must be listed in the data file
  with a reason.
- Changing the other developer's mechanics code, except the minimal wiring listed under
  Open Questions.
- Real brand logos or trademarks on weapons. "AK-style" means a generic silhouette.

## Constraints
- Godot **4.8** (both developers). Jolt is the 3D physics engine.
- Renderer: **Forward+** (PR #2). Jolt physics is enabled in the same PR.
- Players are on physics layer 2 with mask 1. The map's collision goes on layer 1.
- The team develops on macOS and Windows. The build tool is Python, run only by the
  environment developer. The generated output is committed, so the other developer
  never needs Python.
- Sources:
  - **Room layout:** CMU's official 1st-floor wayfinding map,
    <https://www.cmu.edu/cohon-university-center/images/floor-plans/cohon-center-building-map-1st-floor.pdf>.
    It is a vector PDF with room shapes and outlines, but it has no scale bar.
  - **Scale and orientation:** the OpenStreetMap footprint (way 27574394), about
    106 × 152 m and rotated about 16°. It is ODbL, so credit "© OpenStreetMap
    contributors" in the game credits.
  - **No public source** gives ceiling heights, door widths or furniture. These are
    estimates, each marked `estimated` in the data file with its basis (photos or standard sizes).

## Approaches considered
1. **Measured pipeline (chosen).** A Python tool extracts room shapes from the official
   PDF, fits them to the OSM footprint to get meters, and writes a layout data file. A
   Godot builder turns the data into floors, walls, door openings and collision. Landmark
   detail is added on top. It is accurate, auditable and easy to correct, though the
   first pass is blocky.
2. Hand-modeling in Blender. This gives the best art, but Blender isn't installed, the work
   is hard to verify, and accuracy is limited by hand tracing.
3. Tracing the map by hand in Godot. This is fastest to start, but errors pile up with no
   way to audit them.

The user picked option 1.

## Design

### Pipeline
1. `tools/cuc_layout/extract.py` (uses pdfplumber in `.venv`) reads the PDF. It pulls out
   room polygons with their labels and fill color (the category), the building outline,
   and door/entrance markers.
2. The same tool fits the PDF outline to the OSM footprint (scale + rotation +
   offset). It reports the fit error. **Revised 2026-12-12 (user-approved):** OSM traces the roof, so
   the outline only has to fit with a mean and median error ≤ 2 m (measured: 1.88 / 1.40 m). The scale
   is verified by the regulation-width squash and racquetball courts instead: each within 0.35 m and
   the average within 3 % (measured: +1.5 %).
3. The tool writes `map/cuc_1f/layout.json`: rooms (polygon in meters, name, category,
   floor height, ceiling height, `playable` or `locked`), walls, door openings, and an
   `overrides` list for measured or deliberate corrections, each with a reason.
4. `map/cuc_1f/build_cuc.gd` is an editor script run with Godot headless. It reads
   `layout.json` and generates `map/cuc_1f/cuc_1f_shell.tscn` with meshes, collision on
   layer 1, and door openings. Locked rooms get closed doors.
5. `map/cuc_1f/cuc_1f.tscn` is the playable map. It instances the shell and holds the
   hand-placed parts: landmarks, props, lighting, spawn and relay markers. Rebuilding the
   shell never touches this scene.

### Layout (approved in conversation)
- **Attacker spawn:** Lee Lobby (south entrance).
- **Defender spawn:** Kirr Commons / main north entrance.
- **Relay A:** McConomy Auditorium. **Relay B:** Wiegand Gym.
- **Lanes:** the west back corridor to the gym, through McConomy/Connan, and the long east
  hallway (Info Desk → Media Tech → University Store) as "mid".
- **Locked (visible, not enterable):** pool, locker rooms, offices, squash/racquetball
  courts, Entropy+, Fitness Center, loading docks. These can be opened later via the `playable` flag.

### Visual style
- Clean, readable, lightly stylized. Materials and colors match the real building
  (terrazzo/tile floors, light walls, gym hardwood, auditorium seating), using simple
  flat or lightly textured materials.
- Baked lighting (LightmapGI) plus a few lights.
- Landmarks are modeled from Godot primitives/CSG at real proportions.

### Photo reference (user-approved)
- Photos of the real CUC interior guide materials, colors, ceiling heights, lighting,
  furniture and landmark shapes. Sources are public photos found online and any photos the
  team takes on site.
- Photos are **reference only**. They are never used as in-game textures, and they aren't
  committed unless the team took them. Keep a list of the links used in
  `map/cuc_1f/REFERENCE_PHOTOS.md`, noting what each one informed.
- When a photo gives a better estimate of a height or size, record it as a sourced override in `layout.json`.

### Weapons
- `weapons/pistol/pistol_view.tscn` and `weapons/ak/ak_view.tscn`: low-poly models built
  from primitives, facing −Z, at real-world size (pistol about 0.2 m, AK about 0.88 m).
  They fit the README's mount offset.
- The third-person player model is out of scope.

### Materials (builder's call)
- Materials use simple Forward+ PBR (`StandardMaterial3D`): albedo colors and roughness, plus a
  few generated textures (tile grid, wood planks). No external texture packs.

### Verification
- Godot runs the map headless and prints:
  - the marker contract check
  - the room bounding sizes compared with the data
- Screenshots from fixed cameras, such as an overhead plan view overlaid on the PDF and
  eye-level shots in each lane.
- The extraction tool's fit-error report.

## Decisions (answered by the user)
1. **Real scale always wins.** Never change real dimensions for gameplay. If an area
   plays too slowly or feels empty, tighten it only by locking more doors or rooms
   (`playable: false`), and list each lock in `layout.json` with its reason.
2. **Spawns follow the role.** Done in PR #2: `Spawns/Attack` / `Spawns/Defense`, with
   players facing each marker's −Z direction. Attackers always start at Lee Lobby.
3. **Renderer: Forward+.** Done in PR #2. Lighting uses LightmapGI plus SSAO, glow and shadows.

## Builder's calls (made by Claude, open to correction)
- "Accurate" means matching CMU's official 1st-floor map, scaled to the OSM outline.
  The 1 m outline-fit error is a hard check, and 0.5 m on interior walls is a goal,
  since no public source gives true interior positions. If the PDF's shapes are unusable,
  trace the official map by hand into `layout.json`, recording where each value came from.
- Practice-mode targets on custom maps are left to the mechanics developer (flagged in PR #2).
- The map work happens on its own branch and PR, after PR #1 and PR #2 merge.

## Left to the builder
File layout inside `tools/` and `map/`; the JSON schema details; the exact estimated
heights (with stated basis); prop density; material colors; lightmap settings; how
landmarks are built.
