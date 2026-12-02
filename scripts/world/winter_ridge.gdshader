shader_type spatial;

uniform sampler2D rock_face : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 shaded_scrub : source_color = vec4(0.26, 0.35, 0.35, 1.0);
uniform vec4 limestone : source_color = vec4(0.54, 0.58, 0.58, 1.0);
uniform vec4 frost : source_color = vec4(0.74, 0.79, 0.81, 1.0);
varying vec3 hillside;
varying float slope_up;

void vertex() {
	hillside = VERTEX;
	slope_up = NORMAL.y;
}

void fragment() {
	// 顺着山梁投影实拍岩面。只保留山脚到山脊尺度的岩层明暗，雾中不出现砂砾。
	vec2 strata = vec2(hillside.x * 0.046, hillside.y * 0.085 + hillside.z * 0.032);
	float rock = dot(texture(rock_face, strata).rgb, vec3(0.21, 0.72, 0.07));
	float ledge = smoothstep(0.08, 0.25, rock);
	float cliff = 1.0 - smoothstep(0.42, 0.78, slope_up);
	vec3 face = mix(shaded_scrub.rgb, limestone.rgb, 0.18 + 0.52 * cliff + 0.18 * ledge);
	float settled = COLOR.a * smoothstep(0.28, 0.88, slope_up + 0.28 * (ledge - 0.5));
	ALBEDO = mix(face * (0.90 + 0.18 * ledge), frost.rgb, settled * 0.78);
	ROUGHNESS = 0.94;
	SPECULAR = 0.16;
}
