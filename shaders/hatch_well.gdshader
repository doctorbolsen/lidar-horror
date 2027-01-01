shader_type spatial;
render_mode unshaded, shadows_disabled;
// The shaft under a hatch, from above: black, with the red of the tunnels coming up it, or
// the water. Unshaded, so that it needs no lamp of its own in the dark hallway.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float deep = 2.4;
uniform float what = 0.0; // 0 the wall, 1 its bottom, 2 rungs, 3 the water
instance uniform float lit = 1.0;
varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float down = clamp(-lpos.y / deep, 0.0, 1.0);
	float round_it = atan(lpos.z, lpos.x);
	float grime = texture(noise_tex, vec2(round_it * 0.6, lpos.y * 0.3)).r;
	vec3 red = vec3(1.0, 0.030, 0.008);
	float glow = pow(down, 1.7) * mix(0.45, 1.1, grime) * 0.85;
	glow *= 1.0 - 0.45 * smoothstep(0.86, 1.0, abs(sin(lpos.y * 9.0))); // the joints between its rings
	if (what > 2.5) {
		vec2 p = lpos.xz;
		float a = texture(noise_tex, p * 0.5 + TIME * 0.03).r + texture(noise_tex, p * 0.9 - TIME * 0.023).r;
		float glint = smoothstep(0.045, 0.0, abs(a - 1.0));
		glow = 0.02 + glint * 0.55;
		red = vec3(1.0, 0.045, 0.014);
	} else if (what > 1.5) {
		glow = 0.02 * down + pow(down, 1.5) * 0.10;
	} else if (what > 0.5) {
		glow = 0.45 * mix(0.6, 1.1, grime) * smoothstep(0.62, 0.0, length(lpos.xz)) + 0.12;
	}
	ALBEDO = red * 1.7 * glow * (0.10 + 0.90 * lit);
}
