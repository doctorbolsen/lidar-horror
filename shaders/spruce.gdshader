shader_type spatial;
// Spruce boughs loaded with snow on their upper side, stirring in the wind.
render_mode cull_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
varying float top;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float bend = VERTEX.y * VERTEX.y * 0.0011;
	VERTEX.x += sin(TIME * 0.9 + root.x * 0.7 + root.z * 0.3) * bend + sin(TIME * 2.7 + VERTEX.y + root.z) * UV.x * 0.02;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	float n = texture(noise_tex, wpos.xz * 0.5 + wpos.y * 0.31).r;
	float fine = texture(noise_tex, wpos.xz * 2.3 + wpos.yy * 1.9).r;
	// UV.x runs from the trunk to the tips, UV.y is 1 on the bark
	float load = FRONT_FACING ? smoothstep(0.30, 0.72, n * 0.55 + fine * 0.2 + top * 0.32 - UV.x * 0.16) : 0.0;
	vec3 col = mix(vec3(0.012, 0.030, 0.024) * (0.6 + fine), vec3(0.52, 0.60, 0.72), load * (1.0 - UV.y));
	col = mix(col, vec3(0.05, 0.038, 0.03), UV.y);
	float far = 1.0 - exp(-length(VERTEX) * 0.011);
	ALBEDO = col * (1.0 - far);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = col * vec3(0.012, 0.019, 0.034) * (1.0 - far) + vec3(0.034, 0.052, 0.085) * far;
}
