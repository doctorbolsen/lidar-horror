shader_type sky;
// A clear arctic night: stars, thin cloud, far mountains and a full moon.
// Nothing here moves, so the sky is only worked out once.
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 moon_dir = vec3(0.0, 0.17, 1.0);

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 m = normalize(moon_dir);
	float up = max(d.y, 0.0);
	vec3 col = mix(vec3(0.030, 0.048, 0.082), vec3(0.003, 0.006, 0.016), pow(up, 0.45));
	float near = acos(clamp(dot(d, m), -1.0, 1.0));
	// Stars, washed out around the moon
	vec3 g = d * 170.0;
	vec3 id = floor(g);
	float h = hash(id);
	float star = step(0.9965, h) * smoothstep(0.42, 0.05, length(fract(g) - 0.5));
	col += star * mix(vec3(0.6, 0.75, 1.0), vec3(1.0, 0.9, 0.75), fract(h * 977.0)) * (0.25 + 0.9 * fract(h * 7919.0)) * smoothstep(0.05, 0.5, near) * smoothstep(0.02, 0.25, d.y);
	// The moon, with its seas
	const float R = 0.052;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), m));
	vec2 on = vec2(dot(d, side), dot(d, cross(m, side))) / R;
	float disk = smoothstep(1.0, 0.965, length(on)) * step(0.0, dot(d, m));
	float seas = texture(noise_tex, on * 0.085 + 0.31).r;
	float craters = texture(noise_tex, on * 0.33 + 0.7).r;
	vec3 face = vec3(1.0, 0.97, 0.90) * (0.62 + 0.42 * smoothstep(0.36, 0.60, seas)) * (0.86 + 0.28 * craters) * (1.0 - 0.22 * dot(on, on));
	col = mix(col, face, disk);
	col += vec3(0.42, 0.52, 0.72) * (0.34 * exp(-near * 16.0) + 0.13 * exp(-near * 4.0)) * (1.0 - disk);
	// Wisps of high cloud, lit from behind
	vec2 c = d.xz / (up + 0.22);
	float wisp = smoothstep(0.50, 0.85, texture(noise_tex, c * vec2(0.05, 0.13)).r * 0.7 + texture(noise_tex, c * vec2(0.21, 0.4)).r * 0.3);
	col = mix(col, vec3(0.10, 0.13, 0.19) * (0.4 + 2.2 * exp(-near * 5.0)), wisp * 0.55 * smoothstep(0.03, 0.2, d.y));
	// Mountains
	float az = atan(d.x, d.z) / TAU;
	float ridge = 0.015 + 0.075 * texture(noise_tex, vec2(az * 3.0, 0.23)).r + 0.030 * texture(noise_tex, vec2(az * 13.0, 0.61)).r + 0.008 * texture(noise_tex, vec2(az * 47.0, 0.9)).r;
	float rock = smoothstep(0.40, 0.62, texture(noise_tex, vec2(az * 9.0 + d.y * 2.0, d.y * 1.6)).r);
	col = mix(mix(vec3(0.050, 0.072, 0.112), vec3(0.032, 0.047, 0.077), rock), col, smoothstep(-0.0015, 0.0015, d.y - ridge));
	COLOR = col;
}
