extends SceneTree
## ONE-OFF: creates res://map/cuc_1f/cuc_1f.tscn (the playable map) from layout.json.
## After that the scene is hand-maintained; this script refuses to overwrite it.
## Run: godot --headless --path . -s res://map/cuc_1f/setup_playable.gd

const LAYOUT := "res://map/cuc_1f/layout.json"
const SHELL := "res://map/cuc_1f/cuc_1f_shell.tscn"
const OUT := "res://map/cuc_1f/cuc_1f.tscn"
const LIGHT_SPACING := 8.0
const LIGHT_COLOR := Color(1.0, 0.95, 0.88)   # ~4000 K fluorescent/LED
const STAGE_DEPTH := 4.4                       # CMU: 14.5 ft stage

var layout: Dictionary
var map_root: Node3D


func _initialize() -> void:
	if FileAccess.file_exists(OUT):
		print("INFO setup_playable: %s already exists; it is hand-maintained now. Nothing written." % OUT)
		quit(0)
		return
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	map_root = Node3D.new()
	map_root.name = "CUC1F"
	var shell: Node3D = load(SHELL).instantiate()
	shell.name = "Shell"
	map_root.add_child(shell)
	shell.owner = map_root

	_environment()
	_lights()
	_markers()
	_add(map_root, Node3D.new(), "Landmarks")

	var packed := PackedScene.new()
	var err := packed.pack(map_root)
	if err == OK:
		err = ResourceSaver.save(packed, OUT)
	print("INFO setup_playable: wrote %s err=%d" % [OUT, err])
	map_root.free()
	quit(0 if err == OK else 1)


func _add(parent: Node, node: Node, name: String) -> Node:
	node.name = name
	parent.add_child(node)
	node.owner = map_root
	return node


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6f93c4")
	sky_mat.sky_horizon_color = Color("#c9d6e3")
	sky_mat.ground_horizon_color = Color("#a9a49b")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d8d4cc")
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssil_enabled = true
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	_add(map_root, we, "WorldEnvironment")

	# Sun from the south (Pittsburgh, northern hemisphere), 50° up; north_dir is in layout x/z.
	var north := Vector3(layout.north_dir[0], 0, layout.north_dir[1]).normalized()
	var travel := (north + Vector3.DOWN * tan(deg_to_rad(50.0))).normalized()
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.4
	sun.light_color = Color("#fff4e0")
	sun.shadow_enabled = true
	_add(map_root, sun, "Sun")
	sun.look_at_from_position(Vector3.ZERO, travel, Vector3.UP if absf(travel.y) < 0.99 else Vector3.FORWARD)


func _lights() -> void:
	var group := _add(map_root, Node3D.new(), "Lights")
	var outline := _poly(layout.outline)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in outline:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var count := 0
	var x := lo.x + LIGHT_SPACING * 0.5
	while x < hi.x:
		var z := lo.y + LIGHT_SPACING * 0.5
		while z < hi.y:
			var p := Vector2(x, z)
			var s = _space_at(p)
			if Geometry2D.is_point_in_polygon(p, outline) and (s == null or s.playable):
				var h := float(layout.corridor_ceiling_h) if s == null else float(s.ceiling_h)
				var light := OmniLight3D.new()
				light.position = Vector3(x, h - minf(1.2, h * 0.25), z)
				light.omni_range = maxf(LIGHT_SPACING * 1.4, h * 1.3)
				light.omni_attenuation = 0.8
				light.light_energy = 0.7 if h <= 5.0 else 1.4
				light.light_color = LIGHT_COLOR
				light.shadow_enabled = false
				_add(group, light, "L%03d" % count)
				count += 1
			z += LIGHT_SPACING
		x += LIGHT_SPACING


func _markers() -> void:
	var spawns := _add(map_root, Node3D.new(), "Spawns")
	# Attackers: Lee Lobby, a row facing into the building (-z is toward the plan's top / south).
	var lee := _label("Lee Lobby")
	var attack := _add(spawns, Node3D.new(), "Attack")
	for i in 5:
		var m := Marker3D.new()
		_add(attack, m, "A%d" % (i + 1))
		m.position = Vector3(lee.x - 4.0 + i * 2.0, 0.0, lee.y - 2.5)
		m.rotation.y = 0.0  # faces -z
	# Defenders: Kirr Commons, between the main entrance and the Black Chairs, facing into the map (+z).
	var kirr := _space_center("kirr_commons")
	var defense := _add(spawns, Node3D.new(), "Defense")
	for i in 5:
		var m := Marker3D.new()
		_add(defense, m, "D%d" % (i + 1))
		m.position = Vector3(kirr.x - 4.0 + i * 2.0, 0.0, kirr.y - 6.5)
		m.rotation.y = PI  # faces +z
	var relays := _add(map_root, Node3D.new(), "Relays")
	# Relay A: McConomy stage (the stage is at the auditorium's -z end).
	var mcc := _space_bounds("mcconomy_auditorium")
	var a := Marker3D.new()
	_add(relays, a, "A")
	a.position = Vector3(mcc.get_center().x, 0.0, mcc.position.y + STAGE_DEPTH * 0.5)
	# Relay B: center of Wiegand Gym.
	var gym := _space_bounds("wiegand_gym")
	var b := Marker3D.new()
	_add(relays, b, "B")
	b.position = Vector3(gym.get_center().x, 0.0, gym.get_center().y)


func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(p[0], p[1]))
	return out


func _space_at(p: Vector2):
	for s in layout.spaces:
		if s.enclosed and Geometry2D.is_point_in_polygon(p, _poly(s.polygon)):
			return s
	return null


func _label(text: String) -> Vector2:
	for l in layout.labels:
		if l.text == text:
			return Vector2(l.pos[0], l.pos[1])
	push_error("missing label " + text)
	return Vector2.ZERO


func _space_center(id: String) -> Vector2:
	return _space_bounds(id).get_center()


func _space_bounds(id: String) -> Rect2:
	for s in layout.spaces:
		if s.id == id:
			var poly := _poly(s.polygon)
			var r := Rect2(poly[0], Vector2.ZERO)
			for p in poly:
				r = r.expand(p)
			return r
	push_error("missing space " + id)
	return Rect2()
