extends SceneTree
## Generates the landmark scenes (res://map/cuc_1f/landmarks/*.tscn) from layout.json and the
## photo research (REFERENCE_PHOTOS.md). Dimensions are real-world estimates; see the comments.
## Run: godot --headless --path . -s res://map/cuc_1f/landmarks/build_landmarks.gd

const Kit = preload("res://map/cuc_1f/landmarks/kit.gd")
const Materials = preload("res://map/cuc_1f/materials.gd")
const LAYOUT := "res://map/cuc_1f/layout.json"
const DIR := "res://map/cuc_1f/landmarks/"

# McConomy (CMU: 445 stadium seats, 14.5' x 37' stage). Bowl estimates in overrides.json.
const MCC_STAGE_DEPTH := 4.4
const MCC_STAGE_WIDTH := 11.3
const MCC_STAGE_HEIGHT := 0.9
const MCC_PIT_DEPTH := 3.0        # flat front aisle between stage and first row (stage stairs land here)
const MCC_ROWS := 17
const MCC_ROW_PITCH := 0.95
const MCC_SEAT_HEIGHT := 0.85
const MCC_ROW_SEATS := [22, 26, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 21]  # ≈ 445
const SEAT_WIDTH := 0.5

# Kirr Commons (CMU: 42' x 39', 24 Black Chairs; photos: twin curved stairs to a 2nd-floor landing).
const KIRR_STAIR_MID_R := 8.1   # outer edge 9.1 m: 0.4 m inside the rotunda wall so the 4 m corridor ceiling never clips
const KIRR_STAIR_WIDTH := 2.0
const KIRR_TOP := 5.0
const KIRR_STAIR_SWEEP := 80.0   # degrees from the side to the back-center landing
const KIRR_CARPET_R := 6.4

const FILES := {"Kirr": "kirr.tscn", "McConomy": "mcconomy.tscn", "Gym": "gym.tscn",
	"InfoDesk": "info_desk.tscn", "Store": "store.tscn", "LeeLobby": "lee_lobby.tscn"}

var layout: Dictionary
var mats: Dictionary


func _initialize() -> void:
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	mats = Materials.save_all()
	var built := {
		"Kirr": _kirr(), "McConomy": _mcconomy(), "Gym": _gym(),
		"InfoDesk": _info_desk(), "Store": _store(), "LeeLobby": _lee_lobby(),
	}
	var err := OK
	for name in built:
		var node: Node3D = built[name]
		var packed := PackedScene.new()
		err = packed.pack(node)
		if err == OK:
			err = ResourceSaver.save(packed, DIR + FILES[name])
		print("INFO build_landmarks: %s err=%d" % [name, err])
		node.free()
		if err != OK:
			break
	quit(0 if err == OK else 1)


# ------------------------------------------------------------------ McConomy (Relay A)

