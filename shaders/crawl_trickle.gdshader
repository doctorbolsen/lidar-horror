shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The sprinklers' water on its way down a shaft.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float much = 0.0;
varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float a = texture(noise_tex, vec2(UV.x * 1.3 + lpos.x, UV.y * 0.25 - TIME * 0.9)).r;
	float b = texture(noise_tex, vec2(UV.x * 3.1 - lpos.z, UV.y * 0.35 - TIME * 1.3)).r;
	float thread = smoothstep(0.50, 0.66, a * 0.5 + b * 0.5);
	ALBEDO = vec3(0.30, 0.28, 0.27);
	ROUGHNESS = 0.15;
	SPECULAR = 0.7;
	ALPHA = thread * 0.5 * much * smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
}
