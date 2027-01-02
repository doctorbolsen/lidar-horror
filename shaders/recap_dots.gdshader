shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// The lidar map after a run. UV.x is when a dot was made, UV.y what it hit.
uniform float clock = 0.0; // seconds of the run played so far
uniform float pace = 1.0; // run seconds per real second
uniform float tall = 720.0;
varying vec3 ink;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float fresh = exp(-max(clock - UV.x, 0.0) / pace * 1.6);
	bool it = UV.y > 0.5 && UV.y < 1.5;
	bool worth = UV.y > 2.5; // a valuable
	bool roof = VERTEX.y > 2.85 && VERTEX.y < 3.15; // seen through, or it would hide the rooms
	float high = clamp(VERTEX.y / 2.6, -0.6, 1.0);
	ink = mix(vec3(0.30, 0.44, 0.50), vec3(0.86, 0.95, 0.97), max(high, 0.0)) * (0.55 + 0.45 * smoothstep(-0.6, 0.6, high));
	ink = it ? vec3(1.0, 0.16, 0.10) : ink;
	ink = worth ? vec3(1.0, 0.56, 0.08) : ink;
	ink += vec3(0.25, 0.7, 0.65) * fresh * (worth ? 0.0 : 1.0);
	POINT_SIZE = clamp((it || worth ? 0.20 : 0.115) * (1.0 + fresh) * tall / (0.69 * -seen.z), worth ? 3.5 : 1.0, 9.0);
	if (UV.x > clock || (roof && !it)) {
		POSITION = vec4(9.0, 9.0, 9.0, 1.0); // not yet
	} else {
		POSITION = PROJECTION_MATRIX * seen;
		if (worth) { // so small a thing would be lost among what it lies on
			vec4 near = PROJECTION_MATRIX * (seen + vec4(0.0, 0.0, 0.6, 0.0));
			POSITION.z = near.z / near.w * POSITION.w;
		}
	}
}

void fragment() {
	if (length(POINT_COORD - 0.5) > 0.5) {
		discard;
	}
	ALBEDO = ink;
}
