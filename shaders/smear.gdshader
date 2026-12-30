shader_type spatial;
// Something was dragged through here. Lies on a quad, and dries at the edges.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float streaks = texture(noise_tex, vec2(q.x * 0.55 + wpos.x * 0.1, q.y * 0.07 + wpos.z * 0.03)).r;
	float blot = texture(noise_tex, wpos.xz * 0.7 + 0.5).r;
	float edge = 1.0 - smoothstep(0.35, 1.0, abs(q.x) + 0.35 * q.y * q.y);
	float wet = streaks * 0.65 + blot * 0.35 + edge * 0.42;
	if (wet < 0.74) {
		discard;
	}
	float thick = smoothstep(0.74, 0.95, wet);
	ALBEDO = mix(vec3(0.050, 0.014, 0.010), vec3(0.016, 0.005, 0.004), thick);
	ROUGHNESS = mix(0.75, 0.32, thick);
	SPECULAR = 0.4;
}
