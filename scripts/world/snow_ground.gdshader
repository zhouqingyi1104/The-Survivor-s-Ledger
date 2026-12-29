shader_type spatial;

uniform sampler2D snow_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 season = vec3(0.0);
uniform bool market = false;
uniform vec3 street_z;
uniform vec3 alley_x;
uniform vec4 tint : source_color = vec4(1.0);
uniform float patch_metres = 5.5;
varying vec2 ground_m;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ground_m = vec2(world.x, -world.z);
}

// 每个格点选一套扫描裁片和朝向；过边时两侧共享相同格点与权重。
vec2 patch_offset(vec2 cell) {
	vec3 h = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.xx + h.yz) * h.zy);
}

float grass_patch(vec2 pos) {
	vec2 cell = floor(pos);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(pos));
	return mix(
		mix(patch_offset(cell).x, patch_offset(cell + vec2(1, 0)).x, f.x),
		mix(patch_offset(cell + vec2(0, 1)).x, patch_offset(cell + vec2(1, 1)).x, f.x),
		f.y);
}

void fragment() {
	vec2 uv = ground_m / patch_metres;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	vec2 cell = floor(uv);
	vec2 local = fract(uv);
	bool lower = local.x >= local.y;
	vec2 middle = lower ? vec2(1, 0) : vec2(0, 1);
	vec3 weight = vec3(1.0 - max(local.x, local.y), abs(local.x - local.y), min(local.x, local.y));
	weight *= weight;
	weight /= dot(weight, vec3(1.0));

	vec3 snow = vec3(0.0);
	vec2 slope = vec2(0.0);
	vec2 arm = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		vec2 corner = cell + (i == 0 ? vec2(0.0) : (i == 1 ? middle : vec2(1.0)));
		vec2 offset = patch_offset(corner);
		float angle = offset.x * TAU;
		vec2 axis = vec2(cos(angle), sin(angle));
		mat2 turn = mat2(axis, vec2(-axis.y, axis.x));
		vec2 p = turn * uv + offset;
		// 显式导数只含真实屏幕覆盖范围，格点的随机偏移不参与 mip 选择。
		vec2 gx = turn * dx;
		vec2 gy = turn * dy;
		vec3 surface = textureGrad(snow_color, p, gx, gy).rgb;
		// 扫描里的深印被新粉雪填浅，周围细颗粒仍由色图和法线共同呈现。
		float filled = 1.0 - smoothstep(0.20, 0.36, dot(surface, vec3(0.21, 0.72, 0.07)));
		snow += weight[i] * mix(surface, vec3(0.37), filled * 0.55);
		vec2 relief = textureGrad(snow_normal, p, gx, gy).rg * 2.0 - 1.0;
		slope += weight[i] * (transpose(turn) * relief) * (1.0 - 0.42 * filled);
		arm += weight[i] * textureGrad(snow_arm, p, gx, gy).rg;
	}
	ALBEDO = tint.rgb * snow;
	float damp = 0.0;
	if (market || season.x > 0.0) {
		// 融水先走低地。用两种尺度的原有土纹打散雪线，避免整片同时变色。
		vec2 cross_grain = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * ground_m;
		vec3 earth = mix(texture(earth_color, ground_m / 3.2).rgb, texture(earth_color, cross_grain / 4.7).rgb, 0.43);
		float grains = grass_patch(cross_grain / 4.3 + 0.27) * 0.64 + grass_patch(ground_m / 1.8) * 0.36;
		float low = clamp(0.96 * grains + 0.7 * earth.r + 0.28 * arm.g - 0.39, 0.0, 1.0);
		float bare = smoothstep(0.40, 0.66, season.x * 0.67 + 0.40 * low);
		float buds = smoothstep(0.31, 0.76, low * 0.78 + 0.27 * season.y) * season.y;
		// 沿铺面的货道、青云观阶前和桥头的往来会踏去新草。
		if (market) {
			vec3 dx_lane = abs(ground_m.x - alley_x);
			vec3 dz_lane = abs(-ground_m.y - street_z);
			float walk = min(min(dx_lane.x, dx_lane.y), dx_lane.z);
			float cross_road = min(min(dz_lane.x, dz_lane.y), dz_lane.z);
			float track = min(cross_road, walk) + (grains - 0.53) * 1.44 + (earth.r - 0.16) * 0.67;
			float press = (1.0 - smoothstep(1.46, 2.85, track)) * (1.0 - smoothstep(22.0, 31.0, max(abs(ground_m.x), abs(ground_m.y))));
			float wear = smoothstep(0.25, 0.83, (1.0 - grains) * 0.66 + press * 0.47 + 0.22 * earth.g);
			buds *= 1.0 - 0.84 * press;
			bare = max(bare, wear * 0.64);
		}
		vec3 field = mix(earth * vec3(1.18, 1.11, 1.01), vec3(0.155, 0.244, 0.078) * (0.50 + 2.03 * earth.g), buds);
		damp = bare * season.z * (0.35 + 0.65 * low);
		ALBEDO = mix(ALBEDO, field * (1.0 - 0.3 * damp), bare);
	}
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(NORMAL + max(dot(NORMAL, up), 0.0) * 0.48 * (mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, -slope.y)));
	ROUGHNESS = mix(0.73, 0.98, arm.g) - damp * 0.42;
	AO = mix(0.80, 1.0, arm.r);
	SPECULAR = 0.27;
}
