shader_type spatial;
render_mode cull_front, depth_draw_never;
// The fluid in a tank, drawn on the far side of it: as dense as it is deep along each
// line of sight. What floats in it fogs itself (vat_flesh). `level` is the share of the
// mesh that is full; the mesh is a cylinder about its own axis, from 0 to `tall`.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 murk : source_color = vec3(0.20, 0.23, 0.11);
uniform float thick = 2.0;
uniform float glow = 0.0;
uniform float round = 0.46;
uniform float tall = 1.5;
uniform float level = 1.0;
uniform float stir = 0.0;
varying vec3 at;
varying vec3 eye;

void vertex() {
	VERTEX.y *= level;
	NORMAL = -NORMAL;
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(at - eye);
	float a = max(dot(d.xz, d.xz), 1e-4);
	float far = 2.0 * max(dot(at.xz, d.xz), 0.0) / a;
	// Threads of it hang in the fluid, and turn slowly
	float t = TIME * (0.012 + 0.10 * stir);
	float cloud = texture(noise_tex, vec2(atan(at.x, at.z) * 0.35 + t * 0.3, at.y * 0.42 - t)).r * 0.6
			+ texture(noise_tex, vec2(atan(at.x, at.z) * 0.9 - t * 0.5, at.y * 0.9 - t * 1.7)).r * 0.4;
	float silt = smoothstep(0.16, 0.0, at.y) * 0.6;
	float fog = 1.0 - exp(-thick * far * mix(0.55, 1.5, cloud));
	float skim = smoothstep(0.035, 0.0, tall * level - at.y);
	ALBEDO = murk * mix(1.0, 0.45, silt) * mix(1.0, 1.5, skim);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	EMISSION = murk * glow * exp(-at.y * 0.55) * (1.0 - silt * 0.4) * mix(0.75, 1.3, cloud) * (1.0 + skim);
	ALPHA = clamp(max(fog, max(silt, skim * 0.7)), 0.0, 1.0);
}
