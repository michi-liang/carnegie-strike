extends SceneTree
## Renders fixed-camera PNGs of a map scene into tools/screenshots/ (git-ignored).
## Windowed, not headless (needs the renderer):
##   godot --path . -s res://tools/screenshots.gd -- res://map/cuc_1f/cuc_1f_shell.tscn [camera ...]

const LAYOUT := "res://map/cuc_1f/layout.json"
const OUT_DIR := "res://tools/screenshots/"
const EYE := 1.62

var layout: Dictionary


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path: String = args[0] if args.size() > 0 else "res://map/cuc_1f/cuc_1f_shell.tscn"
	var only: Array = args.slice(1)
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var gd := FileAccess.open(OUT_DIR + ".gdignore", FileAccess.WRITE)
	gd.close()

	root.size = Vector2i(1600, 900)
	if scene_path == "res://main.tscn":
		await _viewmodels()
		quit(0)
		return
	var scene: Node3D = load(scene_path).instantiate()
	root.add_child(scene)
	if scene.find_children("*", "WorldEnvironment", true, false).is_empty():
		_add_preview_lighting()

	var tag := scene_path.get_file().get_basename()
	for shot in _shots():
		if not only.is_empty() and not only.has(shot.name):
			continue
		var ceilings := scene.get_node_or_null("Ceilings")
		if ceilings == null:
			ceilings = scene.find_child("Ceilings", true, false)
		if ceilings:
			ceilings.visible = shot.name != "overhead"
		var cam := Camera3D.new()
		root.add_child(cam)
		if shot.name == "overhead":
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = shot.size
			cam.far = 400.0
		else:
			cam.fov = 75.0
		cam.look_at_from_position(shot.from, shot.to, Vector3.FORWARD if shot.name == "overhead" else Vector3.UP)
		cam.current = true
		for i in 4:
			await process_frame
		var img := root.get_texture().get_image()
		var path := OUT_DIR + "%s_%s.png" % [tag, shot.name]
		img.save_png(path)
		print("INFO screenshot ", ProjectSettings.globalize_path(path))
		cam.queue_free()
	quit(0)


## First-person shots holding each weapon, in solo practice on the real map.
func _viewmodels() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_practice()
	var player = main.actors.get(1)
	for slot in [0, 1]:
		player.equip(slot)
		for i in 30:
			await process_frame
		var path := OUT_DIR + "viewmodel_%s.png" % ["rifle", "sidearm"][slot]
		root.get_texture().get_image().save_png(path)
		print("INFO screenshot ", ProjectSettings.globalize_path(path))


func _add_preview_lighting() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#30343c")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.9
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 30, 0)
	sun.light_energy = 0.6
	root.add_child(sun)


func _label(text: String) -> Vector3:
	for l in layout.labels:
		if l.text == text:
			return Vector3(l.pos[0], EYE, l.pos[1])
	push_error("label not found: " + text)
	return Vector3(0, EYE, 0)


func _space_center(id: String) -> Vector3:
	for s in layout.spaces:
		if s.id == id:
			var c := Vector2.ZERO
			for p in s.polygon:
				c += Vector2(p[0], p[1])
			c /= s.polygon.size()
			return Vector3(c.x, EYE, c.y)
	push_error("space not found: " + id)
	return Vector3(0, EYE, 0)


## (min x, max x) of a space.
func _extent(id: String) -> Vector2:
	for s in layout.spaces:
		if s.id == id:
			var lo := INF
			var hi := -INF
			for p in s.polygon:
				lo = minf(lo, p[0])
				hi = maxf(hi, p[0])
			return Vector2(lo, hi)
	return Vector2.ZERO


func _shots() -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in layout.outline:
		lo = Vector2(minf(lo.x, p[0]), minf(lo.y, p[1]))
		hi = Vector2(maxf(hi.x, p[0]), maxf(hi.y, p[1]))
	var center := (lo + hi) * 0.5
	var lee := _label("Lee Lobby")
	var kirr := _space_center("kirr_commons")
	var wean := _label("Wean Commons")
	var mcc := _space_center("mcconomy_auditorium")
	var gym := _space_center("wiegand_gym")
	var store := _space_center("university_store")
	var hall_x := (_extent("mcconomy_auditorium").y + _extent("university_store").x) * 0.5
	return [
		{"name": "overhead", "from": Vector3(center.x, 120, center.y), "to": Vector3(center.x, 0, center.y),
			"size": (hi.y - lo.y) * 1.04},
		{"name": "lee_lobby", "from": lee + Vector3(0, 0, -1), "to": lee + Vector3(0, 0, -14)},
		{"name": "lee_glass", "from": lee + Vector3(0, 0, -9), "to": lee + Vector3(0, 2.5, 2)},
		{"name": "east_hall", "from": Vector3(hall_x, EYE, store.z + 8), "to": Vector3(hall_x, EYE, store.z - 20)},
		{"name": "mcconomy", "from": mcc + Vector3(0, 2.0, 9), "to": mcc + Vector3(0, 0, -10)},
		{"name": "gym", "from": gym + Vector3(0, 0, -15), "to": gym + Vector3(0, 0, 10)},
		{"name": "kirr", "from": wean + Vector3(0, 0, 2), "to": kirr + Vector3(0, 2, -6)},
		{"name": "wean", "from": kirr + Vector3(0, 0, 2), "to": wean + Vector3(0, 0, 10)},
	]
