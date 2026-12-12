extends SceneTree
## Builds the first-person view models from primitives, at real-world size, facing -Z,
## origin at the grip (the player mounts them at the grip point). Generic silhouettes, no markings.
##   weapons/pistol/pistol_view.tscn: compact service pistol, ≈ 0.20 m
##   weapons/ak/ak_view.tscn: AK-pattern rifle, ≈ 0.88 m (wood furniture, curved magazine)
## Run: godot --headless --path . -s res://weapons/build_weapons.gd

const Kit = preload("res://map/cuc_1f/landmarks/kit.gd")
const MAT_DIR := "res://weapons/materials/"

var mats := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))
	for d in [["gun_steel", Color("#2b2d31"), 0.35, 0.7], ["gun_blued", Color("#1b1c20"), 0.3, 0.8],
			["gun_polymer", Color("#1e1f22"), 0.6, 0.0], ["gun_wood", Color("#7a4a26"), 0.5, 0.0],
			["gun_wood_dark", Color("#5c3519"), 0.55, 0.0], ["gun_sight", Color("#d9d9d9"), 0.4, 0.2]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = d[1]
		m.roughness = d[2]
		m.metallic = d[3]
		ResourceSaver.save(m, MAT_DIR + d[0] + ".tres")
		mats[d[0]] = load(MAT_DIR + d[0] + ".tres")
	var ok := _save(_pistol(), "res://weapons/pistol/pistol_view.tscn")
	ok = _save(_ak(), "res://weapons/ak/ak_view.tscn") and ok
	quit(0 if ok else 1)


func _save(node: Node3D, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var packed := PackedScene.new()
	var err := packed.pack(node)
	if err == OK:
		err = ResourceSaver.save(packed, path)
	print("INFO build_weapons: %s err=%d" % [path, err])
	node.free()
	return err == OK


func _muzzle(k, at: Vector3) -> void:
	var m := Marker3D.new()
	m.name = "Muzzle"
	m.position = at
	k.add(m)


func _pistol() -> Node3D:
	var k := Kit.new("PistolView", mats)
	# Slide and barrel: muzzle at z = -0.15, rear of slide at z = +0.05 (0.20 m overall).
	k.box(Vector3(0, 0.030, -0.050), Vector3(0.028, 0.032, 0.200), "gun_blued", false)
	k.box(Vector3(0, 0.047, -0.050), Vector3(0.022, 0.004, 0.190), "gun_steel", false)       # slide top flat
	for i in 6:                                                                              # rear serrations
		k.box(Vector3(0, 0.030, 0.012 + i * 0.006), Vector3(0.029, 0.026, 0.002), "gun_steel", false)
	k.box(Vector3(0, 0.002, -0.065), Vector3(0.026, 0.024, 0.150), "gun_polymer", false)     # frame / dust cover
	k.box(Vector3(0, -0.058, 0.012), Vector3(0.030, 0.105, 0.046), "gun_polymer", false)     # grip
	k.box(Vector3(0, -0.112, 0.014), Vector3(0.032, 0.008, 0.048), "gun_steel", false)       # magazine base
	k.box(Vector3(0, -0.024, -0.050), Vector3(0.008, 0.006, 0.050), "gun_polymer", false)    # trigger guard bottom
	k.box(Vector3(0, -0.012, -0.073), Vector3(0.008, 0.026, 0.006), "gun_polymer", false)    # trigger guard front
	k.box(Vector3(0, -0.012, -0.040), Vector3(0.006, 0.020, 0.006), "gun_steel", false)      # trigger
	k.box(Vector3(0, 0.051, -0.140), Vector3(0.004, 0.006, 0.006), "gun_sight", false)       # front sight
	k.box(Vector3(0, 0.051, 0.040), Vector3(0.020, 0.006, 0.006), "gun_steel", false)        # rear sight
	_muzzle(k, Vector3(0, 0.030, -0.150))
	return k.finish()


func _ak() -> Node3D:
	var k := Kit.new("AKView", mats)
	# Overall: muzzle z = -0.58, buttplate z = +0.30 (0.88 m). Origin at the pistol grip.
	k.box(Vector3(0, 0.020, -0.100), Vector3(0.050, 0.070, 0.380), "gun_steel", false)       # receiver
	k.box(Vector3(0, 0.062, -0.095), Vector3(0.044, 0.016, 0.350), "gun_blued", false)       # dust cover
	k.box(Vector3(0.028, 0.032, -0.150), Vector3(0.020, 0.012, 0.014), "gun_steel", false)   # charging handle
	k.box(Vector3(0.026, 0.012, -0.060), Vector3(0.004, 0.030, 0.100), "gun_steel", false)   # safety lever
	# Wood stock: neck then butt, dropping toward the shoulder.
	k.box(Vector3(0, -0.002, 0.150), Vector3(0.042, 0.060, 0.130), "gun_wood", false)
	k.box(Vector3(0, -0.030, 0.255), Vector3(0.044, 0.120, 0.090), "gun_wood", false)
	k.box(Vector3(0, -0.030, 0.298), Vector3(0.046, 0.124, 0.004), "gun_steel", false)       # buttplate
	# Pistol grip and trigger.
	k.box(Vector3(0, -0.060, 0.010), Vector3(0.032, 0.110, 0.040), "gun_wood_dark", false)
	k.box(Vector3(0, -0.032, -0.045), Vector3(0.008, 0.006, 0.070), "gun_steel", false)      # trigger guard
	k.box(Vector3(0, -0.018, -0.030), Vector3(0.006, 0.022, 0.006), "gun_steel", false)      # trigger
	# Curved 30-round magazine, stepped forward as it drops.
	k.box(Vector3(0, -0.050, -0.110), Vector3(0.030, 0.070, 0.070), "gun_steel", false)
	k.box(Vector3(0, -0.110, -0.128), Vector3(0.030, 0.060, 0.068), "gun_steel", false)
	k.box(Vector3(0, -0.162, -0.152), Vector3(0.030, 0.050, 0.064), "gun_steel", false)
	k.box(Vector3(0, -0.193, -0.168), Vector3(0.032, 0.012, 0.066), "gun_steel", false)
	# Rear sight block, wood handguard (lower) and gas-tube cover (upper), gas block, barrel.
	k.box(Vector3(0, 0.068, -0.285), Vector3(0.030, 0.016, 0.040), "gun_steel", false)
	k.box(Vector3(0, 0.002, -0.370), Vector3(0.048, 0.050, 0.160), "gun_wood", false)
	k.box(Vector3(0, 0.046, -0.370), Vector3(0.034, 0.024, 0.160), "gun_wood", false)
	k.box(Vector3(0, 0.046, -0.470), Vector3(0.024, 0.020, 0.040), "gun_steel", false)       # gas tube
	k.box(Vector3(0, 0.040, -0.500), Vector3(0.030, 0.036, 0.024), "gun_steel", false)       # gas block
	k.box(Vector3(0, 0.015, -0.505), Vector3(0.018, 0.018, 0.150), "gun_blued", false)       # barrel
	k.box(Vector3(0, -0.006, -0.470), Vector3(0.006, 0.008, 0.120), "gun_steel", false)      # cleaning rod
	k.box(Vector3(0, 0.040, -0.550), Vector3(0.022, 0.012, 0.020), "gun_steel", false)       # front sight base
	k.box(Vector3(0, 0.058, -0.552), Vector3(0.004, 0.026, 0.004), "gun_steel", false)       # front sight post
	k.box(Vector3(0, 0.015, -0.570), Vector3(0.024, 0.024, 0.020), "gun_blued", false)       # muzzle device
	_muzzle(k, Vector3(0, 0.015, -0.580))
	return k.finish()
