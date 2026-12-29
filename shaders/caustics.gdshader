shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Rippling light thrown up from a puddle. Only shows while something lights it.
uniform vec3 light_color : source_color = vec3(1.0, 0.1, 0.06);
uniform float strength = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float caustic(vec2 p, float t) {
	vec2 i = p;
	float c = 1.0;
	for (int n = 0; n < 4; n++) {
		float s = t * (1.0 - 3.5 / float(n + 1));
		i = p + vec2(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + s) / 0.005), p.y / (cos(i.y + s) / 0.005)));
	}
	return pow(abs(1.17 - pow(c / 4.0, 1.4)), 8.0);
}

void fragment() {
	float fade = 1.0 - smoothstep(0.3, 1.0, length(UV - 0.5) * 2.0);
	vec2 p = mod(wpos.xz * 3.0, 6.28318) - 250.0;
	ALBEDO = light_color * min(caustic(p, TIME * 0.6 + 23.0), 1.5) * fade * strength;
}
