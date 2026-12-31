shader_type spatial;
// Ribbed hoses, as thick as an arm. UV.x is metres along one. While the pumps labour,
// something is pushed through them, and they swell as it goes by.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float throb = 0.0;
uniform float clock = 0.0;
varying float along;

void vertex() {
	along = UV.x;
	float swell = pow(0.5 + 0.5 * sin(UV.x * 5.0 - clock * TAU), 6.0);
	VERTEX += NORMAL * (0.011 * throb * swell);
}

void fragment() {
	float rib = 0.5 + 0.5 * sin(along * 210.0);
	float seen = 1.0 - smoothstep(2.5, 7.0, -VERTEX.z);
	float grime = texture(noise_tex, vec2(along * 0.8, UV.y * 0.6)).r;
	float fine = texture(noise_tex, vec2(along * 4.0, UV.y * 3.0)).r;
	ALBEDO = mix(vec3(0.026, 0.026, 0.027), vec3(0.082, 0.076, 0.062), smoothstep(0.45, 0.7, grime * 0.6 + fine * 0.4)) * mix(1.0, 0.45 + 0.75 * rib, seen);
	ROUGHNESS = 0.55 + 0.3 * grime;
	SPECULAR = 0.35;
	AO = mix(1.0, 0.5 + 0.5 * rib, seen);
	AO_LIGHT_AFFECT = 0.6;
}
