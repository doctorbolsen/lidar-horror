shader_type spatial;
// Research-wing walls: pale enamelled panels, a coloured guide line, a dark
// kick plate. Clean, but not new. World position again, so no UVs are needed.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.70, 0.73, 0.74);
uniform vec3 band : source_color = vec3(0.05, 0.27, 0.34);
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float gap(float x, float period, float width) {
	float d = abs(fract(x / period + 0.5) - 0.5) * period;
	return 1.0 - smoothstep(width * 0.35, width, d);
}

void fragment() {
	vec3 n = abs(wnorm);
	bool level = n.y > 0.5;
	vec2 p = level ? wpos.xz : vec2(n.x > n.z ? wpos.z : wpos.x, wpos.y);
	float big = texture(noise_tex, p * 0.11).r;
	float fine = texture(noise_tex, p * 1.7).r;
	vec3 col = tint * mix(0.9, 1.05, big);
	float seam = max(gap(p.x, level ? 1.0 : 1.333, 0.011), level ? gap(p.y, 1.0, 0.011) : gap(p.y - 0.92, 1.3, 0.011));
	float height = -seam;
	float rough = 0.34 + fine * 0.16;
	if (!level && p.y > -0.2) {
		float line = smoothstep(0.004, 0.0, abs(p.y - 1.06) - 0.055);
		line = max(line, smoothstep(0.004, 0.0, abs(p.y - 1.17) - 0.012));
		col = mix(col, band, line);
		float kick = 1.0 - smoothstep(0.14, 0.145, p.y);
		col = mix(col, vec3(0.05, 0.055, 0.06), kick);
		height += kick * 0.8;
		// Scuffs at trolley height, and rivets by the seams
		float scuff = smoothstep(0.62, 0.72, texture(noise_tex, vec2(p.x * 0.35, p.y * 6.0)).r) * smoothstep(0.75, 0.5, p.y) * smoothstep(0.15, 0.3, p.y);
		col *= 1.0 - scuff * 0.35;
		rough += scuff * 0.25;
		vec2 dot_at = vec2(abs(abs(fract(p.x / 1.333 + 0.5) - 0.5) * 1.333 - 0.05), abs(fract(p.y / 0.433) - 0.5) * 0.433);
		float rivet = 1.0 - smoothstep(0.006, 0.010, length(dot_at));
		height += rivet * 0.7 * (1.0 - kick);
		// The years do show near the ceiling and the floor
		col *= 1.0 - 0.45 * smoothstep(0.46, 0.72, texture(noise_tex, vec2(p.x * 0.5, p.y * 0.04)).r) * smoothstep(1.6, 3.0, p.y);
	}
	col *= 1.0 - 0.22 * smoothstep(0.75, 0.25, texture(noise_tex, p * vec2(0.19, 0.12) + 0.7).r); // and old dirt in patches
	col *= 1.0 - seam * 0.6;
	ALBEDO = col;
	ROUGHNESS = clamp(rough + seam * 0.4, 0.2, 1.0);
	SPECULAR = 0.5;
	AO = 1.0 - seam * 0.6;
	AO_LIGHT_AFFECT = 0.6;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float amount = 0.006 * (1.0 - smoothstep(6.0, 16.0, -VERTEX.z));
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * amount);
}
