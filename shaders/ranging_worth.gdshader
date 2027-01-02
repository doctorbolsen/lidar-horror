shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
// The dots on something worth taking, on the screen in the lidar test room. Drawn over the
// others (see ranging_dots), which add up to white and would swallow them.
uniform vec3 origin;
uniform float front = 0.0;
uniform float tall = 588.0;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POINT_SIZE = clamp(0.24 * tall / (0.46 * -seen.z), 4.0, 9.0);
	POSITION = front < distance(VERTEX, origin) ? vec4(9.0, 9.0, 9.0, 1.0) : PROJECTION_MATRIX * seen;
}

void fragment() {
	if (length(POINT_COORD - 0.5) > 0.5) {
		discard;
	}
	ALBEDO = vec3(1.0, 0.50, 0.05);
}
