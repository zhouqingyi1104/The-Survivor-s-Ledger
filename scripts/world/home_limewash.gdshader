shader_type spatial;

uniform vec4 lime : source_color = vec4(0.80, 0.76, 0.66, 1.0);
uniform sampler2D plaster_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plaster_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plaster_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 surface_m;
varying float height_m;

float patch_value(vec2 cell) {
	vec3 h = fract(cell.xyx * 0.1031);
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float patches(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(patch_value(cell), patch_value(cell + vec2(1, 0)), f.x),
			mix(patch_value(cell + vec2(0, 1)), patch_value(cell + vec2(1)), f.x), f.y);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = MODEL_NORMAL_MATRIX * NORMAL;
	surface_m = abs(n.y) > 0.7 ? world.xz : vec2(world.x + world.z, world.y);
	height_m = world.y;
}

void fragment() {
	vec2 uv = surface_m * 0.72;
	vec3 arm = texture(plaster_arm, uv).rgb;
	float broad = patches(surface_m * 0.85);
	float brush = patches(surface_m * vec2(4.0, 1.6));
	vec3 stucco = texture(plaster_color, uv).rgb;
	float grain = dot(stucco, vec3(0.27, 0.62, 0.11));
	float runoff = patches(surface_m * vec2(8.7, 0.95) + brush * 0.42);
	float waterline = 0.74 + 0.56 * broad + 0.42 * runoff - 0.40 * brush;
	float damp = 1.0 - smoothstep(0.24, waterline, height_m + 0.53 * (grain - 0.6));
	vec3 chalk = lime.rgb * clamp(0.48 + grain * 0.80, 0.61, 1.23) * (0.75 + 0.19 * broad + 0.10 * brush);
	ALBEDO = mix(chalk, chalk * vec3(0.45, 0.49, 0.42), damp * (0.65 + 0.22 * runoff));
	ROUGHNESS = mix(0.78, 0.98, arm.g) - 0.09 * damp;
	AO = mix(0.68, 1.0, arm.r) * (1.0 - damp * 0.13);
	NORMAL_MAP = texture(plaster_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.60;
}
