shader_type spatial;

// 街心的湿痕沿车辙延伸，霜沿墙边和砖缝留存。纹理固定在世界坐标，分段铺设也能对缝。
uniform sampler2D paving_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D paving_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D paving_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D powder : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 street_z;
uniform vec3 alley_x;
uniform vec3 season = vec3(0.0);
uniform float patch_m = 4.8;
uniform bool has_occlusion = true;
uniform vec3 dye = vec3(1.0);
varying vec2 ground_m;

void vertex() {
	ground_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float nearest(vec3 d) {
	vec3 gap = abs(d);
	return min(min(gap.x, gap.y), gap.z);
}

void fragment() {
	vec2 p = ground_m;
	vec2 uv = vec2(p.x, -p.y) / patch_m;
	vec3 slab = texture(paving_color, uv).rgb;
	vec3 arm = texture(paving_arm, uv).rgb;
	vec2 slope = texture(paving_normal, uv).rg * 2.0 - 1.0;
	vec3 snow = texture(powder, p * 0.14).rgb;
	float grain = texture(powder, p * 0.47 + 0.12).g;
	float width = min(nearest(p.x - alley_x), nearest(p.y - street_z));
	float wheel = 1.0 - smoothstep(0.025, 0.17 + fwidth(width), abs(width - 0.73));
	float verge = smoothstep(0.80, 1.76, width + 0.35 * (grain - 0.44));
	// 这版河卵石 ARM 的红通道是空的。用砖缝的色差和凹凸度估计存雪，不把整条街当成沟槽。
	float ao = has_occlusion ? arm.r : mix(0.77, 1.0, smoothstep(0.045, 0.225, slab.g));
	float pocket = clamp((1.0 - ao) * 1.65 + 0.42 * abs(slope.y), 0.0, 1.0);
	float frost = smoothstep(0.66, 1.18, 0.59 * verge + 0.51 * pocket + 0.76 * grain
		+ 0.21 * snow.r - 0.14 * wheel) * (1.0 - season.x);
	float damp = clamp(season.z * (0.60 + 0.42 * grain) + 0.14 * wheel + 0.23 * pocket, 0.0, 1.0);
	vec3 stone = slab * dye * (0.82 + snow.g * 0.41) * (1.0 - 0.22 * damp);
	ALBEDO = mix(stone, snow * vec3(0.85, 0.89, 0.92), 0.76 * frost);
	vec3 up = VIEW_MATRIX[1].xyz;
	NORMAL = normalize(NORMAL + max(dot(NORMAL, up), 0.0) * (0.74 - 0.4 * frost) *
		(mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, -slope.y)));
	ROUGHNESS = mix(clamp(0.32 + arm.g * 0.56 - damp * 0.38 - wheel * 0.07, 0.24, 0.94), 0.91, frost);
	AO = mix(ao, 1.0, 0.25 + 0.52 * frost);
	SPECULAR = 0.32 + 0.17 * damp;
}
