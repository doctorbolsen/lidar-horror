shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
// Every dot a lidar has kept, drawn on the screen in its test room. They add up, so
// that a wall seen from above comes out as a bright line and the floor stays faint.
uniform vec3 origin;
uniform float front = 0.0; // metres from the origin that have come in so far
uniform float tall = 588.0;
varying vec3 ink;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float behind = front - distance(VERTEX, origin);
	float fresh = exp(-max(behind, 0.0) * 0.16) * step(front, 1e5);
	bool roof = VERTEX.y > 2.85 && VERTEX.y < 3.15; // seen through, or it would hide the rooms
	float high = clamp((VERTEX.y - 0.12) / 2.6, 0.0, 1.0);
	bool ground = VERTEX.y < 0.12;
	ink = ground ? vec3(0.020, 0.070, 0.095) : mix(vec3(0.07, 0.42, 0.52), vec3(0.90, 0.95, 0.80), high);
	ink = VERTEX.y < -0.6 ? vec3(0.02, 0.05, 0.13) : ink; // down a shaft
	ink += vec3(0.30, 0.75, 0.70) * fresh;
	float want = 0.16 * (1.0 + fresh) * tall / (0.46 * -seen.z);
	POINT_SIZE = clamp(want, 1.9, 9.0);
	ink *= clamp(want / 1.9, 0.55, 1.0);
	POSITION = behind < 0.0 || roof ? vec4(9.0, 9.0, 9.0, 1.0) : PROJECTION_MATRIX * seen;
}

void fragment() {
	if (length(POINT_COORD - 0.5) > 0.5) {
		discard;
	}
	ALBEDO = ink;
}
