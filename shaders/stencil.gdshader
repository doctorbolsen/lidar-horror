shader_type spatial;
render_mode cull_back;
// Lettering sprayed through a stencil long ago, and flaking since.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 ink : source_color = vec3(0.03);
uniform float worn = 0.5;
varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float big = texture(noise_tex, lpos.xy * 0.8 + 0.2).r;
	float fine = texture(noise_tex, lpos.xy * 5.0).r;
	if (big * 0.55 + fine * 0.45 > mix(0.75, 0.52, worn)) {
		discard;
	}
	ALBEDO = ink * mix(0.8, 1.2, fine);
	ROUGHNESS = 0.8;
}
