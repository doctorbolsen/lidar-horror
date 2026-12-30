shader_type canvas_item;
// Frost creeping in from the rim over an instrument, and breaking off in flakes.
uniform vec2 extent = vec2(268.0, 132.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float smack : hint_range(0.0, 1.0) = 0.0;

vec2 hash2(vec2 p) {
	p = fract(p * mat2(vec2(0.3183, 0.3678), vec2(0.7321, 0.2917)) * 13.7);
	p += dot(p, p.yx + 19.19);
	return fract(vec2(p.x * p.y * 47.0, (p.x + p.y) * 31.0));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1, 0)).x, f.x), mix(hash2(i + vec2(0, 1)).x, hash2(i + vec2(1, 1)).x, f.x), f.y);
}

void fragment() {
	vec2 p = UV * extent;
	vec2 g = p / 17.0;
	float near = 9.0;
	float next = 9.0;
	vec2 flake = vec2(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 cell = floor(g) + vec2(float(x), float(y));
			float d = length(g - cell - hash2(cell));
			if (d < near) {
				next = near;
				near = d;
				flake = cell;
			} else {
				next = min(next, d);
			}
		}
	}
	float edge = min(min(p.x, extent.x - p.x), min(p.y, extent.y - p.y));
	float feather = noise(p * 0.10) * 0.6 + noise(p * vec2(0.45, 0.32)) * 0.4;
	float reach = amount * extent.y * 0.62;
	float ice = smoothstep(0.0, 13.0, reach - edge + 22.0 * (feather - 0.5)) * step(0.001, amount);
	vec2 lean = vec2(p.x * 0.8 + p.y * 0.6, p.y * 0.8 - p.x * 0.6); // needles of ice, two ways
	float grain = max(noise(lean * vec2(0.09, 0.75)), noise(lean.yx * vec2(0.11, 0.8) + 7.0)) * 0.8 + noise(p * 0.9) * 0.2;
	float crack = smoothstep(0.10, 0.02, next - near) * smoothstep(0.02, 0.15, smack);
	float gone = step(hash2(flake + 3.0).x, smack * 1.02 - 0.05);
	vec3 c = mix(vec3(0.10, 0.13, 0.15), vec3(0.38, 0.45, 0.48), grain);
	c = mix(c, vec3(0.03, 0.04, 0.05), crack);
	COLOR = vec4(c, ice * (0.55 + 0.35 * grain) * (1.0 - gone));
}
