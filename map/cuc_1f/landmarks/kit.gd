extends RefCounted
## Small geometry kit for the landmark builders: boxes, prisms and ramps with optional
## collision (always layer 1, mask 0). Visual meshes are merged per material.

const Materials = preload("res://map/cuc_1f/materials.gd")

var root: Node3D
var body: StaticBody3D
var mats: Dictionary
var surfaces: Dictionary = {}


func _init(name: String, materials: Dictionary) -> void:
	root = Node3D.new()
	root.name = name
	mats = materials
	body = StaticBody3D.new()
	body.name = name + "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)


## Axis-aligned (in yaw) box. size = full extents; yaw in radians around Y.
func box(center: Vector3, size: Vector3, finish: String, collide := true, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	var c := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var pts: Array[Vector3] = []
	for v in c:
		pts.append(center + basis * v)
	hexahedron(pts, finish, false)
	if collide:
		var shape := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		shape.shape = b
		shape.transform = Transform3D(basis, center)
		body.add_child(shape)


## Eight corners: bottom 0-3, top 4-7, in matching order around the shape.
func hexahedron(p: Array[Vector3], finish: String, collide := true) -> void:
	var center := Vector3.ZERO
	for v in p:
		center += v
	center /= 8.0
	var faces := [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
	for f in faces:
		var q := [p[f[0]], p[f[1]], p[f[2]], p[f[3]]]
		var fc: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
		var n: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if n.length() < 1e-9:
			n = (q[2] - q[0]).cross(q[3] - q[0])
		n = n.normalized()
		if n.dot(fc - center) < 0:
			n = -n
		tri(q[0], q[1], q[2], n, finish)
		tri(q[0], q[2], q[3], n, finish)
	if collide:
		convex(p)


func convex(points: Array[Vector3]) -> void:
	var shape := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	cv.points = PackedVector3Array(points)
	shape.shape = cv
	body.add_child(shape)


## Flat polygon (in xz) at height y, facing up, visual only.
func flat(poly: PackedVector2Array, y: float, finish: String) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0, idx.size(), 3):
		tri(Vector3(poly[idx[i]].x, y, poly[idx[i]].y), Vector3(poly[idx[i + 1]].x, y, poly[idx[i + 1]].y),
			Vector3(poly[idx[i + 2]].x, y, poly[idx[i + 2]].y), Vector3.UP, finish)


## Thin quad for painted lines: from a to b (xz), width w, at height y.
func line(a: Vector2, b: Vector2, w: float, y: float, finish: String) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * w * 0.5
	flat(PackedVector2Array([a + n, b + n, b - n, a - n]), y, finish)


func arc_line(center: Vector2, r: float, a0: float, a1: float, w: float, y: float, finish: String, steps := 24) -> void:
	for i in steps:
		var t0 := a0 + (a1 - a0) * i / steps
		var t1 := a0 + (a1 - a0) * (i + 1) / steps
		line(center + Vector2(cos(t0), sin(t0)) * r, center + Vector2(cos(t1), sin(t1)) * r, w, y, finish)


## Adds a triangle facing `facing` (Godot front faces are clockwise seen from the front).
func tri(a: Vector3, b: Vector3, c: Vector3, facing: Vector3, finish: String) -> void:
	if (b - a).cross(c - a).dot(facing) > 0:
		var tmp := b
		b = c
		c = tmp
	if not surfaces.has(finish):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[finish] = st
	var s: SurfaceTool = surfaces[finish]
	for v in [a, b, c]:
		s.set_normal(facing)
		s.set_uv(Vector2(v.x + v.y, v.z + v.y))
		s.add_vertex(v)


func add(node: Node3D) -> void:
	root.add_child(node)


## Commits meshes and sets owners; returns the root ready to pack.
func finish() -> Node3D:
	var names := surfaces.keys()
	names.sort()
	for finish_name in names:
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + finish_name
		mi.mesh = surfaces[finish_name].commit()
		mi.material_override = mats[finish_name]
		root.add_child(mi)
	if body.get_child_count() == 0:
		body.free()
	_own(root, root)
	return root


func _own(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)
