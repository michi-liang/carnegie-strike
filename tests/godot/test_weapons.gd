extends SceneTree
## Weapon view models (size, facing, muzzle, no collision) and main.tscn wiring
## (CUC map + both view models assigned; solo practice spawns the player on the CUC map).

const Arena = preload("res://game/arena.gd")
const WEAPONS := {
	"res://weapons/pistol/pistol_view.tscn": [0.19, 0.21],
	"res://weapons/ak/ak_view.tscn": [0.86, 0.90],
}

var failures: Array[String] = []


func _initialize() -> void:
	for path in WEAPONS:
		if not ResourceLoader.exists(path):
			failures.append("%s missing" % path)
			continue
		var gun: Node3D = load(path).instantiate()
		root.add_child(gun)
		var box := _aabb(gun)
		var limits: Array = WEAPONS[path]
		_check(box.size.z >= limits[0] and box.size.z <= limits[1], "%s length %.3f m in %s" % [path, box.size.z, limits])
		_check(box.size.z > box.size.x and box.size.z > box.size.y, "%s is long along Z (faces -Z)" % path)
		var muzzle := gun.get_node_or_null("Muzzle") as Marker3D
		_check(muzzle != null and absf(muzzle.position.z - box.position.z) <= 0.02, "%s Muzzle at the -Z tip" % path)
		_check(gun.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s has no collision" % path)
		gun.queue_free()

	var main: Node = load("res://main.tscn").instantiate()
	_check(main.arena_scene != null and main.arena_scene.resource_path == "res://map/cuc_1f/cuc_1f.tscn", "main.tscn uses the CUC map")
	_check(main.rifle_view_model != null and main.rifle_view_model.resource_path == "res://weapons/ak/ak_view.tscn", "rifle view model is the AK")
	_check(main.sidearm_view_model != null and main.sidearm_view_model.resource_path == "res://weapons/pistol/pistol_view.tscn", "sidearm view model is the pistol")
	root.add_child(main)
	await process_frame
	main.start_practice()
	await physics_frame
	_check(not (main.map_root is Arena), "practice loads the CUC map, not the placeholder arena")
	var player: Node3D = main.actors.get(1)
	var on_spawn := false
	if player and main.map_root:
		for group in ["Spawns/Attack", "Spawns/Defense"]:
			var g: Node = main.map_root.get_node_or_null(group)
			if g == null:
				continue
			for m in g.get_children():
				if m.global_position.distance_to(player.global_position) < 0.5:
					on_spawn = true
	_check(on_spawn, "practice player starts on a CUC spawn marker")

	if failures.is_empty():
		print("PASS test_weapons")
		quit(0)
	else:
		for f in failures:
			print("FAIL test_weapons: " + f)
		quit(1)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)


func _aabb(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
