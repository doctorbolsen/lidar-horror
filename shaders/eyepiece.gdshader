shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The view through the eyepiece in the opening scene, over all of the screen: its
// rim, the glass coming on, and the pattern of dots it tests itself with.

uniform float rim = 0.0; // how much of the edge it covers
uniform float tint = 0.0; // the colour of the glass, until you are used to it
uniform float veil = 0.0; // light in the glass
uniform float line = -1.0; // how far down the picture has been drawn
uniform float dots = 0.0; // how many are there, and how well they sit
uniform float fade = 1.0; // of the picture

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float wide = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	vec2 p = (SCREEN_UV - 0.5) * vec2(wide, 1.0);
	// The opening: a wide pane with round corners, a little narrower over the nose
	float tall = mix(0.62, 0.345, rim);
	vec2 q = abs(p) - vec2(wide * 0.5 - 0.5 + tall + 0.07, tall) + 0.16;
	float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.16;
	float dark = smoothstep(-0.015, 0.055, edge) * smoothstep(0.0, 0.6, rim);
	dark = max(dark, 0.35 * smoothstep(-0.22, 0.02, edge) * rim);

	dark = max(dark, smoothstep(-0.02, 0.06, p.y - 0.20 - length(vec2(p.x, 0.035)) * 1.15) * rim * rim);

	float light = veil * (0.75 + 0.25 * sin(SCREEN_UV.y * VIEWPORT_SIZE.y * 1.6));
	light += 0.22 * exp(-pow((SCREEN_UV.y - line) * 38.0, 2.0)) * step(0.0, line) * step(line, 1.0);
	light += tint;
	light *= fade * (1.0 - dark);

	// White, like every dot the lidar will ever draw. They start astray, and settle
	const float GAP = 0.082;
	vec2 cell = floor(p / GAP + 0.5);
	float mark = 0.0;
	if (abs(cell.x) <= 6.0 && abs(cell.y) <= 2.0) {
		float here = clamp(dots * 2.2 - (cell.x + 6.0) / 12.0 - 0.2 * hash(cell), 0.0, 1.0);
		vec2 off = (vec2(hash(cell + 7.0), hash(cell + 19.0)) - 0.5) * GAP * 0.75 * (1.0 - smoothstep(0.0, 1.0, here));
		mark = step(0.001, here) * (1.0 - smoothstep(0.0026, 0.0040, length(p - cell * GAP - off))) * fade;
	}
	float shown = max(mark, light);
	ALBEDO = mix(vec3(0.55, 0.95, 0.88), vec3(1.0), mark) * step(0.0001, shown);
	// Dark where there is rim, light where there is picture
	ALPHA = max(dark, shown);
	ALBEDO *= shown / max(ALPHA, 0.0001);
}
