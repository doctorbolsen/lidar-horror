shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Dust in the light of the projector. Every point in the beam carries the bit of the
// picture that it is on its way to.
uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 lens;
uniform vec3 top_left;
uniform vec2 sheet;
uniform float lamp = 0.0;
uniform float collapse = 0.0;
varying vec3 here;

void vertex() {
	here = VERTEX;
}

void fragment() {
	float t = clamp((lens.z - here.z) / (lens.z - top_left.z), 0.015, 1.0);
	vec3 hit = lens + (here - lens) / t;
	vec2 at = vec2(hit.x - top_left.x, top_left.y - hit.y) / sheet;
	vec2 shrink = vec2(mix(1.0, 0.02, smoothstep(0.35, 1.0, collapse)), mix(1.0, 0.04, smoothstep(0.0, 0.5, collapse)));
	at = (at - 0.5) / shrink + 0.5;
	vec3 pic = vec3(0.0);
	for (int i = -2; i <= 2; i++) {
		pic += textureLod(picture, clamp(at + vec2(float(i) * 0.0012, float(i) * 0.016), 0.0, 1.0), 0.0).rgb;
	}
	pic /= 5.0;
	vec2 edge = smoothstep(vec2(0.0), vec2(0.06), at) * smoothstep(vec2(0.0), vec2(0.06), 1.0 - at);
	float drift = texture(noise_tex, here.xz * 0.22 + vec2(TIME * 0.010, TIME * 0.006)).r * texture(noise_tex, here.xy * 0.31 - vec2(TIME * 0.007, TIME * 0.012)).r;
	float mote = smoothstep(0.80, 0.86, texture(noise_tex, here.xz * 2.7 + here.y * 0.7 + vec2(TIME * 0.02, -TIME * 0.013)).r);
	float near = 1.0 / (0.25 + t * 1.9);
	near *= mix(1.0, 0.25, smoothstep(0.35, 1.0, t)); // it must not veil the picture itself
	float close = smoothstep(0.15, 0.9, -VERTEX.z); // not in your face
	ALBEDO = (pic * 0.42 + vec3(0.0035, 0.006, 0.007)) * (0.35 + 2.4 * drift + 2.0 * mote) * near * edge.x * edge.y * lamp * close * 0.55;
}
