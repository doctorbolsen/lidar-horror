shader_type spatial;
// A finely divided surface pushed in and out by a height map for real, so its
// outline changes too: quilted tunnel lining, ice crust, battered walls.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.3);
uniform vec3 deep : source_color = vec3(0.1);
uniform float amount = 0.08;
uniform float scale = 0.3;
uniform float quilt = 0.0; // depth of stitched pads
uniform float ice = 0.0;
uniform float shine = 0.7;
varying float lift;
varying vec3 wpos;

float height(vec3 w, vec3 n) {
	vec3 a = abs(n);
	vec2 p = a.y > a.x && a.y > a.z ? w.xz : (a.x > a.z ? w.zy : w.xy);
	float big = textureLod(noise_tex, p * scale, 2.0).r;
	float fine = textureLod(noise_tex, p * scale * 3.1 + 0.4, 1.0).r;
	float h = (big - 0.5) * 1.4 + (fine - 0.5) * 0.5;
	h = mix(h, abs(h) * 1.6, ice); // crusts only build up
	vec2 pad = abs(sin(p * 3.14159 / 0.5));
	return h * amount + quilt * pow(pad.x * pad.y, 0.35);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 t = normalize(abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : cross(vec3(0.0, 1.0, 0.0), n));
	vec3 b = cross(n, t);
	float h = height(w, n);
	const float e = 0.05;
	vec3 bent = normalize(n - t * (height(w + t * e, n) - h) / e - b * (height(w + b * e, n) - h) / e);
	w += n * h;
	lift = h / max(amount + quilt, 0.001);
	wpos = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(bent, 0.0)).xyz);
}

void fragment() {
	float fine = texture(noise_tex, (wpos.xz + wpos.y) * 1.9).r;
	ALBEDO = mix(deep, tint, clamp(lift * 0.9 + 0.25, 0.0, 1.0)) * mix(0.8, 1.1, fine);
	ROUGHNESS = clamp(shine - ice * fine * 0.4, 0.08, 1.0);
	SPECULAR = 0.5 + ice * 0.2;
	AO = clamp(0.5 + lift, 0.3, 1.0);
	AO_LIGHT_AFFECT = 0.5;
}
