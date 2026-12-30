shader_type spatial;
// Wind-packed snow under moonlight. There is no ambient light in the game, so
// the glow of the sky is added here, and distance fades into it.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float drift = texture(noise_tex, p * vec2(0.035, 0.06)).r;
	float ripple = texture(noise_tex, p * vec2(0.10, 0.24) + drift * 0.4).r;
	float fine = texture(noise_tex, p * 1.7).r;
	vec3 col = vec3(0.74, 0.81, 0.92) * mix(0.82, 1.08, drift);
	float far = 1.0 - exp(-length(VERTEX) * 0.011);
	ALBEDO = col * (1.0 - far);
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	vec2 grain = floor(p * 70.0);
	float glint = step(0.9975, fract(sin(dot(grain, vec2(41.3, 289.1))) * 45758.5)) * smoothstep(14.0, 2.0, length(VERTEX));
	EMISSION = col * vec3(0.012, 0.019, 0.034) * (1.0 - far) + vec3(0.034, 0.052, 0.085) * far + glint * vec3(0.10, 0.14, 0.2);
	float height = ripple + fine * 0.10;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	float amount = 0.075 * exp(-length(VERTEX) * 0.035);
	NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * amount);
}
