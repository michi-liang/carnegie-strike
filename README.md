# Relayline

Relayline is an original tactical FPS prototype for 2–8 players, built in Godot 4. Two teams alternate attack and defense every three rounds. Attackers win by securing either relay or eliminating the defenders. Defenders win by running out the clock or eliminating the attackers. The first team to win five rounds takes the match.

## Start a match

1. For the Windows build, extract the ZIP and run `Relayline.exe`. To run from source, use [Godot 4.8 Stable](https://godotengine.org/download/archive/4.8-stable/) (Standard), import `project.godot` in the Project Manager, and press **F5**. Everyone should use the same build.
2. Select **Solo practice** to test movement and both weapons against respawning targets.
3. For multiplayer, enter a callsign and select **Host match**. The first round starts when a second player joins.
4. Each friend enters the host PC’s address, uses the same UDP port (default **7000**), and selects **Join match**. On the same Wi-Fi, use the host’s LAN IP. From separate homes, share the host PC through [Tailscale device sharing](https://tailscale.com/docs/features/sharing) and use its Tailscale IP. Keep the game running on the host PC throughout the session.

To rebuild the Windows release, install Godot’s matching export templates and use the included **Windows Desktop** preset. The preset embeds the game in the executable.

## Controls

| Input | Action |
| --- | --- |
| WASD and mouse | Move and look |
| Space and Shift | Jump and walk |
| Left mouse and R | Fire and reload |
| Hold E | Capture a relay while on attack |
| B | Equipment during the loadout phase or solo practice |
| Tab and Escape | Scoreboard and match menu |

Every round starts with a sidearm. Spend 450 credits during loadout to take the rifle. Eliminations and round results award credits. A living defender inside the relay prevents capture.

## Add your models

Open `main.tscn` and assign scenes to the exported fields on the **Relayline** node. Keep imported assets inside the project. A scene can wrap an imported GLB so you can adjust transforms and preserve reimport behavior.

| Field | Scene contract |
| --- | --- |
| **Arena Scene** | A Node3D scene with visible geometry, lighting, and static level collision on physics layer 1. Use meters as units. Add at least four Marker3D children under each of `Spawns/Attack` and `Spawns/Defense`, with marker positions at the players’ feet and clear of walls. Spawns belong to the role, not the team, so when the teams swap sides they also swap spawns. Each player faces the marker’s forward direction (negative Z). The older names `Spawns/Ember` (attack) and `Spawns/Tidal` (defense) still work. Add Marker3D nodes at `Relays/A` and `Relays/B`. In a custom arena the artist supplies the visible relay markings. The capture radius is 3.4 m. |
| **Player Model** | A visual Node3D scene about 1.8 m tall with its origin at ground level and front facing negative Z. The game supplies the collision capsule. |
| **Rifle View Model** and **Sidearm View Model** | Visual Node3D scenes, each facing negative Z. Adjust the preview pose in its own wrapper scene. The game mounts it 0.29 m right, 0.25 m down, and 0.57 m forward of the first-person camera. |

The placeholder visuals load automatically for any field you leave empty. If you add a custom arena, rotate each spawn marker so players start facing into the map. In the placeholder arena, attackers start facing positive X and defenders face negative X.

## Code layout

- `game/match.gd` runs sessions, validates player input, and owns damage, purchases, objectives, and scoring on the host. Clients predict local movement and interpolate remote player positions.
- `game/player.gd` defines the player capsule, movement, jumping, the camera, hit queries, and view models.
- `game/arena.gd` builds the placeholder map.
- `game/interface.gd` builds the main menu, HUD, scoreboard, buy menu, and pause menu. Online rounds continue while the local menu is open.
