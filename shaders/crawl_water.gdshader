shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
// Water rising in the maintenance tunnels, from above: nearly black, never quite still,
// and the red lamps lie broken on it.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float deep = 0.0; // metres of it
uniform float stir = 1.0; // how restless it is
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float swell(vec2 p) {
	float a = texture(noise_tex, p * 0.42 + vec2(TIME * 0.021, TIME * 0.013)).r;
	float b = texture(noise_tex, p * 0.95 - vec2(TIME * 0.027, -TIME * 0.019)).r;
	return a * 0.65 + b * 0.35;
}

void fragment() {
	vec2 p = wpos.xz;
	float e = 0.02;
	float here = swell(p);
	vec2 slope = vec2(swell(p + vec2(e, 0.0)) - here, swell(p + vec2(0.0, e)) - here) / e;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz * 0.16 * stir);
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// At first it only fills the hollows
	float over = deep - texture(noise_tex, p * 0.83).r * 0.05;
	float body = smoothstep(0.0, 0.10, over);
	float shore = smoothstep(-0.012, 0.004, over);
	float scum = smoothstep(0.52, 0.80, texture(noise_tex, p * 0.5 + slope * 0.02).r);
	ALBEDO = mix(vec3(0.016, 0.014, 0.011), vec3(0.040, 0.032, 0.020), scum * 0.6);
	ROUGHNESS = 0.17 + scum * 0.3;
	SPECULAR = 0.25;
	ALPHA = shore * mix(0.45, mix(0.97, 0.86, face), body);
}
