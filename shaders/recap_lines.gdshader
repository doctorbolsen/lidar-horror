shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Floors, wall lines and routes on the lidar map. UV.x is when each part was reached.
uniform float clock = 0.0;
uniform float pace = 1.0;

void fragment() {
	if (UV.x > clock) {
		discard;
	}
	ALBEDO = COLOR.rgb * COLOR.rgb * (1.0 + 0.8 * exp(-(clock - UV.x) / pace * 2.0));
}
