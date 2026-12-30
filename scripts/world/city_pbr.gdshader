shader_type spatial;
render_mode cull_disabled;

// 店屋、船只与衣饰共用这套表面。纹理和物性是参数，不按材质的开关组合生成程序。
uniform sampler2D pigment : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D gloss_map : hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D lantern : source_color, hint_default_white, filter_linear_mipmap;
uniform sampler2D weave : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 dye : source_color = vec4(1.0);
uniform vec4 light_color : source_color = vec4(0.0);
uniform float light_energy = 0.0;
uniform vec3 repeat_scale = vec3(1.0);
uniform vec3 offset = vec3(0.0);
uniform float sharpness = 1.0;
uniform float depth = 0.0;
uniform float gloss = 0.5;
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float threshold = 0.0;
uniform float lining = 0.0;
uniform float fiber = 0.0;
uniform bool tint_vertices = false;
uniform bool tint_srgb = false;
uniform bool use_arm = false;
uniform bool occlusion = false;
uniform bool glow_mask = false;
uniform bool green_gloss = false;
uniform bool use_gloss = false;
uniform bool double_sided = false;
uniform bool project_world = false;
uniform bool project_local = false;

varying vec3 p;
varying vec3 weight;
varying vec3 cloth_pos;

void vertex() {
	// 手绘梅花、竹叶和石料在插值前还原到线性空间。导入模型的线性染色保持原值。
	if (tint_srgb && !OUTPUT_IS_SRGB) {
		vec3 tint = COLOR.rgb;
		COLOR.rgb = mix(pow((tint + 0.055) / 1.055, vec3(2.4)), tint / 12.92,
			lessThan(tint, vec3(0.04045)));
	}
	UV = UV * repeat_scale.xy + offset.xy;
	weight = vec3(0.0);
	p = vec3(0.0);
	cloth_pos = VERTEX * vec3(lining, -lining, lining);
	if (project_local || project_world || lining > 0.0) {
		vec3 n = abs(project_world ? MODEL_NORMAL_MATRIX * NORMAL : NORMAL);
		vec3 t = normalize(vec3(n.y + n.z, 0.0, -n.x));
		vec3 b = normalize(vec3(0.0, n.x + n.z, -n.y));
		if (project_world) {
			mat3 from_world = inverse(MODEL_NORMAL_MATRIX);
			t = from_world * t;
			b = from_world * b;
		}
		TANGENT = t;
		BINORMAL = b;
		p = project_world ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX;
		p = (p * repeat_scale + offset) * vec3(1.0, -1.0, 1.0);
		vec3 w = pow(n, vec3(sharpness));
		weight = w / max(w.x + w.y + w.z, 0.00001);
	}
}

vec4 scan(sampler2D sheet, vec3 pos) {
	return texture(sheet, pos.xy) * weight.z + texture(sheet, pos.xz) * weight.y
		+ texture(sheet, vec2(-pos.z, pos.y)) * weight.x;
}

void fragment() {
	if (!double_sided && !FRONT_FACING) { discard; }
	bool tiled = project_world || project_local;
	vec4 base = dye * (tiled ? scan(pigment, p) : texture(pigment, UV));
	if (tint_vertices) { base *= COLOR; }
	if (base.a < threshold) { discard; }
	ALBEDO = base.rgb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = gloss;
	if (use_arm) {
		vec3 packed = (tiled ? scan(arm, p) : texture(arm, UV)).rgb;
		if (occlusion) { AO = packed.r; }
		ROUGHNESS = packed.g;
		METALLIC = packed.b;
	} else if (use_gloss) {
		vec2 channels = texture(gloss_map, UV).rg;
		ROUGHNESS *= green_gloss ? channels.g : channels.r;
	}
	if (depth > 0.0) {
		NORMAL_MAP = (tiled ? scan(relief, p) : texture(relief, UV)).rgb;
		NORMAL_MAP_DEPTH = depth;
	}
	if (lining > 0.0) {
		vec4 pattern = scan(weave, cloth_pos);
		ALBEDO *= mix(vec3(1.0), pattern.rgb, pattern.a);
		NORMAL_MAP = mix(NORMAL_MAP, scan(weave_normal, cloth_pos).rgb, pattern.a);
	}
	ANISOTROPY = fiber;
	EMISSION = light_color.rgb * light_energy;
	if (glow_mask) { EMISSION *= texture(lantern, UV).rgb; }
}
