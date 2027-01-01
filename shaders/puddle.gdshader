shader_type spatial;
render_mode depth_draw_never;
// Standing water. Mirrors the room using the picture from PuddleMirror.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable;
uniform float mirror_on = 0.0;
uniform mat4 mirror_view; // what the mirrored camera saw, when that picture was taken
uniform float rain = 0.0; // 1 while the sprinklers are on
uniform float rain_age = 0.0; // and for how long they have been
varying vec3 wpos;

// Rings where drops land: one in each square of a grid, now here and now there.
vec2 rings(vec2 p, float t) {
	vec2 cell = floor(p);
	float n = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5);
	float turn = t * 1.6 + n * 7.0;
	vec2 at = fract(sin(vec2(dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(113.5, 271.9))) + floor(turn) * 1.7) * 43758.5) * 0.5 + 0.25;
	vec2 to = fract(p) - at;
	float far = length(to);
	float age = fract(turn);
	return to / max(far, 0.001) * sin((far - age * 0.3) * 60.0) * smoothstep(0.07, 0.0, abs(far - age * 0.3)) * (1.0 - age);
}

void vertex() {
	if (INSTANCE_CUSTOM.z > 0.5) { // left by the sprinklers, and growing: see Deluge.size_of
		float k = clamp((rain_age - INSTANCE_CUSTOM.x) / INSTANCE_CUSTOM.y, 0.0, 1.0);
		VERTEX.xz *= k * (2.0 - k);
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	vec2 ripple = vec2(texture(noise_tex, w * 0.22 + TIME * 0.02).r, texture(noise_tex, w * 0.22 - TIME * 0.017 + 0.4).r) - 0.5;
	if (rain > 0.0 && VERTEX.z > -12.0) {
		ripple += (rings(w * 3.1, TIME) + rings(w * 3.9 + 5.3, TIME * 1.13)) * 0.35 * rain * smoothstep(-12.0, -5.0, VERTEX.z);
	}
	// Uneven shoreline.
	float edge = length(UV - 0.5) * 2.0 + (texture(noise_tex, w * 0.3).r - 0.5) * 0.5;
	float fresnel = mix(0.35, 1.0, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	vec4 there = mirror_view * vec4(wpos.x, 0.0, wpos.z, 1.0);
	vec2 at = vec2(0.5, 0.5) + vec2(0.5, -0.5) * there.xy / max(there.w, 0.001);
	vec3 mirrored = texture(mirror_tex, clamp(at + ripple * 0.02, 0.001, 0.999)).rgb;
	ALBEDO = vec3(0.02, 0.024, 0.028);
	ROUGHNESS = mix(0.06, 0.24, rain); // or every ring would glitter
	SPECULAR = 0.6;
	EMISSION = mirrored * fresnel * mirror_on;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(ripple.x, 0.0, ripple.y, 0.0)).xyz * 0.25);
	ALPHA = (1.0 - smoothstep(0.75, 0.95, edge)) * 0.92;
}