func _mcconomy() -> Node3D:
	var k := Kit.new("McConomy", mats)
	var r := _bounds("mcconomy_auditorium")
	var floor_y := float(_space("mcconomy_auditorium").floor_y)
	var x0 := r.position.x
	var x1 := r.end.x
	var cx := r.get_center().x
	var z_stage := r.position.y                      # stage wall (-z end)
	var z_front := z_stage + MCC_STAGE_DEPTH          # stage front edge
	var z_rake0 := z_front + MCC_PIT_DEPTH            # first row
	var z_rake1 := z_rake0 + MCC_ROWS * MCC_ROW_PITCH # back of the last row, at corridor level
	var stage_top := floor_y + MCC_STAGE_HEIGHT

	# Stage and its two side steps (ramps for collision; players have no step-up).
	k.box(Vector3(cx, (floor_y + stage_top) * 0.5, (z_stage + z_front) * 0.5),
		Vector3(MCC_STAGE_WIDTH, MCC_STAGE_HEIGHT, MCC_STAGE_DEPTH), "stage_wood")
	for sx: float in [-1.0, 1.0]:
		var x := cx + sx * (MCC_STAGE_WIDTH * 0.5 - 0.7)
		_ramp(k, Vector3(x - 0.6, stage_top, z_front), Vector3(x + 0.6, floor_y, z_front + 2.2), "stage_wood")
	# Screen and acoustic panel on the stage wall.
	k.box(Vector3(cx, stage_top + 2.6, z_stage + 0.06), Vector3(8.0, 3.6, 0.04), "screen", false)
	k.box(Vector3(cx, stage_top + 0.6, z_stage + 0.06), Vector3(10.0, 1.2, 0.05), "acoustic_gray", false)
	k.box(Vector3(cx + 3.5, stage_top + 0.55, z_front - 0.8), Vector3(0.6, 1.1, 0.5), "oak")  # lectern
	# Lighting truss over the stage front with stage spots, and round recessed downlights.
	var ceiling := float(_space("mcconomy_auditorium").ceiling_h)
	k.box(Vector3(cx, ceiling - 1.4, z_front + 0.5), Vector3(MCC_STAGE_WIDTH + 2.0, 0.3, 0.3), "steel_gray", false)
	for sx: float in [-3.5, 0.0, 3.5]:
		var spot := SpotLight3D.new()
		spot.name = "StageSpot%d" % int(sx + 4)
		spot.position = Vector3(cx + sx, ceiling - 1.6, z_front + 0.8)
		spot.rotation_degrees = Vector3(-62, 0, 0)
		spot.spot_range = 14.0
		spot.spot_angle = 28.0
		spot.light_energy = 4.0
		spot.light_color = Color("#ffe9c9")
		spot.shadow_enabled = true
		k.add(spot)
	var dz := z_front + 3.0
	while dz < r.end.y - 2.0:
		for fx: float in [-6.0, -2.0, 2.0, 6.0]:
			_disc(k, Vector3(cx + fx, ceiling - 0.01, dz), 0.18, "skylight")
		dz += 4.0

	# Raked floor: a solid wedge from the pit up to corridor level, full room width.
	var wedge: Array[Vector3] = [
		Vector3(x0, floor_y, z_rake0), Vector3(x1, floor_y, z_rake0), Vector3(x1, floor_y, z_rake1), Vector3(x0, floor_y, z_rake1),
		Vector3(x0, floor_y, z_rake0), Vector3(x1, floor_y, z_rake0), Vector3(x1, 0.0, z_rake1), Vector3(x0, 0.0, z_rake1)]
	k.hexahedron(wedge, "carpet_charcoal")
	# Back platform at corridor level, out to the curved back wall.
	var back := Geometry2D.intersect_polygons(_poly(_space("mcconomy_auditorium").polygon),
		PackedVector2Array([Vector2(x0 - 1, z_rake1), Vector2(x1 + 1, z_rake1), Vector2(x1 + 1, r.end.y + 1), Vector2(x0 - 1, r.end.y + 1)]))
	for piece in back:
		_prism(k, piece, floor_y, 0.0, "carpet_charcoal")

	# Seat rows: solid blocks (cover) on the rake, centered, with side aisles.
	var rise := (0.0 - floor_y) / float(MCC_ROWS)
	for i in MCC_ROWS:
		var width: float = MCC_ROW_SEATS[i] * SEAT_WIDTH
		var z := z_rake0 + (i + 0.55) * MCC_ROW_PITCH
		var y_floor := floor_y + rise * (i + 0.55)
		# One collider for the whole row; visuals: seat base, teal cushion, seat back.
		var block := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, MCC_SEAT_HEIGHT + 0.2, 0.6)
		block.shape = shape
		block.position = Vector3(cx, y_floor + MCC_SEAT_HEIGHT * 0.5 - 0.1, z)
		k.body.add_child(block)
		k.box(Vector3(cx, y_floor + 0.17, z), Vector3(width, 0.54, 0.6), "seat_shell", false)
		k.box(Vector3(cx, y_floor + 0.465, z - 0.05), Vector3(width - 0.1, 0.05, 0.45), "seat_cushion", false)
		k.box(Vector3(cx, y_floor + 0.65, z + 0.25), Vector3(width, 0.42, 0.1), "seat_shell", false)
		for s in MCC_ROW_SEATS[i] + 1:  # armrests between seats
			k.box(Vector3(cx - width * 0.5 + s * SEAT_WIDTH, y_floor + 0.58, z), Vector3(0.05, 0.12, 0.5), "seat_shell", false)

	# East stage door (corridor level) -> landing -> stair down to the bowl along the east wall.
	var door := _door_into("mcconomy_auditorium", x1)
	if door != Vector2.INF:
		var lx0 := x1 - 1.6  # 1.6 m side stair leaves a 1.6 m aisle beside the seats
		k.box(Vector3((lx0 + x1) * 0.5, floor_y * 0.5, door.y), Vector3(x1 - lx0, -floor_y, 2.4), "carpet_charcoal")
		var z_top := door.y + 1.2
		var slope := tan(deg_to_rad(30.0))
		# Meet the rake: floor_y + (z - z_rake0) * rise / pitch  ==  -(z - z_top) * slope
		var k_rake := rise / MCC_ROW_PITCH
		var z_meet := (k_rake * z_rake0 - floor_y + slope * z_top) / (k_rake + slope)
		z_meet = maxf(z_meet, z_top + 1.0)
		var y_meet := -(z_meet - z_top) * slope
		var stair: Array[Vector3] = [
			Vector3(lx0, floor_y, z_top), Vector3(x1, floor_y, z_top), Vector3(x1, floor_y, z_meet), Vector3(lx0, floor_y, z_meet),
			Vector3(lx0, 0.0, z_top), Vector3(x1, 0.0, z_top), Vector3(x1, y_meet, z_meet), Vector3(lx0, y_meet, z_meet)]
		k.hexahedron(stair, "carpet_charcoal")
		k.box(Vector3(lx0 - 0.03, 0.5, door.y), Vector3(0.06, 1.0, 2.4), "steel_gray")  # landing rail
	return k.finish()


