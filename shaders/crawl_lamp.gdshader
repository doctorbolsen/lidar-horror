shader_type spatial;
render_mode unshaded, shadows_disabled;
// The glass of an emergency lamp: a hot middle behind grubby glass.
uniform vec3 colour : source_color = vec3(1.0, 0.13, 0.05);
instance uniform float lit = 1.0;

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(colour * 0.35, colour + vec3(0.0, 0.035, 0.012), face * face) * (0.06 + 0.94 * lit);
}
