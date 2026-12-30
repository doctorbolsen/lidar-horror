shader_type spatial;
// Worn painted steel, with optional hazard stripes near the bottom edge.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.24, 0.26, 0.27);
uniform float stripes_below = -100.0; // local height
varying vec3 lpos;
varying vec3 lnorm;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
}

void fragment() {
	vec3 n = abs(lnorm);
	vec2 p = n.y > 0.5 ? lpos.xz : (n.x > n.z ? lpos.zy : lpos.xy);
	float big = texture(noise_tex, p * 0.35 + 0.17).r;
	float scratch = texture(noise_tex, p * vec2(0.5, 4.0)).r;
	float worn = smoothstep(0.58, 0.86, big * 0.6 + scratch * 0.45);
	vec3 col = paint;
	if (lpos.y < stripes_below) {
		col = fract((p.x + p.y) * 2.5) < 0.5 ? vec3(0.55, 0.38, 0.03) : vec3(0.03);
	}
	ALBEDO = mix(col * mix(0.7, 1.15, big), mix(paint, vec3(0.17, 0.10, 0.065), 0.75), worn);
	METALLIC = mix(0.45, 0.1, worn);
	ROUGHNESS = mix(0.4 + scratch * 0.3, 0.95, worn);
}