func _disc(k, center: Vector3, r: float, finish: String) -> void:
	for i in 12:
		var a0 := TAU * i / 12.0
		var a1 := TAU * (i + 1) / 12.0
		k.tri(center, center + Vector3(cos(a0), 0, sin(a0)) * r, center + Vector3(cos(a1), 0, sin(a1)) * r, Vector3.DOWN, finish)


func _ramp(k, top: Vector3, bottom: Vector3, finish: String) -> void:
	var xa := minf(top.x, bottom.x)
	var xb := maxf(top.x, bottom.x)
	var base := bottom.y
	var pts: Array[Vector3] = [
		Vector3(xa, base, top.z), Vector3(xb, base, top.z), Vector3(xb, base, bottom.z), Vector3(xa, base, bottom.z),
		Vector3(xa, top.y, top.z), Vector3(xb, top.y, top.z), Vector3(xb, bottom.y, bottom.z), Vector3(xa, bottom.y, bottom.z)]
	k.hexahedron(pts, finish)


## Solid extrusion of a polygon between two heights (visual top + concave collision).
func _prism(k, poly: PackedVector2Array, y0: float, y1: float, finish: String) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	var faces := PackedVector3Array()
	for i in range(0, idx.size(), 3):
		var a := Vector3(poly[idx[i]].x, y1, poly[idx[i]].y)
		var b := Vector3(poly[idx[i + 1]].x, y1, poly[idx[i + 1]].y)
		var c := Vector3(poly[idx[i + 2]].x, y1, poly[idx[i + 2]].y)
		k.tri(a, b, c, Vector3.UP, finish)
		faces.append_array([a, b, c])
	for i in poly.size():
		var p0 := poly[i]
		var p1 := poly[(i + 1) % poly.size()]
		var out := Vector2(p1.y - p0.y, p0.x - p1.x).normalized()
		var n := Vector3(out.x, 0, out.y)
		var q0 := Vector3(p0.x, y0, p0.y)
		var q1 := Vector3(p1.x, y0, p1.y)
		var q2 := Vector3(p1.x, y1, p1.y)
		var q3 := Vector3(p0.x, y1, p0.y)
		k.tri(q0, q1, q2, n, finish)
		k.tri(q0, q2, q3, n, finish)
		faces.append_array([q0, q1, q2, q0, q2, q3])
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	k.body.add_child(shape)


# ------------------------------------------------------------------ Kirr Commons (defender spawn)

