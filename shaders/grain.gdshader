shader_type canvas_item;
// Film grain over the picture, under the HUD. Strongest in the shadows and
// midtones, gone in the highlights, and just barely alive in pure black.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform float strength = 0.05;
const float FPS = 24.0;

float hash(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return float(v.x >> 8u) / 16777215.0;
}

void fragment() {
	vec3 col = texture(screen, SCREEN_UV).rgb;
	// The same size of grain on a big screen as on a small one
	float size = max(1.0, round(1.0 / SCREEN_PIXEL_SIZE.y / 900.0));
	uvec3 at = uvec3(uvec2(FRAGCOORD.xy / size), uint(mod(TIME, 1000.0) * FPS));
	float speck = hash(at) + hash(at + uvec3(71u, 137u, 1009u)) - 1.0; // mostly small, now and then large
	float light = dot(col, vec3(0.3, 0.6, 0.1));
	float weight = mix(0.45, 1.0, smoothstep(0.0, 0.12, light)) * mix(1.0, 0.25, smoothstep(0.35, 0.95, light));
	COLOR = vec4(max(col + speck * strength * weight, vec3(0.0)), 1.0);
}
