extends SceneTree
## Generates res://map/cuc_1f/cuc_1f_shell.tscn from layout.json (floors, walls, ceilings, doors).
## Run: godot --headless --path . -s res://map/cuc_1f/build_cuc.gd
## Writes ONLY the shell scene and the material .tres files; cuc_1f.tscn is never touched.

const Materials = preload("res://map/cuc_1f/materials.gd")
const LAYOUT := "res://map/cuc_1f/layout.json"
const OUT := "res://map/cuc_1f/cuc_1f_shell.tscn"
const DOOR_TOP := 2.4            # interior double doors with transom (estimated)
const EXTERIOR_DOOR_TOP := 3.0   # glass entrance doors (estimated)
const DOOR_PANEL := 0.08
const OVERLAY_Y := 0.004

var layout: Dictionary
var mats: Dictionary
var corridor_h: float
var outline: PackedVector2Array
var surfaces: Dictionary = {}   # group -> material name -> SurfaceTool


func _initialize() -> void:
	var out_path := OUT
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.trim_prefix("--out=")
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	corridor_h = float(layout.corridor_ceiling_h)
	outline = _poly(layout.outline)
	mats = Materials.save_all()

	var root := Node3D.new()
	root.name = "CUC1FShell"
	var floors := _group(root, "Floors")
	var walls := _group(root, "Walls")
	var ceilings := _group(root, "Ceilings")
	var doors := _group(root, "Doors")

	_build_floors(floors)
	_build_walls(walls)
	_build_ceilings(ceilings)
	_build_doors(doors)
	for group in [floors, walls, ceilings, doors]:
		_commit_surfaces(group)
	_set_owner(root, root)

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, out_path)
	print("INFO build_cuc: wrote %s (%d walls, %d doors) err=%d" % [out_path, layout.walls.size(), layout.doors.size(), err])
	root.free()
	quit(0 if err == OK else 1)


# ------------------------------------------------------------------ floors

func _build_floors(group: Node3D) -> void:
	var body := _body(group, "FloorBody")
	var faces := PackedVector3Array()
	var pieces: Array = []
	for tri in _triangulate(outline):
		pieces.append(PackedVector2Array(tri))
	var sunken: Array = layout.spaces.filter(func(s): return float(s.floor_y) < -0.01)
	for s in sunken:
		pieces = _subtract(pieces, _poly(s.polygon))
	for piece in pieces:
		for tri in _triangulate(piece):
			var a := _v3(tri[0], 0.0)
			var b := _v3(tri[1], 0.0)
			var c := _v3(tri[2], 0.0)
			_tri(group, "terrazzo", a, b, c, Vector3.UP)
			faces.append_array([a, b, c])
	for s in sunken:
		var y := float(s.floor_y)
		for piece in Geometry2D.intersect_polygons(_poly(s.polygon), outline):
			for tri in _triangulate(piece):
				var a := _v3(tri[0], y)
				var b := _v3(tri[1], y)
				var c := _v3(tri[2], y)
				_tri(group, Materials.for_space(s.id, s.category).floor, a, b, c, Vector3.UP)
				faces.append_array([a, b, c])
	_concave(body, faces)
	# Visual floor finishes for the named public spaces.
	for s in layout.spaces:
		var finish: String = Materials.for_space(s.id, s.category).floor
		if finish == "terrazzo" or not s.playable or float(s.floor_y) < -0.01:
			continue
		for piece in Geometry2D.intersect_polygons(_poly(s.polygon), outline):
			for tri in _triangulate(piece):
				_tri(group, finish, _v3(tri[0], OVERLAY_Y), _v3(tri[1], OVERLAY_Y), _v3(tri[2], OVERLAY_Y), Vector3.UP)


# ------------------------------------------------------------------ walls

func _build_walls(group: Node3D) -> void:
	var body := _body(group, "WallsBody")
	for w in layout.walls:
		var a := Vector2(w.a[0], w.a[1])
		var b := Vector2(w.b[0], w.b[1])
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var along := Vector3(b.x - a.x, 0, b.y - a.y) / length
		var normal := Vector3(-along.z, 0, along.x)
		var t := float(w.thickness)
		var bottom := float(w.get("bottom", 0.0))
		var h := float(w.height) - bottom
		var mid := Vector3((a.x + b.x) * 0.5, bottom + h * 0.5, (a.y + b.y) * 0.5)
		# Each face gets the finish of the space on its side; the two halves meet on the wall line.
		for side: float in [1.0, -1.0]:
			var probe := Vector2(mid.x, mid.z) + Vector2(normal.x, normal.z) * side * 0.6
			var finish := _wall_finish(probe)
			_box(group, finish, mid + normal * side * t * 0.25, along, normal, Vector3(length * 0.5, h * 0.5, t * 0.25))
		_box_shape(body, mid, along, normal, Vector3(length * 0.5, h * 0.5, t * 0.5))