func _kirr() -> Node3D:
	var k := Kit.new("Kirr", mats)
	var c := _bounds("kirr_commons").get_center()
	var r_in := KIRR_STAIR_MID_R - KIRR_STAIR_WIDTH * 0.5
	var r_out := KIRR_STAIR_MID_R + KIRR_STAIR_WIDTH * 0.5
	# Carpet circle under the Black Chairs.
	var disc := PackedVector2Array()
	for i in 48:
		disc.append(c + Vector2(cos(TAU * i / 48.0), sin(TAU * i / 48.0)) * KIRR_CARPET_R)
	k.flat(disc, 0.005, "carpet_kirr")

	# Twin curved stairs from the sides (0° and 180°) up to the back-center landing (90°, +z).
	var steps := 30
	for side: float in [1.0, -1.0]:
		var start := 0.0 if side > 0 else 180.0
		var sweep := KIRR_STAIR_SWEEP * side
		for i in steps:
			var a0 := deg_to_rad(start + sweep * i / steps)
			var a1 := deg_to_rad(start + sweep * (i + 1) / steps)
			var y := KIRR_TOP * (i + 1) / steps
			_arc_block(k, c, r_in, r_out, a0, a1, y - 0.17, y, "stair_carpet", false)
			# Cream brick side walls under the treads (inner and outer), as in the photos.
			for rr: float in [r_in - 0.01, r_out + 0.01]:
				var p0 := Vector3(c.x + cos(a0) * rr, 0.0, c.y + sin(a0) * rr)
				var p1 := Vector3(c.x + cos(a1) * rr, 0.0, c.y + sin(a1) * rr)
				var out := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5)) * (1.0 if rr > KIRR_STAIR_MID_R else -1.0)
				k.tri(p0, p1, p1 + Vector3.UP * (y - 0.17), out, "cream_brick")
				k.tri(p0, p1 + Vector3.UP * (y - 0.17), p0 + Vector3.UP * (y - 0.17), out, "cream_brick")
		# Collision: smooth helical ramp in 16 pieces (players have no step-up).
		for i in 16:
			var a0 := deg_to_rad(start + sweep * i / 16.0)
			var a1 := deg_to_rad(start + sweep * (i + 1) / 16.0)
			var y0 := KIRR_TOP * i / 16.0
			var y1 := KIRR_TOP * (i + 1) / 16.0
			var pts: Array[Vector3] = []
			for corner in [[r_in, a0, 0.0], [r_out, a0, 0.0], [r_out, a1, 0.0], [r_in, a1, 0.0],
					[r_in, a0, y0], [r_out, a0, y0], [r_out, a1, y1], [r_in, a1, y1]]:
				pts.append(Vector3(c.x + cos(corner[1]) * corner[0], corner[2], c.y + sin(corner[1]) * corner[0]))
			k.convex(pts)
			# Inner handrail with collision so players don't walk off the open side.
			var mid_a := (a0 + a1) * 0.5
			var rail_p := c + Vector2(cos(mid_a), sin(mid_a)) * (r_in + 0.05)
			var seg := (Vector2(cos(a1), sin(a1)) - Vector2(cos(a0), sin(a0))).length() * r_in
			k.box(Vector3(rail_p.x, (y0 + y1) * 0.5 + 0.5, rail_p.y), Vector3(0.06, 1.0, seg + 0.05), "chrome", true,
				-mid_a)
	# Landing at the top, between the two stairs: a slab (bridge) with the back-center doorway
	# open beneath it, as in the photos.
	var la0 := deg_to_rad(KIRR_STAIR_SWEEP)
	var la1 := deg_to_rad(180.0 - KIRR_STAIR_SWEEP)
	_arc_block(k, c, r_in, r_out, la0, la1, KIRR_TOP - 0.4, KIRR_TOP, "stair_carpet", true)
	var lm := (la0 + la1) * 0.5
	var lp := c + Vector2(cos(lm), sin(lm)) * (r_in + 0.05)
	k.box(Vector3(lp.x, KIRR_TOP + 0.5, lp.y), Vector3(0.06, 1.0, (la1 - la0) * r_in), "chrome", true, -lm)

	# Black Chairs: 4 groups of 6 around pairs of white tables (aerial photo).
	for gx: float in [-3.4, 3.4]:
		for gz: float in [-2.9, 2.9]:
			var g := c + Vector2(gx, gz)
			k.box(Vector3(g.x, 0.21, g.y), Vector3(1.5, 0.42, 0.75), "table_white")
			for spot in [[-0.4, -0.95, 0.0], [0.4, -0.95, 0.0], [-0.4, 0.95, PI], [0.4, 0.95, PI],
					[-1.35, 0.0, PI * 0.5], [1.35, 0.0, -PI * 0.5]]:
				_club_chair(k, Vector3(g.x + spot[0], 0.0, g.y + spot[1]), spot[2], "black_leather")
	# Red round kiosk by the west stair foot, and the skylight oculus.
	_cylinder(k, Vector3(c.x - 7.0, 0.8, c.y - 1.6), 0.45, 1.6, "kiosk_red", true)
	var sky := PackedVector2Array()
	for i in 32:
		sky.append(c + Vector2(cos(TAU * i / 32.0), sin(TAU * i / 32.0)) * 3.0)
	for i in 32:
		var a := sky[i]
		var b := sky[(i + 1) % 32]
		k.tri(Vector3(c.x, 14.95, c.y), Vector3(a.x, 14.95, a.y), Vector3(b.x, 14.95, b.y), Vector3.DOWN, "skylight")
	var spot := SpotLight3D.new()
	spot.name = "OculusLight"
	spot.position = Vector3(c.x, 14.5, c.y)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	spot.spot_range = 18.0
	spot.spot_angle = 35.0
	spot.light_energy = 3.0
	spot.light_color = Color("#eef4ff")
	k.add(spot)
	# Red "University Center" banners hanging in the rotunda (no lettering).
	for deg in [205.0, 335.0]:
		var bp := c + Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg))) * 9.3
		k.box(Vector3(bp.x, 9.5, bp.y), Vector3(1.4, 6.0, 0.04), "red_banner", false, -deg_to_rad(deg) + PI * 0.5)
	return k.finish()


