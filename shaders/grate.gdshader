shader_type spatial;
render_mode cull_disabled;
// Steel walkway grating: you can see down through it.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = abs(fract(wpos.xz * vec2(9.0, 26.0)) - 0.5);
	float far = smoothstep(4.0, 9.0, length(VERTEX)); // solid far off, or it shimmers
	if (max(cell.x, cell.y - 0.12) < 0.36 && far < 0.5) {
		discard;
	}
	float rust = texture(noise_tex, wpos.xz * 0.4).r;
	ALBEDO = mix(vec3(0.20, 0.21, 0.21), vec3(0.20, 0.10, 0.05), smoothstep(0.5, 0.65, rust));
	METALLIC = 0.5;
	ROUGHNESS = mix(0.45, 0.9, rust);
}
