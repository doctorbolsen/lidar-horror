shader_type canvas_item;
// Fear: the edges of sight close in, colours split and the picture swims.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float dread = 0.0;
uniform float blood = 0.0;
uniform float tunnel = 0.8; // how much of your sight it takes at the very worst

void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	float r = length(c * vec2(1.15, 1.0));
	vec2 swim = vec2(sin(TIME * 7.0 + c.y * 9.0), cos(TIME * 6.1 + c.x * 8.0)) * 0.0026 * dread;
	vec2 split = c * r * 0.032 * dread * dread;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 6; i++) { // smear towards the edges, sharp in the middle
		vec2 uv = SCREEN_UV + swim - c * float(i) * 0.013 * dread * smoothstep(0.12, 0.6, r);
		col += vec3(texture(screen, uv + split).r, texture(screen, uv).g, texture(screen, uv - split).b);
	}
	col /= 6.0;
	float grey = dot(col, vec3(0.3, 0.6, 0.1));
	col = mix(col, vec3(grey), 0.4 * dread * smoothstep(0.1, 0.5, r));
	float beat = 0.022 * dread * sin(TIME * 9.0);
	float open = mix(1.10, 1.10 - 0.80 * tunnel, dread) + beat;
	col *= 1.0 - smoothstep(open * 0.45, open, r) * min(1.0, dread * 1.5) * 0.94;
	col = mix(col, vec3(0.16, 0.0, 0.0) * (1.4 - r), blood);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