func _arc_block(k, c: Vector2, r_in: float, r_out: float, a0: float, a1: float, y0: float, y1: float,
		finish: String, collide: bool) -> void:
	var pts: Array[Vector3] = []
	for corner in [[r_in, a0, y0], [r_out, a0, y0], [r_out, a1, y0], [r_in, a1, y0],
			[r_in, a0, y1], [r_out, a0, y1], [r_out, a1, y1], [r_in, a1, y1]]:
		pts.append(Vector3(c.x + cos(corner[1]) * corner[0], corner[2], c.y + sin(corner[1]) * corner[0]))
	k.hexahedron(pts, finish, collide)


func _club_chair(k, at: Vector3, yaw: float, finish: String) -> void:
	# ≈ 0.9 wide x 0.85 deep x 0.75 tall club chair: seat block + back + arms (one collider).
	var b := Basis(Vector3.UP, yaw)
	k.box(at + b * Vector3(0, 0.22, 0), Vector3(0.9, 0.44, 0.85), finish, true, yaw)
	k.box(at + b * Vector3(0, 0.6, 0.33), Vector3(0.9, 0.32, 0.18), finish, false, yaw)
	for sx: float in [-0.39, 0.39]:
		k.box(at + b * Vector3(sx, 0.52, 0), Vector3(0.12, 0.2, 0.85), finish, false, yaw)


func _cylinder(k, center: Vector3, r: float, h: float, finish: String, collide: bool) -> void:
	var n := 16
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, 0, sin(a1) * r)
		var bot := center + Vector3(0, -h * 0.5, 0)
		var top := center + Vector3(0, h * 0.5, 0)
		var out := ((p0 + p1) * 0.5).normalized()
		k.tri(bot + p0, bot + p1, top + p1, out, finish)
		k.tri(bot + p0, top + p1, top + p0, out, finish)
		k.tri(top, top + p0, top + p1, Vector3.UP, finish)
	if collide:
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = r
		cyl.height = h
		shape.shape = cyl
		shape.position = center
		k.body.add_child(shape)


# ------------------------------------------------------------------ Wiegand Gym (Relay B)

