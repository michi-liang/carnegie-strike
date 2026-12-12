extends RefCounted
## Materials for the CUC 1st floor, with colors from REFERENCE_PHOTOS.md.
## save_all() writes each one to res://map/cuc_1f/materials/<name>.tres; scenes reference those files.

const DIR := "res://map/cuc_1f/materials/"
const TILE_SHADER := "res://map/cuc_1f/shaders/tile_floor.gdshader"
const BRICK_SHADER := "res://map/cuc_1f/shaders/brick_wall.gdshader"


static func definitions() -> Dictionary:
	return {
		# Floors
		"terrazzo": {"shader": TILE_SHADER, "base_color": Color("#1d1f22"), "grout_color": Color("#2a2c30"),
			"fleck_color": Color("#b9b4aa"), "tile_size": Vector2(1.2, 1.2), "grout_width": 0.006,
			"fleck_density": 0.6, "roughness_value": 0.18},
		"porcelain_tile": {"shader": TILE_SHADER, "base_color": Color("#b9bcbf"), "grout_color": Color("#9a9da0"),
			"tile_size": Vector2(0.6, 1.2), "grout_width": 0.004, "roughness_value": 0.3},
		"maple": {"shader": TILE_SHADER, "base_color": Color("#e2c79c"), "grout_color": Color("#cdb185"),
			"tile_size": Vector2(1.8, 0.057), "grout_width": 0.0015, "plank_variation": 0.06, "roughness_value": 0.12},
		"carpet_gray": {"albedo": Color("#8a8d92"), "roughness": 0.95},
		"carpet_charcoal": {"albedo": Color("#3a3b40"), "roughness": 0.95},
		"carpet_connan": {"albedo": Color("#5b5e66"), "roughness": 0.95},
		"carpet_navy": {"albedo": Color("#1f2a3f"), "roughness": 0.95},
		"store_floor": {"shader": TILE_SHADER, "base_color": Color("#c8c4bc"), "grout_color": Color("#b2aea6"),
			"tile_size": Vector2(0.6, 0.6), "grout_width": 0.004, "roughness_value": 0.35},
		# Walls
		"cream_brick": {"shader": BRICK_SHADER, "brick_color": Color("#e6dcc8"), "mortar_color": Color("#cfc5b1")},
		"white_brick": {"shader": BRICK_SHADER, "brick_color": Color("#f1f1ee"), "mortar_color": Color("#dcdcd8"), "variation": 0.015},
		"plaster_cream": {"albedo": Color("#e9e1d3"), "roughness": 0.8},
		"plaster_white": {"albedo": Color("#f3f3f1"), "roughness": 0.8},
		"exterior": {"albedo": Color("#a89a86"), "roughness": 0.9},
		# Ceilings
		"ceiling_tile": {"shader": TILE_SHADER, "base_color": Color("#dcd9d2"), "grout_color": Color("#b9b6af"),
			"tile_size": Vector2(0.6, 1.2), "grout_width": 0.012, "roughness_value": 0.9},
		"ceiling_black": {"shader": TILE_SHADER, "base_color": Color("#1a1a1a"), "grout_color": Color("#2c2c2c"),
			"tile_size": Vector2(0.6, 0.6), "grout_width": 0.012, "roughness_value": 0.9},
		"ceiling_white": {"albedo": Color("#e8e8e6"), "roughness": 0.85},
		# Landmarks and props
		"black_leather": {"albedo": Color("#141414"), "roughness": 0.35},
		"chrome": {"albedo": Color("#c9ccd0"), "roughness": 0.15, "metallic": 0.9},
		"table_white": {"albedo": Color("#eeeeec"), "roughness": 0.5},
		"carpet_kirr": {"albedo": Color("#8a8d92"), "roughness": 0.95},
		"stair_carpet": {"albedo": Color("#2b2b2e"), "roughness": 0.9},
		"red_banner": {"albedo": Color("#b5121b"), "roughness": 0.7},
		"kiosk_red": {"albedo": Color("#c41e2a"), "roughness": 0.4},
		"skylight": {"albedo": Color("#ffffff"), "emission": Color("#eaf2ff"), "emission_energy": 3.0},
		"seat_shell": {"albedo": Color("#1c1c1e"), "roughness": 0.45},
		"seat_cushion": {"albedo": Color("#5aa5b0"), "roughness": 0.9},
		"stage_wood": {"shader": TILE_SHADER, "base_color": Color("#c99a62"), "grout_color": Color("#b2844f"),
			"tile_size": Vector2(2.4, 0.09), "grout_width": 0.002, "plank_variation": 0.05, "roughness_value": 0.3},
		"acoustic_gray": {"albedo": Color("#4b4e55"), "roughness": 0.95},
		"screen": {"albedo": Color("#f2f2f2"), "emission": Color("#f2f2f2"), "emission_energy": 0.25},
		"steel_white": {"albedo": Color("#e6e7e8"), "roughness": 0.5, "metallic": 0.3},
		"steel_gray": {"albedo": Color("#8c939b"), "roughness": 0.45, "metallic": 0.5},
		"line_red": {"albedo": Color("#c3222c"), "roughness": 0.3},
		"line_white": {"albedo": Color("#f4f4f4"), "roughness": 0.3},
		"backboard": {"albedo": Color(1, 1, 1, 0.45), "roughness": 0.1, "transparent": true},
		"rim_orange": {"albedo": Color("#e0561b"), "roughness": 0.4, "metallic": 0.4},
		"clerestory": {"albedo": Color("#dfe9f3"), "emission": Color("#dfe9f3"), "emission_energy": 1.5},
		"oak": {"albedo": Color("#d6b98c"), "roughness": 0.55},
		"counter_top": {"albedo": Color("#f0efeb"), "roughness": 0.3},
		"shelf_white": {"albedo": Color("#e3e1dc"), "roughness": 0.6},
		"merch_red": {"albedo": Color("#a3171f"), "roughness": 0.8},
		"merch_gray": {"albedo": Color("#6b6e74"), "roughness": 0.8},
		"terracotta_chair": {"albedo": Color("#8a4b3e"), "roughness": 0.6},
		"daylight_glass": {"albedo": Color("#cfe3f2"), "emission": Color("#d8e8f5"), "emission_energy": 2.2},
		"mullion": {"albedo": Color("#f5f5f5"), "roughness": 0.4},
		"perforated_metal": {"albedo": Color("#8c939b"), "roughness": 0.5, "metallic": 0.4},
		"glass_orange": {"albedo": Color("#ff7a1a"), "emission": Color("#ff7a1a"), "emission_energy": 0.8, "roughness": 0.1},
		"glass_yellow": {"albedo": Color("#ffd21f"), "emission": Color("#ffd21f"), "emission_energy": 0.8, "roughness": 0.1},
		"glass_blue": {"albedo": Color("#1f8bff"), "emission": Color("#1f8bff"), "emission_energy": 0.8, "roughness": 0.1},
		"glass_green": {"albedo": Color("#3ccf4e"), "emission": Color("#3ccf4e"), "emission_energy": 0.8, "roughness": 0.1},
		"glass_magenta": {"albedo": Color("#e0338f"), "emission": Color("#e0338f"), "emission_energy": 0.8, "roughness": 0.1},
		# Doors
		"door_wood": {"albedo": Color("#8a6a48"), "roughness": 0.6},
		"door_metal": {"albedo": Color("#8c939b"), "roughness": 0.4, "metallic": 0.6},
		"glass": {"albedo": Color(0.65, 0.78, 0.85, 0.35), "roughness": 0.05, "metallic": 0.1, "transparent": true},
	}


