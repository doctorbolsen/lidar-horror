shader_type spatial;
// Bubbles in the big tank, all in one mesh: UV2 is where each starts and how fast it
// rises, and they never leave the fluid.
uniform float clock = 0.0;
uniform float tall = 2.0;
uniform float level = 1.0;
uniform float glow = 0.0;
uniform vec3 murk : source_color = vec3(0.20, 0.23, 0.11);

void vertex() {
	float up = fract(UV2.x + clock * UV2.y);
	float rise = up * tall * level;
	vec3 middle = vec3(UV.x, 0.0, UV.y);
	VERTEX = (VERTEX - middle) * (0.55 + 0.6 * up) * smoothstep(0.0, 0.05, up) + middle;
	VERTEX.x += 0.018 * sin(rise * 9.0 + UV2.x * 50.0);
	VERTEX.z += 0.018 * cos(rise * 8.0 + UV2.x * 70.0);
	VERTEX.y += rise;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = murk * 1.4;
	ROUGHNESS = 0.2;
	EMISSION = murk * glow * (0.7 + 2.2 * rim);
}
