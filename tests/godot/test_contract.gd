extends SceneTree
## Checks cuc_1f.tscn against the arena contract (README "Add your models") and the design:
## spawns/relays present and placed in the right rooms, spawns clear, relays on open floor,
## and walkable routes from both spawns to both relays (navmesh). Prints route times.

const MAP := "res://map/cuc_1f/cuc_1f.tscn"
const LAYOUT := "res://map/cuc_1f/layout.json"
const CAPSULE_RADIUS := 0.36
const CAPSULE_HEIGHT := 1.8
const EYE := 1.62
const RUN_SPEED := 5.65
const CAPTURE_RADIUS := 3.4
const MIN_SPAWNS := 4

var failures: Array[String] = []
var layout: Dictionary


func _initialize() -> void:
	if not ResourceLoader.exists(MAP):
		print("FAIL test_contract: %s missing" % MAP)
		quit(1)
		return
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var map: Node3D = load(MAP).instantiate()
	root.add_child(map)
	for i in 3:
		await physics_frame
	var space := root.get_world_3d().direct_space_state

	# --- match.gd's own acceptance check
	var groups := {}
	for side in ["Attack", "Defense"]:
		var markers: Array = []
		var group := map.get_node_or_null("Spawns/" + side)
		if group:
			markers = group.get_children().filter(func(c): return c is Marker3D)
		groups[side] = markers
		_check(markers.size() >= MIN_SPAWNS, "Spawns/%s has >= %d markers (%d)" % [side, MIN_SPAWNS, markers.size()])
	var relay_a := map.get_node_or_null("Relays/A") as Marker3D
	var relay_b := map.get_node_or_null("Relays/B") as Marker3D
	_check(relay_a != null and relay_b != null, "Relays/A and Relays/B are Marker3D")
	if not failures.is_empty():
		_finish()
		return

	# --- spawn placement
	for side in groups:
		for m: Marker3D in groups[side]:
			var p := m.global_position
			var capsule := CapsuleShape3D.new()
			capsule.radius = CAPSULE_RADIUS
			capsule.height = CAPSULE_HEIGHT
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = capsule
			q.transform = Transform3D(Basis(), p + Vector3(0, CAPSULE_HEIGHT * 0.5 + 0.05, 0))
			q.collision_mask = 1
			_check(space.intersect_shape(q, 1).is_empty(), "%s spawn %s is clear of walls/props" % [side, m.name])
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 0.5))
			_check(not down.is_empty() and absf(down.position.y - p.y) <= 0.2, "%s spawn %s stands on floor" % [side, m.name])
			var eye := p + Vector3.UP * EYE
			var forward := -m.global_basis.z
			forward.y = 0
			var ahead := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + forward.normalized() * 3.0))
			_check(ahead.is_empty(), "%s spawn %s faces open space (>= 3 m)" % [side, m.name])

	# --- spawns and relays in the right rooms
	var lee := _label("Lee Lobby")
	var kirr := _label("Kirr Commons")
	for m: Marker3D in groups.Attack:
		_check(_flat(m.global_position).distance_to(lee) <= 8.0, "Attack spawn %s within 8 m of Lee Lobby" % m.name)
	for m: Marker3D in groups.Defense:
		_check(_flat(m.global_position).distance_to(kirr) <= 10.0, "Defense spawn %s within 10 m of Kirr Commons" % m.name)
	_check(Geometry2D.is_point_in_polygon(_flat(relay_a.global_position), _space_poly("mcconomy_auditorium")), "Relay A inside McConomy")
	_check(Geometry2D.is_point_in_polygon(_flat(relay_b.global_position), _space_poly("wiegand_gym")), "Relay B inside Wiegand Gym")
	for relay in [relay_a, relay_b]:
		var c: Vector3 = relay.global_position
		for i in 8:
			var a := TAU * i / 8.0
			var edge := c + Vector3(cos(a), 0, sin(a)) * CAPTURE_RADIUS
			var walk := space.intersect_ray(PhysicsRayQueryParameters3D.create(edge + Vector3.UP * 1.5, edge + Vector3.DOWN * 1.0))
			_check(not walk.is_empty() and walk.normal.y > 0.7, "Relay %s capture circle has walkable floor at %d deg" % [relay.name, i * 45])

	# --- landmarks
	_check_landmarks(map, space, relay_a)

	# --- routes
	await _check_routes(map, groups, {"A": relay_a, "B": relay_b})
	_finish()


