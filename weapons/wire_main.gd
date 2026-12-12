extends SceneTree
## One-off: assigns the CUC map and the two view models to main.tscn's exports
## (match.gd: arena_scene, rifle_view_model, sidearm_view_model). Idempotent.
## Run: godot --headless --path . -s res://weapons/wire_main.gd

func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	main.arena_scene = load("res://map/cuc_1f/cuc_1f.tscn")
	main.rifle_view_model = load("res://weapons/ak/ak_view.tscn")
	main.sidearm_view_model = load("res://weapons/pistol/pistol_view.tscn")
	var packed := PackedScene.new()
	var err := packed.pack(main)
	if err == OK:
		err = ResourceSaver.save(packed, "res://main.tscn")
	print("INFO wire_main: err=%d" % err)
	main.free()
	quit(0 if err == OK else 1)
