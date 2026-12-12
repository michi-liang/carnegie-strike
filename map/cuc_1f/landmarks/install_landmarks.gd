extends SceneTree
## Idempotent edit of the hand-maintained cuc_1f.tscn: instances any landmark scene missing from
## Landmarks and saves only if something was added. It never moves hand-placed markers unless asked:
##   godot --headless --path . -s res://map/cuc_1f/landmarks/install_landmarks.gd [-- --reposition]
## --reposition (one-off) puts Relay A on McConomy's stage and the defender spawns on the Kirr entrance side.

const MAP := "res://map/cuc_1f/cuc_1f.tscn"
const LAYOUT := "res://map/cuc_1f/layout.json"
const FILES := {"Kirr": "kirr.tscn", "McConomy": "mcconomy.tscn", "Gym": "gym.tscn",
	"InfoDesk": "info_desk.tscn", "Store": "store.tscn", "LeeLobby": "lee_lobby.tscn"}
const STAGE_DEPTH := 4.4
const STAGE_HEIGHT := 0.9


func _initialize() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	var map: Node3D = load(MAP).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	var landmarks := map.get_node("Landmarks")
	var changed := false
	for name in FILES:
		if landmarks.get_node_or_null(name) == null:
			var inst: Node3D = load("res://map/cuc_1f/landmarks/" + FILES[name]).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
			inst.name = name
			landmarks.add_child(inst)
			inst.owner = map
			print("INFO install_landmarks: added ", name)
			changed = true
	if OS.get_cmdline_user_args().has("--reposition"):
		_reposition(map, layout)
		changed = true
	var err := OK
	if changed:
		var packed := PackedScene.new()
		err = packed.pack(map)
		if err == OK:
			err = ResourceSaver.save(packed, MAP)
		print("INFO install_landmarks: saved %s err=%d" % [MAP, err])
	else:
		print("INFO install_landmarks: nothing to do")
	map.free()
	quit(0 if err == OK else 1)


func _reposition(map: Node3D, layout: Dictionary) -> void:
	var mcc := _bounds(layout, "mcconomy_auditorium")
	var floor_y := float(_space(layout, "mcconomy_auditorium").floor_y)
	var relay_a: Marker3D = map.get_node("Relays/A")
	# On the stage, as far back as the 3.4 m capture circle allows.
	relay_a.position = Vector3(mcc.get_center().x, floor_y + STAGE_HEIGHT, mcc.position.y + 3.5)
	var kirr := _bounds(layout, "kirr_commons").get_center()
	var i := 0
	for m: Marker3D in map.get_node("Spawns/Defense").get_children():
		m.position = Vector3(kirr.x - 4.0 + i * 2.0, 0.0, kirr.y - 8.0)
		i += 1


func _space(layout: Dictionary, id: String) -> Dictionary:
	for s in layout.spaces:
		if s.id == id:
			return s
	return {}


func _bounds(layout: Dictionary, id: String) -> Rect2:
	var pts: Array = _space(layout, id).polygon
	var r := Rect2(Vector2(pts[0][0], pts[0][1]), Vector2.ZERO)
	for p in pts:
		r = r.expand(Vector2(p[0], p[1]))
	return r