static func path_for(name: String) -> String:
	return DIR + name + ".tres"


static func make(name: String) -> Material:
	var d: Dictionary = definitions()[name]
	if d.has("shader"):
		var m := ShaderMaterial.new()
		m.shader = load(d.shader)
		for key in d:
			if key != "shader":
				m.set_shader_parameter(key, d[key])
		return m
	var s := StandardMaterial3D.new()
	s.albedo_color = d.albedo
	s.roughness = d.get("roughness", 0.8)
	s.metallic = d.get("metallic", 0.0)
	if d.get("transparent", false):
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if d.has("emission"):
		s.emission_enabled = true
		s.emission = d.emission
		s.emission_energy_multiplier = d.get("emission_energy", 1.0)
	return s


## Writes every material to disk and returns name -> loaded resource (so scenes reference the files).
static func save_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var out := {}
	for name in definitions():
		var err := ResourceSaver.save(make(name), path_for(name))
		assert(err == OK, "could not save material %s" % name)
		out[name] = load(path_for(name))
	return out


## Which floor / wall / ceiling material a space uses.
static func for_space(space_id: String, category: String) -> Dictionary:
	match space_id:
		"wiegand_gym":
			return {"floor": "maple", "wall": "white_brick", "ceiling": "ceiling_white"}
		"mcconomy_auditorium":
			return {"floor": "carpet_charcoal", "wall": "plaster_cream", "ceiling": "ceiling_black"}
		"connan_room":
			return {"floor": "carpet_connan", "wall": "plaster_white", "ceiling": "ceiling_tile"}
		"university_store":
			return {"floor": "store_floor", "wall": "plaster_white", "ceiling": "ceiling_tile"}
		"lee_lobby":
			return {"floor": "porcelain_tile", "wall": "plaster_white", "ceiling": "ceiling_white"}
		"kirr_commons":
			return {"floor": "terrazzo", "wall": "cream_brick", "ceiling": "ceiling_white"}
	return {"floor": "terrazzo", "wall": "cream_brick", "ceiling": "ceiling_tile"}
