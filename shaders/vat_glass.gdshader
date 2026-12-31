shader_type spatial;
render_mode cull_back, depth_draw_never;
// The wall of a tank: thick, scummy glass. UV is metres round it, and up. One tank has
// a hole in it, with cracks running from there.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float grime = 0.5;
uniform float tall = 1.5;
uniform vec3 hole = vec3(0.0, 0.0, 0.0); // where, and how big; 0 for none

float dice(float n) {
	return fract(sin(n * 91.7 + 3.1) * 4375.5);
}

void fragment() {
	float big = texture(noise_tex, UV * 0.55 + 0.2).r;
	float run = texture(noise_tex, vec2(UV.x * 2.6, UV.y * 0.16)).r;
	float fine = texture(noise_tex, UV * 4.0).r;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float foot = smoothstep(0.30, 0.0, UV.y) + smoothstep(0.22, 0.0, tall - UV.y) * 0.8;
	float dirt = clamp((smoothstep(0.52, 0.72, run * 0.65 + big * 0.35) * 0.55 + foot * (0.35 + fine * 0.5)) * grime, 0.0, 0.85);
	float alpha = max(0.035 + 0.42 * edge, dirt);
	vec3 col = mix(vec3(0.16, 0.20, 0.17), vec3(0.075, 0.072, 0.050), step(0.05, dirt) * dirt);
	if (hole.z > 0.0) {
		vec2 p = UV - hole.xy;
		float r = length(p);
		float a = (atan(p.y, p.x) / TAU + 0.5) * 11.0;
		float n = floor(a), f = a - n;
		float rim = hole.z * mix(0.55 + 0.75 * dice(n), 0.55 + 0.75 * dice(mod(n + 1.0, 11.0)), f);
		if (r < rim) {
			discard;
		}
		float spread = 0.0; // a crack from every corner, and one or two across
		float off = min(f, 1.0 - f) / 11.0 * TAU * r + 0.010 * (fine - 0.5);
		float m = f < 0.5 ? n : mod(n + 1.0, 11.0);
		spread = smoothstep(0.0035, 0.0010, off) * step(r, hole.z * (1.5 + 2.6 * dice(m + 20.0)));
		float ringed = abs(r - hole.z * (1.9 + 0.5 * dice(n + 40.0)));
		spread = max(spread, smoothstep(0.0030, 0.0010, ringed) * step(0.45, dice(n + 60.0)));
		spread = max(spread, smoothstep(0.007, 0.002, r - rim));
		col = mix(col, vec3(0.42, 0.46, 0.42), spread);
		alpha = max(alpha, spread * 0.85);
	}
	ALBEDO = col;
	ALPHA = alpha;
	ROUGHNESS = mix(0.10, 0.75, clamp(dirt * 1.6, 0.0, 1.0));
	SPECULAR = 0.6;
}
