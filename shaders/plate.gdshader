shader_type canvas_item;
// A worn steel plate: brushed, scratched, chipped at the edges, a bolt in each corner.
uniform vec2 extent = vec2(268.0, 132.0);
uniform vec3 steel : source_color = vec3(0.115, 0.118, 0.112);
uniform vec3 rust : source_color = vec3(0.16, 0.075, 0.035);
uniform float seed = 0.0;
uniform float bolts = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * extent;
	vec2 q = p + seed * 37.0;
	float edge = min(min(p.x, extent.x - p.x), min(p.y, extent.y - p.y));
	float blotch = noise(q * 0.03) * 0.6 + noise(q * 0.11) * 0.4;
	vec3 c = steel * (0.72 + 0.5 * blotch);
	c *= 0.93 + 0.14 * noise(vec2(q.x * 0.05, q.y * 1.7)); // brushed along its length
	for (int i = 0; i < 7; i++) { // long scratches, down to bright metal
		float n = float(i) + seed * 11.0;
		vec2 from = vec2(hash(vec2(n, 1.3)), hash(vec2(n, 7.1))) * extent;
		float a = (hash(vec2(n, 4.7)) - 0.5) * 2.2;
		vec2 d = p - from;
		vec2 way = vec2(cos(a), sin(a));
		float along = dot(d, way);
		float far = abs(dot(d, vec2(-way.y, way.x)) + 1.2 * (noise(vec2(along * 0.08, n)) - 0.5));
		float long = 25.0 + 70.0 * hash(vec2(n, 9.9));
		c += steel * 0.75 * smoothstep(0.7, 0.1, far) * step(0.0, along) * step(along, long) * noise(vec2(along * 0.3, n * 3.0));
	}
	float wear = edge + 9.0 * (noise(q * 0.17) - 0.5);
	c = mix(c, rust * (0.6 + 0.9 * noise(q * 0.4)), 0.85 * smoothstep(4.0, 0.0, wear));
	c = mix(c, rust * 0.5, 0.5 * smoothstep(0.62, 0.85, noise(q * vec2(0.09, 0.03) + 5.0))); // runs
	// Pressed edge: light from above
	c *= 1.0 + 0.7 * smoothstep(2.0, 0.6, p.y) - 0.55 * smoothstep(3.0, 0.0, extent.y - p.y) - 0.3 * smoothstep(2.5, 0.0, min(p.x, extent.x - p.x));
	if (bolts > 0.5) {
		vec2 b = min(p, extent - p) - 9.0;
		float r = length(b);
		vec2 raw = p - vec2(p.x < extent.x * 0.5 ? 9.0 : extent.x - 9.0, p.y < extent.y * 0.5 ? 9.0 : extent.y - 9.0);
		float turn = hash(step(extent * 0.5, p) + seed) * 3.14;
		float slot = abs(dot(raw, vec2(cos(turn), sin(turn))));
		c *= 1.0 - 0.6 * smoothstep(6.2, 4.6, r);
		vec3 head = steel * (1.25 - raw.y * 0.13) * (slot < 0.8 ? 0.35 : 1.0);
		c = mix(c, head, smoothstep(4.6, 3.8, r));
	}
	float torn = smoothstep(0.0, 1.0, edge + 1.6 * noise(q * 0.5) - 0.8);
	COLOR = vec4(c, 0.93 * torn);
}
