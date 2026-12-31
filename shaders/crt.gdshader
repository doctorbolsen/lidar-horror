shader_type spatial;
render_mode unshaded;
// An old monitor on a desk that has shut down: rows of text too small to read that
// no longer change, a slow band, and a cursor.
uniform vec3 ink : source_color = vec3(0.25, 0.75, 0.65);
uniform float seed = 0.0;
uniform float alarm = 0.0;
uniform vec2 pack = vec2(3.0, 2.0); // box meshes pack six faces into one map

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1)) + seed) * 45758.5453);
}

void fragment() {
	vec2 uv = UV * pack * 0.9999;
	uv = fract(uv);
	float row = floor(uv.y * 14.0);
	float width = hash(vec2(row, 1.0)) * 0.75 + 0.1;
	float letter = step(0.38, hash(vec2(floor(uv.x * 38.0), row + 17.0))) * step(row, 6.5);
	float text = letter * step(uv.x, width) * step(0.06, uv.x) * step(0.3, fract(uv.y * 14.0));
	float cursor = step(7.5, row) * step(row, 8.5) * step(0.08, uv.x) * step(uv.x, 0.105) * step(0.3, fract(uv.y * 14.0)) * step(0.5, fract(TIME * 0.8));
	float band = 0.75 + 0.5 * smoothstep(0.12, 0.0, abs(fract(uv.y - TIME * 0.04) - 0.5));
	float scan = 0.7 + 0.3 * sin(uv.y * 260.0);
	float block = alarm * step(0.25, uv.x) * step(uv.x, 0.75) * step(0.35, uv.y) * step(uv.y, 0.62);
	vec3 col = ink * (0.05 + 0.38 * max(text, cursor)) * band * scan;
	ALBEDO = mix(col, vec3(0.2, 0.025, 0.015), block);
}
