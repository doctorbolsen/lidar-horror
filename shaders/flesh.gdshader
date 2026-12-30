shader_type spatial;
// The entity: thin, bloodless skin with veins, rotting to wet black at the hands,
// feet, mouth and eye sockets. The mesh carries its rest position in the UVs, so
// the pattern stays put while it moves. See tools/make_entity.py.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float fury = 0.0;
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

void fragment() {
	float open = COLOR.r;
	float big = grain(rest * 0.9);
	float fine = grain(rest * vec3(5.0, 3.0, 5.0) + 0.3);
	// Black fluid has run from the eyes and mouth, down the chest
	float run = texture(noise_tex, vec2(rest.x * 3.1 + 0.2, rest.y * 0.16)).r;
	float front = smoothstep(0.03, -0.03, rest.z + 0.02);
	float drip = front * smoothstep(1.25, 1.95, rest.y) * smoothstep(0.13, 0.03, abs(rest.x)) * smoothstep(2.41, 2.36, rest.y);
	float rot = smoothstep(0.38, 0.72, COLOR.g + (big - 0.5) * 0.9);
	rot = max(rot, smoothstep(0.50, 0.60, run + drip * 0.30 - 0.18) * smoothstep(0.0, 0.3, drip));
	float vein = 1.0 - smoothstep(0.004, 0.022, abs(smooth_grain(rest * vec3(2.6, 1.5, 2.6) + 0.71) - 0.5));
	vec3 skin = mix(vec3(0.17, 0.165, 0.16), vec3(0.42, 0.40, 0.365), smoothstep(0.3, 0.7, big * 0.7 + fine * 0.3));
	skin = mix(skin, vec3(0.20, 0.09, 0.09), smoothstep(0.5, 0.72, fine) * 0.45);
	skin = mix(skin, vec3(0.07, 0.07, 0.11), vein * (0.28 + 0.45 * fury));
	skin *= mix(vec3(0.16, 0.07, 0.065), vec3(1.0), smoothstep(0.10, 0.85, open));
	vec3 col = mix(skin, vec3(0.012, 0.010, 0.011), rot);
	col = mix(col, vec3(0.42, 0.35, 0.23) * mix(0.4, 1.0, fine), COLOR.b);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.34, 0.62, fine), 0.16, rot * (1.0 - COLOR.b));
	SPECULAR = 0.5;
	AO = open;
	AO_LIGHT_AFFECT = 0.7;
	// Creases in the skin
	float height = fine * 0.0030 + vein * 0.0004;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(max(abs(det), 1e-9) * NORMAL - slope);
	BACKLIGHT = vec3(0.10, 0.025, 0.02) * (1.0 - rot);
}
