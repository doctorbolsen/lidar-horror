shader_type spatial;
// The entity: skin grown in a tank, from more than one person. Pale and drowned, wet in
// places, in patches that do not match, and darker at the hands, feet and mouth. The mesh carries its rest position in the UVs, so
// the pattern stays put while it moves. See tools/make_entity.py.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float fury = 0.0;
uniform float frost = 0.0; // 1 when it has been chilled: rimed all over
varying vec3 rest;
varying vec3 facing;

void vertex() {
	rest = vec3(UV, UV2.x);
	facing = abs(NORMAL);
}

float grain(vec3 p) {
	vec3 w = facing / (facing.x + facing.y + facing.z);
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
}

float smooth_grain(vec3 p) {
	vec3 w = facing / (facing.x + facing.y + facing.z);
	return textureLod(noise_tex, p.zy, 3.5).r * w.x + textureLod(noise_tex, p.xz, 3.5).r * w.y + textureLod(noise_tex, p.xy, 3.5).r * w.z;
}

// Everything below is measured in metres on the resting body.
vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float bumps(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i).x, hash3(i + vec3(1, 0, 0)).x, f.x), mix(hash3(i + vec3(0, 1, 0)).x, hash3(i + vec3(1, 1, 0)).x, f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)).x, hash3(i + vec3(1, 0, 1)).x, f.x), mix(hash3(i + vec3(0, 1, 1)).x, hash3(i + vec3(1, 1, 1)).x, f.x), f.y), f.z);
}

// Distances to the nearest and second nearest of scattered points.
vec2 cells(vec3 p) {
	vec3 i = floor(p - 0.5), f = p - i;
	vec2 d = vec2(9.0);
	for (int n = 0; n < 8; n++) {
		vec3 o = vec3(float(n & 1), float((n >> 1) & 1), float(n >> 2));
		vec3 v = o + 0.2 + 0.6 * hash3(i + o) - f;
		float l = dot(v, v);
		d = l < d.x ? vec2(l, d.x) : vec2(d.x, min(d.y, l));
	}
	return sqrt(d);
}

// Ragged, unevenly sized flakes.
vec2 flakes(vec3 p) {
	vec3 bent = p + 0.016 * vec3(bumps(p * 45.0), bumps(p * 45.0 + 7.0), bumps(p * 45.0 + 13.0)) + 0.004 * bumps(p * 190.0);
	return cells(bent * vec3(150.0, 115.0, 150.0));
}

// Where the skin has dried out and is coming away.
float dryness(vec3 p) {
	return smoothstep(0.50, 0.66, bumps(p * 9.0 + 4.0) * 0.65 + bumps(p * 31.0) * 0.35);
}

// Whose skin it is: 0 or 1, and how close the place is to where one person's meets another's.
// Down the face the line is the crack its head opens along (seam() in tools/make_entity.py).
vec2 donor(vec3 p) {
	float mid = p.x - 0.0045 * sin(p.y * 61.0) - 0.0028 * sin(p.y * 143.0 + 1.0);
	float body = (bumps(p * vec3(3.4, 2.3, 3.4) + 11.0) - 0.5) * 0.30 + (bumps(p * 37.0) - 0.5) * 0.02;
	float d = mix(body, mid, smoothstep(2.08, 2.14, p.y));
	return vec2(smoothstep(-0.002, 0.002, d), 1.0 - smoothstep(0.0015, 0.0075, abs(d)));
}

// The relief of the skin, in metres. `near` fades out what is too small to draw.
float relief(vec3 p, float dry, vec2 near) {
	vec3 bent = p + 0.012 * vec3(bumps(p * 38.0), bumps(p * 38.0 + 7.0), bumps(p * 38.0 + 13.0));
	// Fine wrinkles running round the limbs, and deeper, wider-spaced folds
	float fold = 1.0 - abs(2.0 * bumps(bent * vec3(28.0, 105.0, 28.0)) - 1.0);
	float wrinkle = 1.0 - abs(2.0 * bumps(bent * vec3(90.0, 300.0, 90.0)) - 1.0);
	float loose = 1.0 - 0.8 * smoothstep(2.05, 2.2, p.y); // over its face it is stretched smooth
	float h = -0.0010 * loose * fold * fold * fold * near.x - 0.0006 * wrinkle * wrinkle * near.y;
	// Dry skin splits into flakes that lift at the edges
	vec2 flake = flakes(p);
	h += dry * near.x * (0.0011 * smoothstep(0.02, 0.20, flake.y - flake.x) + 0.0007 * flake.x);
	// Pores
	h -= 0.0005 * smoothstep(0.35, 0.05, cells(p * 330.0).x) * near.y * (1.0 - 0.6 * dry);
	h += 0.0005 * bumps(p * 620.0) * near.y;
	return h;
}

