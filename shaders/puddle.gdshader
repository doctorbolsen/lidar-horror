shader_type spatial;
render_mode depth_draw_never;
// Standing water. Mirrors the room using the picture from PuddleMirror.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror_on = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	vec2 ripple = vec2(texture(noise_tex, w * 0.22 + TIME * 0.02).r, texture(noise_tex, w * 0.22 - TIME * 0.017 + 0.4).r) - 0.5;
	// Uneven shoreline.
	float edge = length(UV - 0.5) * 2.0 + (texture(noise_tex, w * 0.3).r - 0.5) * 0.5;
	float fresnel = mix(0.35, 1.0, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	vec3 mirrored = texture(mirror_tex, clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + ripple * 0.02, 0.001, 0.999)).rgb;
	ALBEDO = vec3(0.02, 0.024, 0.028);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	EMISSION = mirrored * fresnel * mirror_on;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(ripple.x, 0.0, ripple.y, 0.0)).xyz * 0.25);
	ALPHA = (1.0 - smoothstep(0.75, 0.95, edge)) * 0.92;
}