func _wall_finish(p: Vector2) -> String:
	if not Geometry2D.is_point_in_polygon(p, outline):
		return "exterior"
	var s = _space_at(p, false)
	if s == null:
		return "cream_brick"
	return Materials.for_space(s.id, s.category).wall


# ------------------------------------------------------------------ ceilings

func _build_ceilings(group: Node3D) -> void:
	var body := _body(group, "CeilingsBody")
	var faces := PackedVector3Array()
	var tall: Array = []
	for s in layout.spaces:
		if float(s.ceiling_h) > corridor_h + 0.01:
			tall.append(s)
	# Corridor ceiling: outline minus every taller space.
	var pieces: Array = []
	for tri in _triangulate(outline):
		pieces.append(PackedVector2Array(tri))
	for s in tall:
		pieces = _subtract(pieces, _poly(s.polygon))
	for piece in pieces:
		for tri in _triangulate(piece):
			faces.append_array(_ceiling_tri(group, "ceiling_tile", tri, corridor_h))
	# Taller spaces: their own ceiling; open spaces also get a skirt wall up from the corridor ceiling.
	for s in tall:
		var finish: Dictionary = Materials.for_space(s.id, s.category)
		var h := float(s.ceiling_h)
		for piece in Geometry2D.intersect_polygons(_poly(s.polygon), outline):
			for tri in _triangulate(piece):
				faces.append_array(_ceiling_tri(group, finish.ceiling, tri, h))
			if not s.enclosed:
				for i in piece.size():
					var p0: Vector2 = piece[i]
					var p1: Vector2 = piece[(i + 1) % piece.size()]
					var length := p0.distance_to(p1)
					if length < 0.01:
						continue
					var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y) / length
					var normal := Vector3(-along.z, 0, along.x)
					var mid := Vector3((p0.x + p1.x) * 0.5, (corridor_h + h) * 0.5, (p0.y + p1.y) * 0.5)
					var half := Vector3(length * 0.5, (h - corridor_h) * 0.5, 0.1)
					_box(group, finish.wall, mid, along, normal, half)
					_box_shape(body, mid, along, normal, half)
	_concave(body, faces)


func _ceiling_tri(group: Node3D, finish: String, tri: Array, h: float) -> PackedVector3Array:
	var a := _v3(tri[0], h)
	var b := _v3(tri[1], h)
	var c := _v3(tri[2], h)
	_tri(group, finish, a, b, c, Vector3.DOWN)
	return PackedVector3Array([a, b, c])


## Subtract `cut` from each polygon. If `cut` would leave a hole (it lies fully inside a
## triangle), split that triangle into a fan around the cut's center first.
func _subtract(polys: Array, cut: PackedVector2Array) -> Array:
	var out: Array = []
	var center := Vector2.ZERO
	for p in cut:
		center += p
	center /= cut.size()
	for poly in polys:
		var result: Array = Geometry2D.clip_polygons(poly, cut)
		var holes := result.filter(func(q): return Geometry2D.is_polygon_clockwise(q))
		if holes.is_empty():
			out.append_array(result)
		elif poly.size() == 3 and Geometry2D.is_point_in_polygon(center, poly):
			var fan: Array = []
			for i in 3:
				fan.append(PackedVector2Array([poly[i], poly[(i + 1) % 3], center]))
			out.append_array(_subtract(fan, cut))
		else:
			for tri in _triangulate(poly):
				out.append_array(_subtract([PackedVector2Array(tri)], cut))
	return out


# ------------------------------------------------------------------ doors

func _build_doors(group: Node3D) -> void:
	var body := _body(group, "DoorsBody")
	for d in layout.doors:
		var p := Vector2(d.pos[0], d.pos[1])
		var axis := deg_to_rad(float(d.axis_deg))
		var along := Vector3(cos(axis), 0, sin(axis))
		var normal := Vector3(-along.z, 0, along.x)
		var width := float(d.width)
		var top := EXTERIOR_DOOR_TOP if d.exterior else DOOR_TOP
		var thickness := 0.3 if d.exterior else 0.2
		var n2 := Vector2(normal.x, normal.z)
		var floor_lo := minf(_floor_at(p + n2 * 0.6), _floor_at(p - n2 * 0.6))
		if floor_lo < -0.01:
			var sill_mid := Vector3(p.x, floor_lo * 0.5, p.y)
			var sill_half := Vector3(width * 0.5 + 0.01, -floor_lo * 0.5, thickness * 0.5)
			for side: float in [1.0, -1.0]:
				_box(group, _wall_finish(p + n2 * side * 0.6), sill_mid + normal * side * thickness * 0.25, along, normal,
					Vector3(sill_half.x, sill_half.y, thickness * 0.25))
			_box_shape(body, sill_mid, along, normal, sill_half)
		var header_h := maxf(_ceiling_at(p + n2 * 0.6), _ceiling_at(p - n2 * 0.6))
		if not d.exterior:
			header_h = maxf(header_h, corridor_h)
		if header_h > top:
			var mid := Vector3(p.x, (top + header_h) * 0.5, p.y)
			var half := Vector3(width * 0.5 + 0.01, (header_h - top) * 0.5, thickness * 0.5)
			for side: float in [1.0, -1.0]:
				var finish := _wall_finish(p + n2 * side * 0.6)
				_box(group, finish, mid + normal * side * thickness * 0.25, along, normal,
					Vector3(half.x, half.y, thickness * 0.25))
			_box_shape(body, mid, along, normal, half)
		if d.locked:
			var panel_mid := Vector3(p.x, top * 0.5, p.y)
			var panel_half := Vector3(width * 0.5, top * 0.5, DOOR_PANEL * 0.5)
			_box(group, "glass" if d.exterior else "door_wood", panel_mid, along, normal, panel_half)
			_box_shape(body, panel_mid, along, normal, panel_half)


