shader_type spatial;
// Sealed laboratory floor: big pale tiles with a dull shine and worn paths.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.42, 0.45, 0.46);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 cell = abs(fract(p / 0.8 + 0.5) - 0.5) * 0.8;
	float seam = 1.0 - smoothstep(0.003, 0.008, min(cell.x, cell.y));
	vec2 id = floor(p / 0.8 + 0.5);
	float shade = fract(sin(dot(id, vec2(12.99, 78.23))) * 43758.5);
	float big = texture(noise_tex, p * 0.07).r;
	float fine = texture(noise_tex, p * 1.3).r;
	float speck = step(0.93, fract(sin(dot(floor(p * 90.0), vec2(41.3, 289.1))) * 45758.5)) * smoothstep(7.0, 3.0, -VERTEX.z);
	ALBEDO = tint * mix(0.9, 1.06, shade) * mix(0.88, 1.06, big) * (1.0 - seam * 0.55) * (1.0 - speck * 0.25);
	ROUGHNESS = clamp(0.24 + fine * 0.22 + smoothstep(0.5, 0.7, big) * 0.25 + seam * 0.4, 0.1, 1.0);
	SPECULAR = 0.55;
}
