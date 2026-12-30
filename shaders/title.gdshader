shader_type canvas_item;
// The title, picked out in lidar dots by a beam that sweeps across it.
uniform sampler2D words : filter_linear;
uniform vec2 extent = vec2(1000.0, 170.0);
uniform float age = 0.0;
uniform float glitch = 0.0;

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

void fragment() {
	vec2 px = UV * extent;
	px.x += glitch * 14.0 * (hash2(vec2(floor(px.y / 9.0), floor(age * 24.0))).x - 0.5);
	vec4 sum = vec4(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float cell = layer == 0 ? 3.3 : 4.7;
		vec2 g = px / cell + float(layer) * 17.3;
		vec2 id = floor(g);
		vec2 r = hash2(id);
		vec2 at = id + 0.5 + (r - 0.5) * 0.55;
		vec2 uv = (at - float(layer) * 17.3) * cell / extent;
		float inside = step(0.5, texture(words, uv).a);
		float stray = step(0.985, r.y) * step(abs(uv.y - 0.5), 0.36) * 0.35; // it always catches some dust
		float since = age * 0.62 - uv.x - r.x * 0.06;
		float shown = smoothstep(0.0, 0.015, since);
		float hot = exp(-max(since, 0.0) * 9.0);
		float twinkle = 0.72 + 0.28 * sin(age * (0.6 + r.x * 1.7) + r.y * 40.0);
		float dot_here = smoothstep(0.40, 0.24, length(g - at));
		float a = dot_here * max(inside, stray) * shown * twinkle;
		vec3 col = mix(vec3(0.86, 0.92, 1.0), vec3(1.0, 0.25, 0.18), clamp(hot + glitch * step(0.6, r.x), 0.0, 1.0));
		sum = max(sum, vec4(col, a));
	}
	float body = texture(words, px / extent).a * smoothstep(0.0, 0.1, age * 0.62 - UV.x); // so it stays easy to read
	COLOR = vec4(mix(vec3(0.55, 0.62, 0.72), sum.rgb, step(0.02, sum.a)), max(sum.a, body * 0.16));
}
