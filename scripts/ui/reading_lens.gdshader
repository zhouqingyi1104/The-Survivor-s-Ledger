shader_type canvas_item;
render_mode unshaded;

uniform sampler2D page : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D page_pixels : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 source_origin;
uniform vec2 source_size;
uniform vec2 lens_size;
uniform bool double_size;

void fragment() {
	vec2 edge = min(UV, 1.0 - UV) * lens_size;
	float inset = min(edge.x, edge.y);
	if (inset < 1.0) {
		COLOR = vec4(0.13, 0.15, 0.14, 1.0);
	} else if (inset < 3.0) {
		COLOR = vec4(0.84, 0.75, 0.55, 1.0);
	} else {
		vec2 source_uv = source_origin + UV * source_size;
		vec3 ink = double_size ? textureLod(page_pixels, source_uv, 0.0).rgb : textureLod(page, source_uv, 0.0).rgb;
		COLOR = vec4(ink, 1.0);
	}
}
