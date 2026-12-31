shader_type spatial;
// Somebody lay here. On a quad: a pool with a ragged edge, dried to a rim, and the
// spatter round it.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float big = texture(noise_tex, wpos.xz * 0.35 + 0.3).r;
	float fine = texture(noise_tex, wpos.xz * 1.7 + 0.1).r;
	float r = length(q * vec2(1.0, 1.25)) + (big - 0.5) * 1.5 + (fine - 0.5) * 0.45;
	float drops = texture(noise_tex, wpos.xz * 3.1).r - 0.30 * length(q);
	bool drop = drops > 0.52 && length(q) < 0.92;
	if (r > 0.52 && !drop) {
		discard;
	}
	float rim = drop ? 0.6 : smoothstep(0.42, 0.51, r);
	float wet = (1.0 - rim) * smoothstep(0.40, 0.62, big * 0.5 + fine * 0.5);
	ALBEDO = mix(vec3(0.020, 0.005, 0.004), vec3(0.036, 0.012, 0.009), rim) * (0.7 + 0.5 * fine);
	ROUGHNESS = mix(0.72, 0.22, wet);
	SPECULAR = 0.4;
}
