shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A breath of red in the air over a grating.
instance uniform float lit = 1.0;
varying float up;

void vertex() {
	up = VERTEX.y;
}

void fragment() {
	float face = abs(dot(NORMAL, VIEW));
	ALBEDO = vec3(1.0, 0.030, 0.008) * 0.075 * smoothstep(0.0, 0.16, up) * lit * face * face * pow(clamp(1.0 - up / 0.8, 0.0, 1.0), 2.0);
}
