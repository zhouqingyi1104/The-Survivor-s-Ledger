shader_type spatial;

// UV 沿着木纹截取原木，UV2 始终沿一块实板。远处亚像素的端缝与刨边逐渐合成一片。
uniform sampler2D wood_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_arm : repeat_enable, filter_linear_mipmap_anisotropic;

void fragment() {
	vec3 wood = texture(wood_color, UV).rgb;
	vec3 arm = texture(wood_arm, UV).rgb;
	vec2 local_m = UV2 * vec2(2.32, 0.30);
	vec2 to_edge = min(local_m, vec2(2.32, 0.30) - local_m);
	vec2 pix = max(fwidth(local_m), vec2(0.0001));
	vec2 bevel = (1.0 - smoothstep(vec2(0.003), vec2(0.013) + pix * 0.5, to_edge))
		* min(vec2(1.0), 0.018 / pix);
	float seam = max(bevel.x, bevel.y);
	float wear = smoothstep(0.042, 0.19, wood.r);
	vec3 oiled = wood * mix(vec3(2.35, 1.83, 1.51), vec3(1.93, 1.72, 1.55), wear);
	ALBEDO = oiled * COLOR.rgb * (1.0 - 0.29 * seam);
	vec3 normal_tex = texture(wood_normal, UV).rgb;
	normal_tex.xy += 0.18 * bevel * sign(UV2 - 0.5);
	NORMAL_MAP = normal_tex;
	NORMAL_MAP_DEPTH = 0.46;
	ROUGHNESS = clamp(0.21 + arm.g * 0.57 + seam * 0.15 + wear * 0.08, 0.40, 0.94);
	AO = mix(0.51, 1.0, arm.r) * (1.0 - 0.20 * seam);
	SPECULAR = 0.34;
}
