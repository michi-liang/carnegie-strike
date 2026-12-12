extends CharacterBody3D

const Arena = preload("res://game/arena.gd")
const EYE := 1.62
const MAGAZINE := [24, 12]
const FIRE_INTERVAL := [0.13, 0.30]
const DAMAGE := [34, 42]
const WEAPON_NAMES := ["ARC-24", "SPUR-12"]

var team := 0
var player_id := 0
var health := 100
var ammo := MAGAZINE[0]
var weapon := 0
var reserve := 72
var cooldown := 0.0
var reload_time := 0.0
var pitch := 0.0
var input_move := Vector2.ZERO
var input_flags := 0
var input_age := 0.0
var accepted_input := 0
var remote_target := Vector3.ZERO
var remote_yaw := 0.0
var remote_pitch := 0.0
var has_snapshot := false
var view: Camera3D
var avatar: Node3D
var held_model: Node3D
var view_flash: OmniLight3D
var shot_audio: AudioStreamPlayer3D
var kick := 0.0
var local_view := false
var spectating: CharacterBody3D
var model_scene: PackedScene
var weapon_models: Array[PackedScene] = []
var avatar_material: StandardMaterial3D
var body_shape: CollisionShape3D

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	body_shape = CollisionShape3D.new()
	body_shape.shape = capsule
	body_shape.position.y = 0.9
	add_child(body_shape)
	shot_audio = AudioStreamPlayer3D.new()
	shot_audio.position.y = EYE
	shot_audio.stream = _shot_sample()
	shot_audio.volume_db = -11.0
	shot_audio.unit_size = 5.0
	shot_audio.max_distance = 55.0
	add_child(shot_audio)

	avatar = Node3D.new()
	add_child(avatar)
	avatar_material = Arena.material(Arena.TEAM_COLORS[team])
	if model_scene:
		avatar.add_child(model_scene.instantiate())
	else:
		_add_box(avatar, Vector3(0, 1.02, 0), Vector3(0.62, 0.79, 0.45), avatar_material)
		_add_box(avatar, Vector3(0, 1.56, 0), Vector3(0.37, 0.35, 0.36), avatar_material)
		_add_box(avatar, Vector3(0, 1.55, -0.2), Vector3(0.31, 0.12, 0.04), Arena.material(Color("#182538")))
		for x in [-0.16, 0.16]:
			_add_box(avatar, Vector3(x, 0.34, 0), Vector3(0.23, 0.62, 0.28), Arena.material(Color("#303b53")))
	if local_view:
		view = Camera3D.new()
		view.position.y = EYE
		view.fov = 78.0
		view.near = 0.027
		add_child(view)
		view.make_current()
		held_model = Node3D.new()
		view.add_child(held_model)
		held_model.position = Vector3(0.29, -0.25, -0.57)
		_build_view_model()
		view_flash = OmniLight3D.new()
		view_flash.position = Vector3(0.28, -0.2, -1.05)
		view_flash.light_color = Color("#ffba70")
		view_flash.omni_range = 3.5
		view_flash.visible = false
		view.add_child(view_flash)
	_update_visibility()

func _build_view_model() -> void:
	for child in held_model.get_children():
		held_model.remove_child(child)
		child.queue_free()
	if weapon_models.size() > weapon and weapon_models[weapon]:
		held_model.add_child(weapon_models[weapon].instantiate())
		return
	var size := 0.46 if weapon == 0 else 0.24
	_add_box(held_model, Vector3.ZERO, Vector3(0.14, 0.12, size), Arena.material(Color("#222c3f")))
	_add_box(held_model, Vector3(0, 0.04, -size * 0.51), Vector3(0.077, 0.076, 0.17), Arena.material(Color("#596780")))
	_add_box(held_model, Vector3(0, 0.073, 0.05), Vector3(0.09, 0.045, 0.12), avatar_material)

func _process(delta: float) -> void:
	if view:
		if is_instance_valid(spectating):
			var target_eye := Vector3(0, EYE + 0.35, 0)
			view.global_position = spectating.global_position + target_eye
			view.global_rotation = Vector3(spectating.pitch, spectating.rotation.y, 0)
		else:
			view.position = Vector3.UP * EYE
			view.rotation = Vector3(pitch, 0, 0)
		kick = move_toward(kick, 0.0, delta * 0.37)
		held_model.position.z = -0.57 + kick
		view_flash.visible = kick > 0.065 and health > 0

func play_shot() -> void:
	if local_view:
		kick = 0.095
	shot_audio.pitch_scale = 1.24 if weapon == 1 else 1.0
	shot_audio.play()

static func _shot_sample() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29471
	var data := PackedByteArray()
	const SAMPLE_RATE := 22050
	const FRAMES := 2425
	data.resize(FRAMES * 2)
	var low := 0.0
	for index in range(FRAMES):
		var seconds := float(index) / SAMPLE_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.16)
		var sound := (noise * exp(-seconds * 85.0) * 0.53
			+ (low * 0.7 + sin(TAU * 96.0 * seconds) * 0.3) * exp(-seconds * 44.0))
		data.encode_s16(index * 2, roundi(clampf(sound, -1.0, 1.0) * 21800.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = data
	return wav

func _add_box(parent: Node3D, center: Vector3, size: Vector3, surface: Material) -> void:
	var visual := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	visual.mesh = box
	visual.material_override = surface
	visual.position = center
	parent.add_child(visual)

func _update_visibility() -> void:
	avatar.visible = not local_view and health > 0
	body_shape.set_deferred("disabled", health <= 0)
	if held_model:
		held_model.visible = health > 0

func equip(slot: int) -> void:
	weapon = slot
	ammo = MAGAZINE[slot]
	reserve = ammo * 3
	reload_time = 0.0
	cooldown = 0.0
	if held_model:
		_build_view_model()

func respawn(at: Vector3, yaw: float = NAN) -> void:
	position = at
	velocity = Vector3.ZERO
	rotation.y = yaw if not is_nan(yaw) else PI * (0.5 if team == 1 else -0.5)
	pitch = 0.0
	health = 100
	equip(weapon)
	input_flags = 0
	input_move = Vector2.ZERO
	_update_visibility()

func apply_health(value: int) -> void:
	if health != value:
		health = value
		_update_visibility()

func simulate(delta: float, active: bool) -> void:
	if health <= 0:
		return
	var wish := Basis(Vector3.UP, rotation.y) * Vector3(input_move.x, 0, input_move.y)
	var speed := 2.45 if input_flags & 2 else 5.65
	if not active:
		wish = Vector3.ZERO
	var acceleration := 38.0 if is_on_floor() else 12.0
	velocity.x = move_toward(velocity.x, wish.x * speed, acceleration * delta)
	velocity.z = move_toward(velocity.z, wish.z * speed, acceleration * delta)
	if is_on_floor():
		if active and input_flags & 1:
			velocity.y = 4.9
	else:
		velocity.y -= 15.0 * delta
	move_and_slide()

func apply_remote(delta: float) -> void:
	position = position.lerp(remote_target, minf(1.0, 18.0 * delta))
	rotation.y = lerp_angle(rotation.y, remote_yaw, minf(1.0, 18.0 * delta))
	pitch = lerpf(pitch, remote_pitch, minf(1.0, 18.0 * delta))

func shoot_ray() -> Dictionary:
	var from := global_position + Vector3.UP * EYE
	var direction := Basis(Vector3.UP, rotation.y) * Vector3(0, sin(pitch), -cos(pitch))
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * 78.0, 3, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query)
