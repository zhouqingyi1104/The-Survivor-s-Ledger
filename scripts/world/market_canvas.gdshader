shader_type spatial;
render_mode cull_disabled;

uniform vec4 canvas : source_color = vec4(0.7, 0.61, 0.46, 1.0);
uniform vec4 selvage : source_color = vec4(0.3, 0.36, 0.35, 1.0);
uniform float span_m = 4.3;
uniform float breadths = 5.0;
uniform sampler2D weave : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool indigo = false;

// 布幅的裁边与经线同向。按像素足迹滤掉小于屏幕分辨率的纱线和车缝。
float band(float distance_m, float half_width, float pixel_m) {
	return 1.0 - smoothstep(max(0.0, half_width - pixel_m), half_width + pixel_m, distance_m);
}

// 蓝印花布按每幅两行小花排版，留出布边和垂边。远景先退去花形，避免白点闪动。
float print_flower(vec2 metres, float panel, float edge, float footprint) {
	vec2 cell = abs(fract(vec2(panel * 2.0, metres.y / 0.43)) - 0.5);
	vec2 axis = vec2(max(cell.x, cell.y), min(cell.x, cell.y));
	float aa = min(0.14, footprint / 0.43);
	float petal = band(length((axis - vec2(0.23, 0.0)) * vec2(1.0, 2.05)), 0.135, aa);
	float core = band(cell.x + cell.y, 0.065, aa);
	float inside = smoothstep(0.39, 0.43, edge) * (1.0 - smoothstep(1.25, 1.29, metres.y));
	return max(petal, core) * inside * (1.0 - smoothstep(0.025, 0.105, footprint));
}

void fragment() {
	vec2 metres = UV;
	float px = max(fwidth(metres.x), 0.0001);
	float py = max(fwidth(metres.y), 0.0001);
	float panel = metres.x * breadths / span_m;
	float seam_d = abs(fract(panel + 0.5) - 0.5) * span_m / breadths;
	float folded = band(seam_d, 0.016, px) * (1.0 - smoothstep(0.016, 0.06, px));
	float hem = band(abs(metres.y - 1.412), 0.018, py);
	float edge = min(metres.x, span_m - metres.x);
	float stripe = band(abs(edge - 0.21), 0.080, px) + band(abs(edge - 0.35), 0.019, px);
	stripe += band(abs(metres.y - 1.486), 0.027, py);
	float tone = 0.90 + 0.10 * fract(floor(panel) * 0.732 + 0.21);
	vec2 threads = metres * vec2(167.0, 138.0);
	vec2 visibility = 1.0 - smoothstep(vec2(0.18), vec2(0.65), fwidth(threads));
	float yarn = dot(cos(threads * TAU) * visibility, vec2(0.012, 0.015));
	vec3 dyed = mix(canvas.rgb * tone, selvage.rgb, clamp(stripe, 0.0, 1.0) * 0.87);
	vec2 threads_uv = metres * 0.76;
	float wash = clamp(1.0 + (texture(weave, threads_uv).r - 0.86) * 1.5, 0.77, 1.18);
	if (indigo) {
		float print_mask = print_flower(metres, panel, edge, max(px, py));
		dyed = mix(dyed, selvage.rgb, print_mask * 0.52);
	}
	ALBEDO = dyed * wash * (1.0 + yarn - 0.15 * folded - 0.10 * hem);
	NORMAL_MAP = texture(weave_normal, threads_uv).rgb;
	NORMAL_MAP_DEPTH = 0.42;
	ROUGHNESS = 0.93;
	SPECULAR = 0.18;
}
