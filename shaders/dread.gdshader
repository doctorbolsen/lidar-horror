shader_type canvas_item;
// Fear: the edges of sight close in, colours split and the picture swims.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float dread = 0.0;
uniform float blood = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	float r = length(c * vec2(1.15, 1.0));
	vec2 swim = vec2(sin(TIME * 7.0 + c.y * 9.0), cos(TIME * 6.1 + c.x * 8.0)) * 0.004 * dread;
	vec2 split = c * r * 0.05 * dread * dread;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 6; i++) { // smear towards the edges, sharp in the middle
		vec2 uv = SCREEN_UV + swim - c * float(i) * 0.022 * dread * smoothstep(0.12, 0.6, r);
		col += vec3(texture(screen, uv + split).r, texture(screen, uv).g, texture(screen, uv - split).b);
	}
	col /= 6.0;
	float grey = dot(col, vec3(0.3, 0.6, 0.1));
	col = mix(col, vec3(grey), 0.5 * dread * smoothstep(0.1, 0.5, r));
	float beat = 0.03 * dread * sin(TIME * 9.0);
	float open = mix(1.05, 0.27, dread) + beat;
	col *= 1.0 - smoothstep(open * 0.45, open, r) * min(1.0, dread * 1.6);
	col += (hash(UV * 731.0 + fract(TIME)) - 0.5) * 0.07 * dread;
	col = mix(col, vec3(0.16, 0.0, 0.0) * (1.4 - r), blood);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
