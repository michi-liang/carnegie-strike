extends Node3D

const SITE_RADIUS := 3.4
const TEAM_COLORS := [Color("#ffae71"), Color("#70e1ed")]

var sites: Array[Vector3] = []
var spawns: Array = [[], []]

func _ready() -> void:
	var concrete := Color("#434e60")
	var dark := Color("#252e3e")
	var edge := Color("#63728a")
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("#25344c")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#c8dafd")
	settings.ambient_light_energy = 0.65
	environment.environment = settings
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_color = Color("#fff2da")
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

	_box(Vector3(0, -0.35, 0), Vector3(44, 0.7, 36), dark)
	for x in [-22.0, 22.0]:
		_box(Vector3(x, 1.6, 0), Vector3(0.8, 3.2, 36), concrete)
	for z in [-18.0, 18.0]:
		_box(Vector3(0, 1.6, z), Vector3(44, 3.2, 0.8), concrete)
	for z in [-7.0, 7.0]:
		_box(Vector3(0, 1.55, z), Vector3(8, 3.1, 2), concrete)
		_box(Vector3(0, 3.13, z), Vector3(8.2, 0.12, 2.1), edge, false)
	for side in [-1, 1]:
		var team := int(side > 0)
		var tint: Color = TEAM_COLORS[team]
		_box(Vector3(10 * side, 1.4, 0), Vector3(2.2, 2.8, 10), concrete)
		_box(Vector3(15 * side, 0.75, 9 * side), Vector3(3, 1.5, 3), edge)
		_box(Vector3(7 * side, 0.58, -12 * side), Vector3(2.4, 1.16, 3), edge)
		_box(Vector3(20.7 * side, 0.013, 0), Vector3(0.12, 0.025, 31), tint, false)
		for z in [-5.4, -1.8, 1.8, 5.4, -9.0, 9.0]:
			spawns[team].append(Vector3(18.5 * side, 0.09, z))

	for site in [Vector3(-3.5, 0, -12.5), Vector3(3.5, 0, 12.5)]:
		sites.append(site)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = SITE_RADIUS - 0.07
		torus.outer_radius = SITE_RADIUS
		ring.mesh = torus
		ring.material_override = material(Color("#e6ce88"))
		ring.position = site + Vector3.UP * 0.055
		add_child(ring)
		var label := Label3D.new()
		label.text = "RELAY %s" % ("A" if sites.size() == 1 else "B")
		label.font_size = 48
		label.pixel_size = 0.017
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color("#f5dc9d")
		label.position = site + Vector3.UP * 2.45
		add_child(label)

static func material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.86
	return result

func _box(center: Vector3, size: Vector3, color: Color, solid := true) -> void:
	var container := Node3D.new()
	container.position = center
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = material(color)
	container.add_child(visual)
	if solid:
		var body := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		container.add_child(body)
	add_child(container)
