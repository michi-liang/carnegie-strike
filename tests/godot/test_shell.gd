extends SceneTree
## Checks the generated CUC shell against layout.json: groups, collision layers, size,
## solid walls, open/locked doors, and floor height. Run: godot --headless --path . -s res://tests/godot/test_shell.gd

const SHELL := "res://map/cuc_1f/cuc_1f_shell.tscn"
const LAYOUT := "res://map/cuc_1f/layout.json"

var failures: Array[String] = []


func _initialize() -> void:
	if not ResourceLoader.exists(SHELL):
		print("FAIL test_shell: %s missing" % SHELL)
		quit(1)
		return
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var shell: Node3D = load(SHELL).instantiate()
	root.add_child(shell)
	await physics_frame
	await physics_frame
	var space := root.get_world_3d().direct_space_state

	for group in ["Floors", "Walls", "Ceilings", "Doors"]:
		var node := shell.get_node_or_null(group)
		_check(node != null and node.get_child_count() > 0, "group %s exists and is non-empty" % group)

	for body in _collision_objects(shell):
		_check(body.collision_layer == 1 and body.collision_mask == 0, "%s on layer 1 / mask 0" % body.get_path())

	# Size: the walls' extent matches the outline.
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for p in layout.outline:
		min_v = Vector2(minf(min_v.x, p[0]), minf(min_v.y, p[1]))
		max_v = Vector2(maxf(max_v.x, p[0]), maxf(max_v.y, p[1]))
	var aabb := _aabb(shell.get_node("Walls"))
	_check(absf(aabb.position.x - min_v.x) < 0.5 and absf(aabb.end.x - max_v.x) < 0.5
		and absf(aabb.position.z - min_v.y) < 0.5 and absf(aabb.end.z - max_v.y) < 0.5,
		"walls AABB %s matches outline %s..%s" % [aabb, min_v, max_v])

	# Every wall stops a ray crossing its middle at chest height.
	var wall_misses := 0
	for w in layout.walls:
		var a := Vector3(w.a[0], 1.0, w.a[1])
		var b := Vector3(w.b[0], 1.0, w.b[1])
		var mid := (a + b) * 0.5
		var n := Vector3(-(b - a).z, 0, (b - a).x).normalized()
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(mid + n * 0.5, mid - n * 0.5)).is_empty():
			wall_misses += 1
	_check(wall_misses == 0, "all %d walls solid (%d misses)" % [layout.walls.size(), wall_misses])

	# Unlocked doors let a ray through; locked doors don't.
	var open_blocked: Array = []
	var locked_open: Array = []
	for d in layout.doors:
		var p := Vector3(d.pos[0], 1.0, d.pos[1])
		var axis := deg_to_rad(d.axis_deg)
		var along := Vector3(cos(axis), 0, sin(axis))
		var n := Vector3(-along.z, 0, along.x)
		# Cast across the whole opening (center and near both jambs), not only through the center.
		for offset: float in [0.0, -(float(d.width) * 0.5 - 0.15), float(d.width) * 0.5 - 0.15]:
			var q := p + along * offset
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + n * 0.6, q - n * 0.6))
			if d.locked and hit.is_empty() and not locked_open.has(d.id):
				locked_open.append(d.id)
			elif not d.locked and not hit.is_empty() and not open_blocked.has(d.id):
				open_blocked.append(d.id)
	_check(open_blocked.is_empty(), "unlocked doors are open (blocked: %s)" % [open_blocked])
	# Doors into a sunken space keep a solid sill below corridor level.
	var no_sill: Array = []
	var sunken := {}
	for s in layout.spaces:
		if float(s.floor_y) < -0.01:
			sunken[s.id] = true
	for d in layout.doors:
		if d.spaces.any(func(sid): return sunken.has(sid)):
			var p := Vector3(d.pos[0], -1.5, d.pos[1])
			var axis := deg_to_rad(d.axis_deg)
			var n := Vector3(-sin(axis), 0, cos(axis))
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(p + n * 0.6, p - n * 0.6)).is_empty():
				no_sill.append(d.id)
	_check(not sunken.is_empty(), "layout has a sunken space (McConomy)")
	_check(no_sill.is_empty(), "doors into sunken spaces have sills (missing: %s)" % [no_sill])
	_check(locked_open.is_empty(), "locked doors are closed (open: %s)" % [locked_open])

	# Floor at each space centroid.
	var bad_floor: Array = []
	for s in layout.spaces:
		var c := _interior_point(s.polygon)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, 3.0, c.y), Vector3(c.x, -6.0, c.y)))
		if hit.is_empty() or absf(hit.position.y - float(s.floor_y)) > 0.05:
			bad_floor.append(s.id)
	_check(bad_floor.is_empty(), "floor under every space centroid (bad: %s)" % [bad_floor])

	if failures.is_empty():
		print("PASS test_shell")
		quit(0)
	else:
		for f in failures:
			print("FAIL test_shell: " + f)
		quit(1)


## A point guaranteed inside the polygon: the center of its largest triangle.
func _interior_point(points: Array) -> Vector2:
	var poly := PackedVector2Array()
	for p in points:
		poly.append(Vector2(p[0], p[1]))
	var idx := Geometry2D.triangulate_polygon(poly)
	var best := Vector2.ZERO
	var best_area := -1.0
	for i in range(0, idx.size(), 3):
		var a := poly[idx[i]]
		var b := poly[idx[i + 1]]
		var c := poly[idx[i + 2]]
		var area := absf((b - a).cross(c - a))
		if area > best_area:
			best_area = area
			best = (a + b + c) / 3.0
	return best


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)


func _collision_objects(node: Node) -> Array[CollisionObject3D]:
	var out: Array[CollisionObject3D] = []
	if node is CollisionObject3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_collision_objects(child))
	return out


func _aabb(node: Node) -> AABB:
	var box := AABB()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
