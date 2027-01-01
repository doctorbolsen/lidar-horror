shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, specular_disabled, fog_disabled;
// Water from the sprinklers. Every instance is one drop, over and over: it leaves the
// sprinkler, falls to its own spot in the cell, and splashes there. It adds light and
// nothing else, so in the dark there is nothing to see of it.
// INSTANCE_CUSTOM: where it lands (x, z from -1 to 1), when, and its rank. The far away
// cells only have drops of a low rank.
uniform float clock = 0.0;
uniform float share = 1.0;
uniform float off = 1e9; // no drop sets out after this on the clock...
uniform float on_again = 1e9; // ...until this
instance uniform float top = 2.9;
instance uniform float bottom = 0.0;
instance uniform float late = 0.0;
varying float thin; // what is left of its light where it is drawn wider than it is
varying float splash;

const float SPLASH = 0.13; // seconds
const vec2 HEAD = vec2(0.95); // as in Deluge

float density(float d) {
	return d < 9.0 ? mix(1.0, 0.45, clamp((d - 5.0) / 4.0, 0.0, 1.0)) : mix(0.45, 0.10, clamp((d - 9.0) / 11.0, 0.0, 1.0)) * (1.0 - smoothstep(34.0, 45.0, d));
}

void vertex() {
	float rank = INSTANCE_CUSTOM.w;
	float speed = 5.6 + 1.6 * fract(rank * 571.3);
	float fall = (top - bottom) / speed;
	float turns = max(0.0, clock - late) / (fall + SPLASH) + INSTANCE_CUSTOM.z;
	float age = fract(turns) * (fall + SPLASH);
	// It spreads out on the way down, quickly at first
	vec2 way = INSTANCE_CUSTOM.xy * 1.95 - HEAD;
	float gone = min(age, fall) * speed;
	float out_by = 1.0 - exp(-gone * 1.1);
	vec3 p = vec3(HEAD.x + way.x * out_by, top - gone, HEAD.y + way.y * out_by);
	vec3 dir = normalize(vec3(way.x * 1.1 * exp(-gone * 1.1), -1.0, way.y * 1.1 * exp(-gone * 1.1)));
	vec3 at = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	dir = mat3(MODEL_MATRIX) * dir;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float d = length(to_eye);
	splash = age > fall ? (age - fall) / SPLASH : -1.0;
	vec3 side;
	float real = 0.0035;
	float wide = max(real, d * 0.0011); // never thinner than about a pixel
	float tall = 0.13 + 0.12 * fract(rank * 91.7);
	thin = real / wide;
	if (splash >= 0.0) {
		side = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye));
		dir = vec3(0.0, 1.0, 0.0);
		wide = 0.05 + 0.09 * splash;
		tall = 0.05 + 0.03 * splash;
		at.y += tall * 0.5;
		thin = 0.5 * (1.0 - splash);
	} else {
		side = normalize(cross(dir, to_eye));
	}
	// Each goes out on its own as you get further away, and the nearest before they fill the view
	float room = density(d) * share;
	thin *= smoothstep(0.0, 0.05, room - rank) * smoothstep(0.35, 0.8, d) * exp(-d * 0.03);
	float set_out = clock - age;
	bool there = turns >= 1.0 && (set_out < off || set_out > on_again) && thin > 0.002;
	vec3 w = at + side * VERTEX.x * wide + dir * VERTEX.y * tall;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(there ? w : at, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = vec3(0.80, 0.88, 0.92);
	ROUGHNESS = 1.0;
	float a;
	if (splash >= 0.0) { // a little crown
		vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
		a = smoothstep(0.28, 0.0, abs(q.y - (0.25 + 0.65 * q.x * q.x))) * step(0.35, fract(UV.x * 4.5 + 0.2)) * (1.0 - q.x * q.x);
	} else {
		float x = UV.x * 2.0 - 1.0;
		a = (1.0 - x * x) * smoothstep(0.0, 0.45, UV.y) * smoothstep(1.0, 0.8, UV.y);
	}
	ALPHA = a * thin;
}

// Drops have no side to speak of: they pass light on, most of it straight ahead.
void light() {
	float through = pow(max(dot(-LIGHT, VIEW), 0.0), 6.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.30 + 1.1 * through);
}
