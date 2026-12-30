shader_type spatial;
render_mode depth_draw_never;
// Deep, dirty water with a slow swell. You see nothing under it.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	float a = texture(noise_tex, w * 0.10 + TIME * 0.012).r;
	float b = texture(noise_tex, w * 0.17 - TIME * 0.016 + 0.4).r;
	// A thin film of dirt, broken up small, and never quite solid
	float film = texture(noise_tex, w * 0.06 + vec2(a, b) * 0.10).r;
	float specks = texture(noise_tex, w * 1.3 + vec2(b, a) * 0.05).r;
	float scum = smoothstep(0.40, 0.75, film) * smoothstep(0.35, 0.80, specks);
	ALBEDO = mix(vec3(0.010, 0.016, 0.016), vec3(0.034, 0.036, 0.028), scum);
	ROUGHNESS = mix(0.05, 0.40, scum);
	SPECULAR = 0.6;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(a - 0.5, 0.0, b - 0.5, 0.0)).xyz * 0.30);
	ALPHA = 0.95;
}