func _gym() -> Node3D:
	var k := Kit.new("Gym", mats)
	var r := _bounds("wiegand_gym")
	var c := r.get_center()
	var h := float(_space("wiegand_gym").ceiling_h)
	var y := 0.008
	# Main court along the gym's long axis (z): NCAA 28.65 x 15.24 m.
	_court(k, c, Vector2(15.24, 28.65), "line_red", y, false)
	# Two cross courts (side baskets), white lines.
	for dz: float in [-r.size.y * 0.25, r.size.y * 0.25]:
		_court(k, c + Vector2(0, dz), Vector2(minf(28.65, r.size.x - 2.0), 15.24), "line_white", y + 0.001, true)
	# Baskets on the end walls (main court) and side walls (cross courts).
	for sz: float in [-1.0, 1.0]:
		_basket(k, Vector3(c.x, 0, c.y + sz * (r.size.y * 0.5 - 0.3)), Vector3(0, 0, -sz))
	for dz: float in [-r.size.y * 0.25, r.size.y * 0.25]:
		for sx: float in [-1.0, 1.0]:
			_basket(k, Vector3(c.x + sx * (r.size.x * 0.5 - 0.3), 0, c.y + dz), Vector3(-sx, 0, 0))
	# White steel roof trusses every 6 m, and the clerestory window band.
	var z := r.position.y + 3.0
	while z < r.end.y:
		k.box(Vector3(c.x, h - 0.6, z), Vector3(r.size.x, 0.12, 0.25), "steel_white", false)
		k.box(Vector3(c.x, h - 1.6, z), Vector3(r.size.x, 0.1, 0.2), "steel_white", false)
		for i in 12:
			var x := r.position.x + r.size.x * (i + 0.5) / 12.0
			k.box(Vector3(x, h - 1.1, z), Vector3(0.08, 1.0, 0.08), "steel_white", false, 0.0)
		z += 6.0
	for sx: float in [-1.0, 1.0]:
		k.box(Vector3(c.x + sx * (r.size.x * 0.5 - 0.12), h - 2.6, c.y), Vector3(0.02, 1.6, r.size.y - 2.0), "clerestory", false)
	return k.finish()


func _court(k, c: Vector2, size: Vector2, finish: String, y: float, along_x: bool) -> void:
	var w := 0.05
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var corners := [c + Vector2(-hx, -hz), c + Vector2(hx, -hz), c + Vector2(hx, hz), c + Vector2(-hx, hz)]
	for i in 4:
		k.line(corners[i], corners[(i + 1) % 4], w, y, finish)
	if along_x:
		k.line(c + Vector2(0, -hz), c + Vector2(0, hz), w, y, finish)
	else:
		k.line(c + Vector2(-hx, 0), c + Vector2(hx, 0), w, y, finish)
	k.arc_line(c, 1.8, 0.0, TAU, w, y, finish, 32)
	# Keys and 3-point arcs at both ends.
	for s: float in [-1.0, 1.0]:
		if along_x:
			var end := c + Vector2(s * hx, 0)
			var key := [end, end + Vector2(-s * 5.8, 0)]
			k.line(key[0] + Vector2(0, -2.45), key[1] + Vector2(0, -2.45), w, y, finish)
			k.line(key[0] + Vector2(0, 2.45), key[1] + Vector2(0, 2.45), w, y, finish)
			k.line(key[1] + Vector2(0, -2.45), key[1] + Vector2(0, 2.45), w, y, finish)
			var hoop := end + Vector2(-s * 1.6, 0)
			var a0 := PI * 0.5 if s > 0 else -PI * 0.5
			k.arc_line(hoop, 6.75, a0, a0 + PI, w, y, finish, 32)
		else:
			var end := c + Vector2(0, s * hz)
			var key := [end, end + Vector2(0, -s * 5.8)]
			k.line(key[0] + Vector2(-2.45, 0), key[1] + Vector2(-2.45, 0), w, y, finish)
			k.line(key[0] + Vector2(2.45, 0), key[1] + Vector2(2.45, 0), w, y, finish)
			k.line(key[1] + Vector2(-2.45, 0), key[1] + Vector2(2.45, 0), w, y, finish)
			var hoop := end + Vector2(0, -s * 1.6)
			var a0 := PI if s > 0 else 0.0
			k.arc_line(hoop, 6.75, a0, a0 + PI, w, y, finish, 32)


