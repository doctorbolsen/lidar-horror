shader_type canvas_item;
// Cold: ice growing in from the edges of what you see, and your own breath.
uniform sampler2D ice : repeat_enable, filter_linear_mipmap;
uniform float cold = 0.0;
uniform float flash = 0.0; // the blast itself
uniform float breath = 1.0; // 0 as you breathe out, 1 once it has thinned away
uniform float wide = 1.78;

void fragment() {
	vec2 c = UV - 0.5;
	float r = max(length(c * vec2(1.05, 1.0)), max(abs(c.x), abs(c.y)) * 1.12);
	vec4 crystal = texture(ice, UV * vec2(wide, 1.0) * 1.1);
	float bite = smoothstep(0.72 - 0.26 * cold, 0.80 - 0.16 * cold, r + (crystal.a - 0.5) * 0.14 * cold);
	float a = bite * (0.10 + 0.42 * crystal.a) * smoothstep(0.0, 0.25, cold);
	// A puff that starts by your mouth, rises and spreads
	vec2 b = (UV - vec2(0.5 + 0.03 * sin(TIME * 0.7), 1.02 - 0.26 * breath)) * vec2(wide, 1.35);
	float curl = texture(ice, UV * 0.23 + vec2(0.0, breath * 0.09)).r * 0.12;
	float puff = 1.0 - smoothstep(0.0, 0.10 + 0.34 * breath, length(b) + curl - 0.07);
	a += puff * (1.0 - breath) * smoothstep(0.0, 0.12, breath) * 0.20 * cold;
	COLOR = vec4(mix(crystal.rgb * vec3(0.50, 0.60, 0.68), vec3(0.88, 0.95, 1.0), flash), max(a, flash * 0.85));
}