void fragment() {
	float open = COLOR.r;
	float big = grain(rest * 0.9);
	float fine = grain(rest * vec3(5.0, 3.0, 5.0) + 0.3);
	vec3 rx = dFdx(rest), ry = dFdy(rest);
	float pixel = max(length(rx), length(ry));
	vec2 near = 1.0 - smoothstep(vec2(0.003, 0.0010), vec2(0.010, 0.0035), vec2(pixel));
	// Black fluid has run from the mouth, down the chest
	float run = texture(noise_tex, vec2((rest.x + 0.05 * bumps(rest * vec3(5.0, 8.0, 5.0)) + 0.012 * bumps(rest * 40.0)) * 3.1 + 0.2, rest.y * 0.16)).r;
	float front = smoothstep(0.03, -0.03, rest.z + 0.02);
	float drip = front * smoothstep(1.45, 2.05, rest.y) * smoothstep(0.11, 0.02, abs(rest.x)) * smoothstep(2.20, 2.05, rest.y) * 0.8;
	float rot = smoothstep(0.38, 0.72, COLOR.g + (big - 0.5) * 0.9 + (bumps(rest * 60.0) - 0.5) * 0.35);
	rot = max(rot, smoothstep(0.48, 0.66, run + drip * 0.30 - 0.18) * smoothstep(0.0, 0.3, drip));
	float bone = COLOR.b;
	float dry = dryness(rest) * (1.0 - rot) * (1.0 - bone) * mix(0.55, 0.10, smoothstep(2.0, 2.2, rest.y)); // the face is taut and whole
	vec2 whose = donor(rest);
	float vein = 1.0 - smoothstep(0.002, 0.016, abs(smooth_grain(rest * vec3(2.6, 1.5, 2.6) + 0.71) - 0.5));
	float height = relief(rest, dry, near);
	// Skin: blotched, bruised, and grey where it has died
	float blotch = bumps(rest * 17.0 + 2.0) * 0.6 + bumps(rest * 55.0) * 0.4;
	vec3 skin = mix(vec3(0.185, 0.172, 0.155), vec3(0.345, 0.32, 0.275), smoothstep(0.25, 0.75, big * 0.45 + blotch * 0.55));
	skin = mix(skin, vec3(0.20, 0.075, 0.065), smoothstep(0.50, 0.72, fine * 0.5 + bumps(rest * 24.0 + 9.0) * 0.5) * 0.6);
	skin = mix(skin, vec3(0.055, 0.055, 0.085), vein * (0.10 + 0.40 * fury));
	skin *= mix(vec3(0.74, 0.70, 0.74), vec3(1.10, 1.08, 1.02), whose.x);
	skin = mix(skin, vec3(0.22, 0.060, 0.055), whose.y * 0.75); // never healed
	vec2 flake = flakes(rest);
	float split = (1.0 - smoothstep(0.02, 0.16, flake.y - flake.x)) * near.x;
	skin = mix(skin, mix(vec3(0.38, 0.35, 0.29) * (0.7 + 0.5 * flake.x), vec3(0.15, 0.085, 0.065), split * 0.8), dry * 0.5);
	skin *= 1.0 + clamp(height * 420.0, -0.6, 0.2); // dirt sits in the folds
	skin *= mix(vec3(0.16, 0.07, 0.065), vec3(1.0), smoothstep(0.10, 0.85, open));
	// Inside the head: raw, ridged and dripping
	float raw = (1.0 - COLOR.a) * (1.0 - bone);
	float ridge = bumps(rest * vec3(70.0, 260.0, 90.0)) * 0.6 + bumps(rest * 420.0) * 0.4;
	vec3 meat = mix(vec3(0.012, 0.001, 0.002), vec3(0.070, 0.006, 0.006), ridge * smoothstep(0.05, 0.8, open));
	meat = mix(meat, vec3(0.11, 0.055, 0.048), 0.4 * smoothstep(0.55, 0.75, bumps(rest * 85.0 + 3.0))); // pale gristle
	vec3 col = mix(skin, vec3(0.014, 0.011, 0.011) * (0.6 + 0.9 * blotch), rot);
	col = mix(col, vec3(0.34, 0.27, 0.16) * mix(0.35, 1.0, fine) * (0.6 + 0.6 * bumps(rest * vec3(160.0, 40.0, 160.0))), bone);
	col = mix(col, meat, raw);
	float rime = frost * smoothstep(0.30, 0.62, blotch * 0.6 + fine * 0.4) * (1.0 - raw);
	col = mix(col, vec3(0.52, 0.60, 0.66) * (0.7 + 0.5 * bumps(rest * 330.0)), rime * 0.75);
	ALBEDO = col;
	// Dead skin does not shine. A few patches weep, and the rot is wet in places.
	float weep = smoothstep(0.50, 0.66, bumps(rest * 13.0 + 21.0) * 0.7 + bumps(rest * 70.0) * 0.3) * (1.0 - dry);
	float rough = mix(0.80, 0.97, dry) - 0.12 * smoothstep(0.4, 0.7, blotch);
	rough = mix(rough, 0.34 + 0.25 * bumps(rest * 240.0), weep);
	float slick = smoothstep(0.52, 0.70, bumps(rest * 34.0 + 5.0) * 0.6 + bumps(rest * 130.0) * 0.4);
	rough = mix(rough, mix(0.78, 0.24, slick), rot * (1.0 - bone));
	rough = mix(rough, 0.45 + 0.35 * fine, bone);
	rough = mix(rough, 0.16 + 0.30 * ridge, max(raw, bone * (1.0 - COLOR.a)));
	SPECULAR = mix(mix(0.16, 0.45, max(max(weep, raw), rot * slick)), 0.4, bone);
	AO = open * (1.0 + clamp(height * 260.0, -0.45, 0.0));
	AO_LIGHT_AFFECT = 0.7;
	// Tilt the surface by the relief, looked up one pixel across and one down
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	float flat_part = 1.0 - 0.6 * rot - 0.4 * bone;
	vec3 slope = sign(det) * flat_part * ((relief(rest + rx, dry, near) - height) * r1 + (relief(rest + ry, dry, near) - height) * r2);
	vec3 bent = normalize(max(abs(det), 1e-12) * NORMAL - slope);
	// Bumps too small to see still scatter the light
	ROUGHNESS = clamp(rough + 0.12 * (1.0 - near.y) * (1.0 - rot), 0.0, 1.0);
	NORMAL = bent;
	BACKLIGHT = vec3(0.045, 0.012, 0.009) * (1.0 - rot);
}
