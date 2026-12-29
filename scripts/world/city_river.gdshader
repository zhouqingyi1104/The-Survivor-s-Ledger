shader_type spatial;
render_mode specular_schlick_ggx;

varying vec2 bank_pos;
uniform vec3 season = vec3(0.0);
uniform vec3 spans;
uniform sampler2D detail : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float river_z = 5.0;

void vertex() {
	bank_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Fade a wave before its crests occupy less than two screen pixels.
float wave(float phase) {
	return sin(phase) * (1.0 - smoothstep(1.2, 3.14, fwidth(phase)));
}

void fragment() {
	vec2 p = bank_pos;
	float bank = smoothstep(1.55, 3.10, abs(p.y - river_z));
	float current = 0.64 * sin(p.x * 0.39 + p.y * 0.56 - TIME * 0.21)
		+ 0.36 * sin(p.x * 0.20 - p.y * 0.83 + TIME * 0.13);
	float lee = smoothstep(-0.50, 0.68, current);
	float swell = wave(p.x * 1.47 + p.y * 1.06 + 1.75 * current - TIME * 0.79);
	float riffle = wave(p.x * 4.49 - p.y * 2.20 + 2.50 * current - TIME * 1.04);
	float cross = wave(p.x * 0.52 + p.y * 5.58 + 1.12 * swell + TIME * 0.76);
	vec2 tilt = vec2(0.065 * swell + lee * 0.045 * riffle, 0.030 * swell + lee * 0.030 * cross);
	// 桥洞背流处压暗，近岸的反光在短波上断开，避免水面像一条刷过漆的直带。
	vec3 gap = abs(p.x - spans);
	float channel = min(gap.x, min(gap.y, gap.z));
	float shelter = 1.0 - smoothstep(1.22, 2.75, channel + 0.19 * cross);
	vec2 drift = vec2(0.058, 0.018) * TIME;
	vec2 a = texture(detail, vec2(0.18, 0.54) * p + drift).rg * 2.0 - 1.0;
	vec2 b = texture(detail, vec2(0.32, -0.11) * p + vec2(0.047 * current) - drift.yx).gr * 2.0 - 1.0;
	float short_wave = wave(2.7 * p.x + 24.0 * p.y + 4.0 * riffle + 2.23 * swell - 1.68 * TIME);
	tilt = 0.61 * tilt + (a + b) * 0.11 + vec2(0.003, 0.008) * short_wave * lee;
	tilt *= mix(1.0, 0.63, bank) * (1.0 - 0.45 * shelter);
	if (season.z > 0.7) {
		// 雨点在不同的位置与时刻落下，扩散到格边以前收掉。
		vec2 cell = floor(p * 1.23);
		vec2 jitter = fract(cell * vec2(0.7352, 0.3183) + cell.yx * 0.1351);
		vec2 at = fract(p * 1.23) - mix(vec2(0.35), vec2(0.65), jitter);
		float age = fract(TIME * 0.93 + jitter.x * 7.1 + jitter.y * 3.0);
		float wake = length(at) - age * 0.29;
		tilt += at * (1.0 - age) * 1.4 * (1.0 - smoothstep(0.008, 0.055, abs(wake)));
	}
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(tilt.x, 0.0, tilt.y));
	float shade = 1.0 - 0.42 * shelter - 0.25 * bank;
	float ripples = current * 0.42 + 0.2 * riffle + 0.38 * cross;
	float glint = dot(a + b, vec2(0.51, 0.72)) + 0.07 * ripples;
	float crest = smoothstep(0.14, 0.50, glint) * (0.2 + 0.65 * lee)
		* smoothstep(0.03, 0.18, abs(a.x) + abs(b.y));
	float edge = abs(p.y - river_z) + 0.045 * riffle + 0.023 * short_wave;
	float wash = smoothstep(2.71, 2.94, edge) * (0.016 + 0.045 * lee) * (1.0 - shelter);
	vec3 deep = mix(vec3(0.033, 0.093, 0.102), vec3(0.056, 0.115, 0.095), bank);
	ALBEDO = (deep + vec3(0.01, 0.058, 0.023) * season.y) * shade * (1.0 + 0.17 * ripples + 0.34 * b.x);
	ALBEDO += vec3(0.72, 0.84, 0.82) * (wash + crest * 0.065) * shade;
	ROUGHNESS = 0.33 + bank * 0.09 + shelter * 0.08 - lee * 0.045;
	SPECULAR = 0.66;
}
