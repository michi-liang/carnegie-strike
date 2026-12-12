shader_type spatial;
// World-space running-bond brick for axis-aligned walls (the CUC layout frame is
// plan-aligned, so walls run along x or z). Used for the cream glazed brick and
// the gym's painted brick.

uniform vec3 brick_color : source_color = vec3(0.90, 0.86, 0.78);
uniform vec3 mortar_color : source_color = vec3(0.80, 0.77, 0.70);
uniform vec2 brick_size = vec2(0.203, 0.067);
uniform float mortar_width = 0.008;
uniform float variation : hint_range(0.0, 0.2) = 0.04;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.45;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float u = abs(world_normal.x) > abs(world_normal.z) ? world_pos.z : world_pos.x;
	vec2 p = vec2(u, world_pos.y);
	float row = floor(p.y / brick_size.y);
	p.x += mod(row, 2.0) * brick_size.x * 0.5;
	vec2 cell = floor(p / brick_size);
	vec2 local = p - cell * brick_size;
	float edge = min(min(local.x, brick_size.x - local.x), min(local.y, brick_size.y - local.y));
	vec3 color = brick_color * (1.0 + (hash(cell) - 0.5) * 2.0 * variation);
	// Horizontal surfaces (wall tops) get plain brick color.
	float vertical = step(abs(world_normal.y), 0.5);
	float px = length(fwidth(p));
	float aa = max(px, 1e-5);
	float line = 1.0 - smoothstep(mortar_width * 0.5 - aa, mortar_width * 0.5 + aa, edge);
	// Far away, mortar lines blend into an average tone instead of shimmering.
	float fade = 1.0 - smoothstep(mortar_width, mortar_width * 5.0, px);
	vec3 near_color = mix(color, mortar_color, line);
	vec3 far_color = mix(brick_color, mortar_color, 0.15);
	color = mix(brick_color, mix(far_color, near_color, fade), vertical);
	ALBEDO = color;
	ROUGHNESS = roughness_value;
}