# ------------------------------------------------------------------ space lookups

func _space_at(p: Vector2, enclosed_only: bool):
	for s in layout.spaces:
		if enclosed_only and not s.enclosed:
			continue
		if Geometry2D.is_point_in_polygon(p, _poly(s.polygon)):
			return s
	return null


func _floor_at(p: Vector2) -> float:
	var s = _space_at(p, false)
	return 0.0 if s == null else float(s.floor_y)


func _ceiling_at(p: Vector2) -> float:
	var s = _space_at(p, false)
	return corridor_h if s == null else float(s.ceiling_h)


# ------------------------------------------------------------------ geometry helpers

func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(p[0], p[1]))
	return out


func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


func _triangulate(poly: PackedVector2Array) -> Array:
	var idx := Geometry2D.triangulate_polygon(poly)
	var out: Array = []
	for i in range(0, idx.size(), 3):
		out.append([poly[idx[i]], poly[idx[i + 1]], poly[idx[i + 2]]])
	return out


func _surface(group: Node3D, finish: String) -> SurfaceTool:
	if not surfaces.has(group):
		surfaces[group] = {}
	if not surfaces[group].has(finish):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[group][finish] = st
	return surfaces[group][finish]


## Adds a triangle facing `facing` (Godot front faces are clockwise as seen from the front).
func _tri(group: Node3D, finish: String, a: Vector3, b: Vector3, c: Vector3, facing: Vector3) -> void:
	if (b - a).cross(c - a).dot(facing) > 0:
		var tmp := b
		b = c
		c = tmp
	var st := _surface(group, finish)
	for v in [a, b, c]:
		st.set_normal(facing)
		st.set_uv(Vector2(v.x, v.z))
		st.add_vertex(v)


func _box(group: Node3D, finish: String, center: Vector3, along: Vector3, normal: Vector3, half: Vector3) -> void:
	var axes := [along * half.x, Vector3.UP * half.y, normal * half.z]
	var dirs := [along, Vector3.UP, normal]
	for i in 3:
		for sgn: float in [1.0, -1.0]:
			var face_center: Vector3 = center + axes[i] * sgn
			var u: Vector3 = axes[(i + 1) % 3]
			var v: Vector3 = axes[(i + 2) % 3]
			var facing: Vector3 = dirs[i] * sgn
			var q0 := face_center - u - v
			var q1 := face_center + u - v
			var q2 := face_center + u + v
			var q3 := face_center - u + v
			_tri(group, finish, q0, q1, q2, facing)
			_tri(group, finish, q0, q2, q3, facing)


func _group(root: Node3D, name: String) -> Node3D:
	var n := Node3D.new()
	n.name = name
	root.add_child(n)
	return n


func _body(group: Node3D, name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	body.collision_layer = 1
	body.collision_mask = 0
	group.add_child(body)
	return body


func _box_shape(body: StaticBody3D, center: Vector3, along: Vector3, normal: Vector3, half: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = half * 2.0
	shape.shape = box
	shape.transform = Transform3D(Basis(along, Vector3.UP, normal), center)
	body.add_child(shape)


func _concave(body: StaticBody3D, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)


func _commit_surfaces(group: Node3D) -> void:
	if not surfaces.has(group):
		return
	var names: Array = surfaces[group].keys()
	names.sort()
	for finish in names:
		var st: SurfaceTool = surfaces[group][finish]
		var mi := MeshInstance3D.new()
		mi.name = "Mesh_" + finish
		mi.mesh = st.commit()
		mi.material_override = mats[finish]
		# Ceilings face down, so the sun above would see only back faces; cast from both sides.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		group.add_child(mi)


func _set_owner(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_set_owner(child, owner_node)
