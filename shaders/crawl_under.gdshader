shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The view through the water in the maintenance tunnels. Drawn over the whole picture, but
// only where the eye itself is under: half way in, you see its edge across the glass.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float surface = -100.0;
uniform float lit = 1.0; // the lamps close by

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 ray = normalize(v.xyz / v.w);
	vec3 way = mat3(INV_VIEW_MATRIX) * ray;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 glass = eye + way * 0.055 / max(-ray.z, 0.1);
	float lap = sin(dot(glass.xz, vec2(31.0, 23.0)) + TIME * 1.9) * 0.0025;
	float below = surface + lap - glass.y;
	if (below < -0.003) {
		discard;
	}
	vec2 sway = vec2(texture(noise_tex, SCREEN_UV * 0.35 + TIME * 0.017).r, texture(noise_tex, SCREEN_UV * 0.35 - TIME * 0.021).r) - 0.5;
	vec2 at = clamp(SCREEN_UV + sway * 0.05, 0.002, 0.998);
	vec4 d = INV_PROJECTION_MATRIX * vec4(at * 2.0 - 1.0, texture(depth_tex, at).r, 1.0);
	float far = min(length(d.xyz / d.w), 50.0);
	vec3 seen = textureLod(screen_tex, at, 0.0).rgb;
	// Looking up: the underside of the surface, which shows little more than a sheen
	if (way.y > 0.001) {
		float up = max(surface - eye.y, 0.0) / way.y;
		if (up < far) {
			vec3 hit = eye + way * up;
			float sheen = texture(noise_tex, hit.xz * 1.9 + sway * 0.6 + TIME * 0.02).r;
			seen = seen * 0.45 + vec3(0.11, 0.0030, 0.0008) * smoothstep(0.35, 0.80, sheen) * lit;
			far = up;
		}
	}
	float drift = texture(noise_tex, SCREEN_UV * vec2(0.9, 0.5) + vec2(TIME * 0.008, TIME * -0.012) + way.xz * 0.2).r;
	vec3 murk = vec3(0.050, 0.0026, 0.0010) * (0.25 + 0.75 * lit) * mix(0.55, 1.35, drift);
	vec3 through = exp(-far * vec3(0.62, 1.1, 1.25));
	vec3 col = seen * through + murk * (1.0 - through.r);
	col *= 1.0 - dot(SCREEN_UV - 0.5, SCREEN_UV - 0.5) * 0.9;
	float lip = 1.0 - smoothstep(0.0, 0.004, abs(below));
	ALBEDO = mix(col, col * 0.3 + vec3(0.05, 0.004, 0.002) * lit, lip);
	ALPHA = smoothstep(-0.003, 0.0, below);
}
