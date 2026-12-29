shader_type spatial;
// Board-formed concrete, computed from world position so it needs no UVs:
// timber grain, formwork seams, tie holes, water stains, uneven roughness.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.42, 0.41, 0.39);
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float seam(float x, float period, float width) {
	float d = abs(fract(x / period + 0.5) - 0.5) * period;
	return 1.0 - smoothstep(width * 0.4, width, d);
}

void fragment() {
	vec3 n = abs(wnorm);
	bool flat_surface = n.y > 0.5;
	vec2 p = flat_surface ? wpos.xz : (n.x > n.z ? wpos.zy : wpos.xy);
	float big = texture(noise_tex, p * 0.09).r;
	float mid = texture(noise_tex, p * 0.43 + 0.3).r;
	float fine = texture(noise_tex, p * 2.3).r;
	float height = mid * 0.35 + fine * 0.3;
	float cavity = 0.0;
	if (flat_surface) {
		cavity = max(seam(p.x, 2.0, 0.012), seam(p.y, 2.0, 0.012));
	} else {
		// Horizontal planks, each cast at a slightly different depth.
		float plank = floor(p.y / 0.2);
		float offset = texture(noise_tex, vec2(plank * 0.137, 0.5)).r;
		float grain = texture(noise_tex, vec2(p.x * 0.25 + offset * 7.0, p.y * 5.0)).r;
		height += offset * 0.22 + grain * 0.3;
		cavity = max(seam(p.y, 0.2, 0.008) * 0.16, max(seam(p.x, 2.0, 0.014), seam(p.y, 1.5, 0.014)));
		vec2 hole = vec2(abs(fract(p.x / 2.0) - 0.5) * 2.0 - 0.6, abs(fract(p.y / 1.5) - 0.5) * 1.5 - 0.4);
		cavity = max(cavity, 1.0 - smoothstep(0.014, 0.024, length(hole)));
	}
	height -= cavity * 1.4;
	// Damp streaks running down from the ceiling.
	float streak = flat_surface ? smoothstep(0.55, 0.75, big) : smoothstep(0.52, 0.72, texture(noise_tex, vec2(p.x * 0.6, p.y * 0.05)).r) * smoothstep(0.3, 3.0, p.y);
	ALBEDO = tint * mix(0.62, 1.2, big * 0.6 + height * 0.4) * (1.0 - cavity * 0.5) * (1.0 - streak * 0.45);
	ROUGHNESS = clamp(0.95 - streak * 0.25 - fine * 0.15, 0.3, 1.0);
	SPECULAR = 0.4;
	AO = 1.0 - cavity * 0.7;
	AO_LIGHT_AFFECT = 0.7;
	// Bump from screen-space height change, faded out with distance.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float amount = 0.012 * (1.0 - smoothstep(6.0, 16.0, -VERTEX.z));
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * amount;
	NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - grad);
}