func _basket(k, wall: Vector3, facing: Vector3) -> void:
	var yaw := atan2(facing.x, facing.z)
	var board := wall + facing * 1.2 + Vector3(0, 3.45, 0)
	k.box(board, Vector3(1.83, 1.07, 0.04), "backboard", false, yaw)
	k.box(wall + facing * 0.6 + Vector3(0, 3.6, 0), Vector3(0.1, 0.1, 1.2), "steel_white", false, yaw)
	var rim := wall + facing * 1.43 + Vector3(0, 3.05, 0)
	for i in 12:
		var a0 := TAU * i / 12.0
		var a1 := TAU * (i + 1) / 12.0
		var p0 := Vector2(rim.x, rim.z) + Vector2(cos(a0), sin(a0)) * 0.23
		var p1 := Vector2(rim.x, rim.z) + Vector2(cos(a1), sin(a1)) * 0.23
		k.box(Vector3((p0.x + p1.x) * 0.5, rim.y, (p0.y + p1.y) * 0.5), Vector3(0.02, 0.02, p0.distance_to(p1)),
			"rim_orange", false, -(a0 + a1) * 0.5)


# ------------------------------------------------------------------ Information Desk

func _info_desk() -> Node3D:
	var k := Kit.new("InfoDesk", mats)
	var r := _bounds("information_desk")
	# A long counter facing the east hallway (-x side), with short returns at both ends.
	var x := r.position.x + 0.6
	var z0 := r.position.y + 1.2
	var z1 := r.end.y - 1.2
	k.box(Vector3(x, 0.5, (z0 + z1) * 0.5), Vector3(0.6, 1.0, z1 - z0), "oak")
	k.box(Vector3(x - 0.05, 1.03, (z0 + z1) * 0.5), Vector3(0.75, 0.06, z1 - z0), "counter_top", false)
	for z: float in [z0, z1]:
		k.box(Vector3(x + 0.9, 0.5, z), Vector3(1.8, 1.0, 0.6), "oak")
	return k.finish()


# ------------------------------------------------------------------ University Store

func _store() -> Node3D:
	var k := Kit.new("Store", mats)
	var r := _bounds("university_store")
	var doors := _doors_of("university_store")
	# Three runs of 1.65 m gondola shelving along the store's length, with cross aisles.
	var rows := [r.position.x + 3.4, r.position.x + 6.4, r.position.x + 9.4]
	var segments := [[r.position.y + 9.0, r.position.y + 18.0], [r.position.y + 20.5, r.position.y + 29.5],
		[r.position.y + 32.0, r.end.y - 4.0]]
	for x in rows:
		for seg in segments:
			if seg[1] - seg[0] < 2.0:
				continue
			var center := Vector3(x, 0.825, (seg[0] + seg[1]) * 0.5)
			if _blocks_door(Vector2(center.x, center.z), Vector2(0.9, seg[1] - seg[0]), doors):
				continue
			k.box(center, Vector3(0.6, 1.65, seg[1] - seg[0]), "shelf_white")
			for i in int((seg[1] - seg[0]) / 1.2):
				var mz: float = seg[0] + 0.6 + i * 1.2
				k.box(Vector3(x - 0.31, 1.0, mz), Vector3(0.02, 0.5, 0.9), "merch_red" if i % 2 == 0 else "merch_gray", false)
				k.box(Vector3(x + 0.31, 1.0, mz), Vector3(0.02, 0.5, 0.9), "merch_gray" if i % 2 == 0 else "merch_red", false)
	# Checkout counter near the main (hallway) entrance.
	var main_door: Vector2 = doors[0] if not doors.is_empty() else Vector2(r.position.x, r.position.y + 6)
	k.box(Vector3(r.position.x + 2.6, 0.5, main_door.y - 3.0), Vector3(0.7, 1.0, 3.0), "oak")
	return k.finish()


func _blocks_door(center: Vector2, half_size: Vector2, doors: Array) -> bool:
	for d: Vector2 in doors:
		if absf(d.x - center.x) < half_size.x + 1.5 and absf(d.y - center.y) < half_size.y * 0.5 + 1.5:
			return true
	return false


