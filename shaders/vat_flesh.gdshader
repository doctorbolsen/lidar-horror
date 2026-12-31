shader_type spatial;
// What floats in the tanks of the cloning chamber. The fluid between the glass and each
// point is worked out here, so that things sink into the murk towards the back, and so is
// the lamp under the tank: neither costs a light. See tools/make_clones.py for the UVs.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 murk : source_color = vec3(0.20, 0.23, 0.11);
uniform vec3 skin : source_color = vec3(0.42, 0.37, 0.30);
uniform float thick = 2.0; // how much of the murk there is, per metre
uniform float glow = 0.0; // the lamp below
uniform float round = 0.46; // radius of the tank
uniform float level = 9.0; // how high the fluid stands
uniform float grow = 1.0; // 0 is a knot of nothing, 1 the whole body
uniform vec3 middle = vec3(0.0); // where it grows from
uniform float drift = 0.0; // how much it stirs
uniform float raw = 0.0; // 1 where the skin has not closed yet
varying vec3 at;
varying vec3 rest;
varying vec3 eye;
varying vec3 way;
varying float done;

void vertex() {
	rest = VERTEX;
	done = 1.0;
	if (grow < 1.0) {
		vec3 bone = vec3(UV, UV2.x);
		float out_there = UV2.y * 0.62;
		done = smoothstep(out_there, out_there + 0.38, grow);
		// The bones reach out from the middle, and the flesh fills in along them
		float reach = mix(0.10, 1.0, smoothstep(0.0, 1.0, min(1.0, done * 1.25)));
		float fat = mix(0.10, 1.0, done * done);
		VERTEX = middle + (bone - middle) * reach + (VERTEX - bone) * fat;
	}
	VERTEX.x += drift * 0.010 * sin(TIME * 0.7 + VERTEX.y * 2.0);
	VERTEX.z += drift * 0.008 * sin(TIME * 0.53 + VERTEX.y * 2.6);
	at = VERTEX;
	way = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 w = abs(way) / (abs(way.x) + abs(way.y) + abs(way.z));
	float big = texture(noise_tex, rest.zy * 1.7).r * w.x + texture(noise_tex, rest.xz * 1.7).r * w.y + texture(noise_tex, rest.xy * 1.7).r * w.z;
	float fine = texture(noise_tex, rest.zy * 9.0).r * w.x + texture(noise_tex, rest.xz * 9.0).r * w.y + texture(noise_tex, rest.xy * 9.0).r * w.z;
	float vein = 1.0 - smoothstep(0.0, 0.045, abs(big * 0.7 + fine * 0.3 - 0.5));
	float open = max(raw, 1.0 - smoothstep(0.75, 1.0, done));
	vec3 flesh = skin * mix(0.62, 1.15, big) * mix(0.80, 1.1, fine);
	flesh = mix(flesh, flesh * vec3(0.52, 0.42, 0.55), vein * (0.35 + 0.45 * open));
	flesh = mix(flesh, flesh * vec3(0.95, 0.52, 0.42), open * 0.65);
	// How far the light has come through the fluid
	vec3 d = normalize(at - eye);
	float a = max(dot(d.xz, d.xz), 1e-4);
	float b = dot(at.xz, d.xz);
	float c = dot(at.xz, at.xz) - round * round;
	float far = (b + sqrt(max(b * b - a * c, 0.0))) / a;
	float fog = (1.0 - exp(-thick * far)) * step(at.y, level);
	ALBEDO = mix(flesh, murk, fog);
	ROUGHNESS = mix(0.38, 0.9, max(fog, fine * 0.5));
	SPECULAR = 0.4 * (1.0 - fog);
	// From below, and a little from behind; it wraps round, as the body lets some through
	float under = 0.5 - 0.5 * way.y;
	float rim = pow(1.0 - clamp(dot(normalize(way), -d), 0.0, 1.0), 2.0);
	float height = exp(-max(at.y, 0.0) * 0.55);
	EMISSION = glow * height * mix(flesh * vec3(1.0, 0.95, 0.62) * (0.05 + 0.95 * under * under * under + 0.65 * rim) * mix(0.7, 1.25, fine), murk * 1.15, fog);
}
