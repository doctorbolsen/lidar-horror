shader_type spatial;
// A wet footprint: sole and heel, drying from the edges. COLOR.a is how much is left of it.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.1, 2.9); // in tenths of a metre, toes at -y
	float ball = length((p - vec2(0.0, -0.55)) / vec2(0.46, 0.80));
	float heel = length((p - vec2(0.0, 0.95)) / vec2(0.36, 0.42));
	float shape = min(ball, heel);
	float ridges = 0.75 + 0.25 * step(0.35, fract(p.y * 4.5));
	float left = COLOR.a;
	float wet = smoothstep(1.0, 0.82, shape + (1.0 - left) * 0.45) * ridges;
	ALBEDO = vec3(0.012, 0.016, 0.018);
	ROUGHNESS = 0.06;
	SPECULAR = 0.8;
	EMISSION = vec3(0.10, 0.17, 0.18) * 0.10 * wet * left;
	ALPHA = wet * min(1.0, left * 1.6) * 0.85;
}