func _check_routes(map: Node3D, groups: Dictionary, relays: Dictionary) -> void:
	var navmesh := NavigationMesh.new()
	navmesh.agent_radius = CAPSULE_RADIUS
	navmesh.agent_height = CAPSULE_HEIGHT
	navmesh.agent_max_climb = 0.3
	navmesh.agent_max_slope = 46.0
	navmesh.cell_size = 0.25
	navmesh.cell_height = 0.1
	navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navmesh.geometry_collision_mask = 1
	navmesh.filter_baking_aabb = AABB(Vector3(-80, -4, -100), Vector3(160, 7.5, 200))  # floor level incl. the McConomy bowl, below the 4 m ceilings
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(navmesh, source, map)
	NavigationServer3D.bake_from_source_geometry_data(navmesh, source)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = navmesh
	root.add_child(region)
	var nav_map := root.get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, navmesh.cell_size)
	NavigationServer3D.map_set_cell_height(nav_map, navmesh.cell_height)
	# The navigation server syncs regions asynchronously; wait until the map has polygons.
	var probe: Vector3 = groups.Attack[0].global_position
	for i in 600:
		await physics_frame
		if NavigationServer3D.map_get_closest_point(nav_map, probe) != Vector3.ZERO:
			break
	for side in ["Attack", "Defense"]:
		var start: Vector3 = groups[side][0].global_position
		for relay_name in relays:
			var goal: Vector3 = relays[relay_name].global_position
			var path := NavigationServer3D.map_get_path(nav_map, start, goal, true)
			var length := 0.0
			for i in range(1, path.size()):
				length += path[i - 1].distance_to(path[i])
			var reached := path.size() > 1 and _flat(path[path.size() - 1]).distance_to(_flat(goal)) <= 1.0 \
				and _flat(path[0]).distance_to(_flat(start)) <= 1.0
			var straight := _flat(start).distance_to(_flat(goal))
			print("INFO route %s -> Relay %s: %.1f m (%.1f s at %.2f m/s), straight line %.1f m" % [
				side, relay_name, length, length / RUN_SPEED, RUN_SPEED, straight])
			_check(reached, "%s spawn reaches Relay %s" % [side, relay_name])
			_check(length + 0.5 >= straight, "%s -> %s path is not shorter than the straight line" % [side, relay_name])
	region.queue_free()


func _check_landmarks(map: Node3D, space: PhysicsDirectSpaceState3D, relay_a: Marker3D) -> void:
	var landmarks := map.get_node_or_null("Landmarks")
	_check(landmarks != null, "Landmarks node exists")
	if landmarks == null:
		return
	for name in ["Kirr", "McConomy", "Gym", "InfoDesk", "Store", "LeeLobby"]:
		var lm := landmarks.get_node_or_null(name)
		_check(lm != null, "landmark %s present" % name)
		if lm == null or name == "Gym":  # the real gym floor is open: no cover props
			continue
		var bodies := lm.find_children("*", "CollisionObject3D", true, false)
		_check(not bodies.is_empty(), "landmark %s has colliders" % name)
		for body: CollisionObject3D in bodies:
			_check(body.collision_layer == 1 and body.collision_mask == 0, "%s collider %s on layer 1" % [name, body.name])
	# Relay A sits on McConomy's stage, down in the seating bowl.
	var p := relay_a.global_position
	var stage := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 0.5))
	_check(p.y < -1.5 and not stage.is_empty() and absf(stage.position.y - p.y) <= 0.15, "Relay A stands on the McConomy stage")
	# Kirr's curved stairs are walkable ramps that climb toward the 2nd floor.
	var kirr := _space_poly("kirr_commons")
	var c := Vector2.ZERO
	for q in kirr:
		c += q
	c /= kirr.size()
	for deg in [20.0, 160.0]:
		var at := c + Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * 8.55
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 9.0, at.y), Vector3(at.x, -1.0, at.y)))
		_check(not hit.is_empty() and hit.position.y > 0.5 and hit.position.y < 2.5 and hit.normal.y > 0.85,
			"Kirr stair at %d deg is a walkable ramp (hit %s)" % [deg, hit.get("position")])


func _label(text: String) -> Vector2:
	for l in layout.labels:
		if l.text == text:
			return Vector2(l.pos[0], l.pos[1])
	failures.append("label %s missing from layout" % text)
	return Vector2.ZERO


func _space_poly(id: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	for s in layout.spaces:
		if s.id == id:
			for p in s.polygon:
				out.append(Vector2(p[0], p[1]))
	return out


func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)


func _finish() -> void:
	if failures.is_empty():
		print("PASS test_contract")
		quit(0)
	else:
		for f in failures:
			print("FAIL test_contract: " + f)
		quit(1)
