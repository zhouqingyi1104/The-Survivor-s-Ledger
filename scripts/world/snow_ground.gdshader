shader_type spatial;

uniform sampler2D snow_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D snow_arm : repeat_enable, filter_linear_mipmap_anisotropic;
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
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(NORMAL + max(dot(NORMAL, up), 0.0) * 0.48 * (mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, -slope.y)));
	ROUGHNESS = mix(0.73, 0.98, arm.g);
	AO = mix(0.80, 1.0, arm.r);
	SPECULAR = 0.27;
}