# ------------------------------------------------------------------ Lee Lobby (attacker spawn)

func _lee_lobby() -> Node3D:
	var k := Kit.new("LeeLobby", mats)
	var studio := _bounds("studio_theater")
	var z_north := studio.end.y + 0.2            # lobby starts below the Studio Theater wall
	var z_glass := _outline_max_z_between(studio.position.x + 2.0, studio.end.x - 2.0) - 0.17
	var x0 := studio.position.x
	var x1 := studio.end.x
	var cx := (x0 + x1) * 0.5
	# Navy carpet.
	k.flat(PackedVector2Array([Vector2(x0 + 2, z_north + 1.5), Vector2(x1 - 2, z_north + 1.5),
		Vector2(x1 - 2, z_glass - 1.0), Vector2(x0 + 2, z_glass - 1.0)]), 0.005, "carpet_navy")
	# Terracotta club chairs and oak cube tables in two clusters (west and east of the spawn row).
	for gx: float in [x0 + 3.2, x1 - 3.2]:
		var gz := z_north + 3.6
		k.box(Vector3(gx, 0.22, gz), Vector3(0.6, 0.44, 0.6), "oak")
		for spot in [[-1.0, -0.6, PI * 0.5], [-1.0, 0.6, PI * 0.5], [1.0, -0.6, -PI * 0.5], [1.0, 0.6, -PI * 0.5]]:
			_club_chair(k, Vector3(gx + spot[0], 0.0, gz + spot[1]), spot[2], "terracotta_chair")
	# Glass curtain wall facing Forbes: daylight panels with white mullions (visual only).
	k.box(Vector3(cx, 4.8, z_glass), Vector3(x1 - x0 - 3.0, 9.2, 0.02), "daylight_glass", false)
	var x := x0 + 1.5
	while x <= x1 - 1.5:
		k.box(Vector3(x, 4.8, z_glass - 0.06), Vector3(0.08, 9.2, 0.1), "mullion", false)
		x += 1.5
	# Mezzanine balcony with a perforated-metal face along the Studio Theater side (above head height).
	k.box(Vector3(cx, 5.0, z_north + 1.3), Vector3(x1 - x0, 0.35, 2.6), "plaster_white", false)
	k.box(Vector3(cx, 5.65, z_north + 2.6), Vector3(x1 - x0, 0.95, 0.05), "perforated_metal", false)
	# Chihuly-style blown-glass chandelier: a cluster of colored glass forms, hung from the mezzanine.
	var colors := ["glass_orange", "glass_yellow", "glass_blue", "glass_green", "glass_magenta"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1996  # deterministic
	var hang := Vector3(cx, 7.2, z_north + 5.0)
	for i in 70:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1.4, 0.6), rng.randf_range(-1, 1)).normalized()
		var p := hang + dir * rng.randf_range(0.2, 1.3)
		k.box(p, Vector3(0.08, 0.08, rng.randf_range(0.35, 0.8)), colors[i % colors.size()], false,
			rng.randf_range(0, TAU))
	return k.finish()


func _outline_max_z_between(xa: float, xb: float) -> float:
	var best := -INF
	for p in layout.outline:
		if p[0] >= xa and p[0] <= xb:
			best = maxf(best, p[1])
	return best


# ------------------------------------------------------------------ layout helpers

func _space(id: String) -> Dictionary:
	for s in layout.spaces:
		if s.id == id:
			return s
	push_error("missing space " + id)
	return {}


func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(p[0], p[1]))
	return out


func _bounds(id: String) -> Rect2:
	var poly := _poly(_space(id).polygon)
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


func _doors_of(id: String) -> Array:
	var out: Array = []
	for d in layout.doors:
		if d.spaces.has(id) and not d.locked:
			out.append(Vector2(d.pos[0], d.pos[1]))
	return out


## The unlocked door of a space that lies on the wall at x = wall_x (within 1 m).
func _door_into(id: String, wall_x: float) -> Vector2:
	for d: Vector2 in _doors_of(id):
		if absf(d.x - wall_x) < 1.0:
			return d
	return Vector2.INF
