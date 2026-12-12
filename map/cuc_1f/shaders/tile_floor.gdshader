shader_type spatial;
// World-space floor pattern: rectangular tiles/planks with grout lines and optional
// terrazzo flecks. Used for terrazzo, porcelain tile and gym maple.

uniform vec3 base_color : source_color = vec3(0.11, 0.12, 0.13);
uniform vec3 grout_color : source_color = vec3(0.08, 0.08, 0.09);
uniform vec3 fleck_color : source_color = vec3(0.75, 0.73, 0.70);
uniform vec2 tile_size = vec2(0.6, 0.6);
uniform float grout_width = 0.004;
uniform float fleck_density : hint_range(0.0, 1.0) = 0.0;
uniform float plank_variation : hint_range(0.0, 0.3) = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.35;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 cell = floor(p / tile_size);
	// Offset every other row of planks by half a plank.
	if (plank_variation > 0.0) {
		p.x += mod(cell.y, 2.0) * tile_size.x * 0.5;
		cell = floor(p / tile_size);
	}
	vec2 local = p - cell * tile_size;
	float edge = min(min(local.x, tile_size.x - local.x), min(local.y, tile_size.y - local.y));
	vec3 color = base_color * (1.0 + (hash(cell) - 0.5) * 2.0 * plank_variation);
	if (fleck_density > 0.0) {
		float f = hash(floor(p * 90.0));
		color = mix(color, fleck_color, step(1.0 - fleck_density * 0.25, f));
	}
	color = mix(grout_color, color, smoothstep(grout_width * 0.5, grout_width, edge));
	ALBEDO = color;
	ROUGHNESS = roughness_value;
}
