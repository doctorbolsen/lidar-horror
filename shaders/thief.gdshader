shader_type spatial;
// The thieves' clothes. One material does all eight: the mesh carries its rest position
// in the UVs, so that the weave stays put as they move, what each part is made of in
// UV2.y, and its colour in COLOR. See tools/make_thieves.py.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 rest;
varying flat int stuff;

const int CLOTH = 0, DENIM = 1, KNIT = 2, SKIN = 3, RUBBER = 4, METAL = 5, SKULL = 6, PLAID = 7;
const int WEBBING = 8, HAIR = 9, EYE = 10, FUR = 11, PUFFER = 12, GLASS = 13, STRIPES = 14, CANVAS = 15;

void vertex() {
	rest = vec3(UV, UV2.x);
	stuff = int(UV2.y + 0.5);
}

float line(float x, float half_wide, float soft) { // 1 on the line at 0
	return 1.0 - smoothstep(half_wide, half_wide + soft, abs(x));
}

// The lower half of a skull, printed on the bandana. x runs round the face.
float skull(vec2 p) {
	float soft = 0.0012;
	float bone = 1.0 - smoothstep(-soft, soft, length(max(abs(p - vec2(0.0, 1.592)) - vec2(0.030, 0.030), 0.0)) - 0.022);
	bone *= smoothstep(-soft, soft, length((p - vec2(sign(p.x) * 0.050, 1.586)) / vec2(0.9, 1.35)) - 0.0165); // hollow cheeks
	float nose = max(abs(p.x) * 1.7 + (p.y - 1.632), 1.609 - p.y);
	bone *= max(smoothstep(-soft, soft, nose), line(p.x, 0.0010, soft));
	float bite = 1.5795 - 3.2 * p.x * p.x; // where the teeth meet
	float teeth = step(abs(p.x), 0.036) * step(abs(p.y - bite), 0.0165);
	float gap = abs(fract(p.x / 0.0096 + (p.y > bite ? 0.5 : 0.0)) - 0.5);
	bone *= 1.0 - teeth * smoothstep(0.36, 0.44, gap);
	bone *= 1.0 - line(p.y - bite, 0.0013, soft) * step(abs(p.x), 0.040);
	return bone;
}

void fragment() {
	vec3 rx = dFdx(rest), ry = dFdy(rest);
	vec3 way = abs(cross(rx, ry));
	// Laid on from the side it faces most
	vec2 q = way.x > way.y && way.x > way.z ? rest.zy : (way.y > way.z ? rest.xz : rest.xy);
	float pixel = max(length(rx), length(ry));
	float near = 1.0 - smoothstep(0.0006, 0.0022, pixel); // a thread is about 2 mm
	float mid = 1.0 - smoothstep(0.002, 0.008, pixel);
	float big = texture(noise_tex, q * 0.9 + rest.y * 0.13).r;
	float fine = texture(noise_tex, q * 4.3 + 0.37).r;
	float grit = texture(noise_tex, q * 21.0).r;
	vec3 col = COLOR.rgb;
	float open = COLOR.a;
	float rough = 0.92, shine = 0.25, steel = 0.0;
	float height = 0.0; // metres
	float dirt = 1.0;
	// Loose cloth never hangs quite smooth
	float drape = abs(textureLod(noise_tex, vec2(q.x * 1.5 + q.y * 0.5, q.y * 0.75) + 0.2, 2.0).r - 0.5);
	drape = 0.014 * min(drape, 0.16) + 0.003 * abs(textureLod(noise_tex, q * 2.9, 2.0).r - 0.5);
	if (stuff == CLOTH || stuff == STRIPES || stuff == SKULL || stuff == PLAID) {
		height = 0.00016 * sin(q.x * 2600.0) * sin(q.y * 2600.0) * near + 0.0010 * fine * mid + drape;
		if (stuff == STRIPES) {
			col = mix(vec3(0.030), col, smoothstep(-0.12, 0.12, sin(rest.y * 190.0 + 1.5 * big)));
		} else if (stuff == SKULL) {
			float round_face = atan(rest.x, 0.02 - rest.z) * 0.086;
			float worn = smoothstep(0.30, 0.52, fine * 0.6 + grit * 0.4);
			col = mix(col, vec3(0.62, 0.60, 0.53), skull(vec2(round_face, rest.y)) * (0.45 + 0.55 * worn));
		} else if (stuff == PLAID) {
			vec2 at = q / 0.062;
			vec2 band = smoothstep(0.24, 0.26, abs(fract(at) - 0.5));
			vec2 thin = vec2(line(abs(fract(at.x) - 0.5) - 0.12, 0.018, 0.015), line(abs(fract(at.y) - 0.5) - 0.12, 0.018, 0.015));
			col = mix(vec3(0.020, 0.018, 0.022), col, (band.x + band.y) * 0.5);
			col = mix(col, vec3(0.42, 0.40, 0.36), max(thin.x, thin.y) * 0.45);
		}
	} else if (stuff == DENIM) {
		float twill = sin((q.x + q.y) * 2100.0);
		height = 0.00018 * twill * near + 0.0012 * fine * mid + drape;
		float faded = smoothstep(0.30, 0.80, big * 0.55 + fine * 0.45);
		faded = 0.6 * faded + 0.4 * smoothstep(0.02, -0.09, rest.z) * smoothstep(0.24, 0.0, abs(rest.y - 0.62)); // worn pale over the thighs
		col *= 0.62 + 0.75 * faded;
		col = mix(col, col * 1.6 + 0.03, 0.30 * near * smoothstep(0.2, 0.9, twill));
	} else if (stuff == KNIT) {
		float round_it = atan(rest.x - sign(rest.x) * 0.40 * step(0.30, abs(rest.x)), rest.z) * 0.1;
		float rib = sin(round_it * 2.0 * PI / 0.0072);
		float stitch = sin(rest.y * 1500.0 + 1.6 * rib);
		height = 0.0011 * rib * mid + 0.0004 * stitch * near;
		col *= 0.80 + 0.28 * rib * mid;
	} else if (stuff == SKIN) {
		height = 0.0005 * grit * mid;
		col *= 0.66 + 0.40 * fine;
		rough = 0.62 - 0.16 * grit;
		shine = 0.40;
		dirt = 0.6;
	} else if (stuff == RUBBER) {
		height = 0.0006 * grit * mid;
		rough = 0.50 + 0.35 * fine;
		shine = 0.45;
		col = mix(col, col * 1.7 + 0.02, 0.5 * smoothstep(0.58, 0.70, fine * 0.5 + grit * 0.5)); // scuffed
	} else if (stuff == METAL) {
		float chipped = smoothstep(0.55, 0.62, fine * 0.6 + grit * 0.4);
		bool bare = max(col.r, max(col.g, col.b)) - min(col.r, min(col.g, col.b)) < 0.06;
		steel = bare ? 0.85 : 0.85 * chipped;
		col = mix(col, bare ? col * 0.55 : vec3(0.36), chipped);
		rough = 0.30 + 0.35 * fine;
		shine = 0.5;
	} else if (stuff == WEBBING) {
		height = 0.0003 * sin(q.x * 1700.0 + q.y * 900.0) * near;
		rough = 0.70;
	} else if (stuff == HAIR) {
		float strand = texture(noise_tex, vec2(rest.x * 9.0 + rest.z * 7.0, rest.y * 1.1)).r;
		height = 0.004 * strand * mid;
		col *= 0.30 + 1.35 * strand;
		rough = 0.48;
		shine = 0.45;
		dirt = 0.2;
	} else if (stuff == EYE) {
		float out_of = length(rest.xy - vec2(sign(rest.x) * 0.0315, 1.6495));
		col = mix(col, vec3(0.35, 0.10, 0.07), 0.45 * smoothstep(0.006, 0.013, out_of + 0.004 * fine));
		col = mix(vec3(0.12, 0.10, 0.06), col, smoothstep(0.0056, 0.0064, out_of));
		col = mix(vec3(0.004), col, smoothstep(0.0024, 0.0030, out_of));
		rough = 0.06;
		shine = 0.7;
		dirt = 0.0;
	} else if (stuff == FUR) {
		height = 0.0015 * grit * mid;
		col *= 0.55 + 0.75 * texture(noise_tex, vec2(q.x * 34.0 + q.y * 9.0, q.y * 6.0)).r;
		dirt = 0.3;
	} else if (stuff == PUFFER) {
		height = 0.0016 * fine * mid;
		rough = 0.36 + 0.22 * fine;
		shine = 0.5;
		dirt = 0.7;
	} else if (stuff == GLASS) {
		rough = 0.07 + 0.12 * smoothstep(0.5, 0.7, fine);
		shine = 0.8;
		dirt = 0.0;
	} else if (stuff == CANVAS) {
		height = 0.0003 * sin(q.x * 1500.0) * sin(q.y * 1500.0) * near + 0.0012 * fine * mid + drape;
		rough = 0.85;
		col *= 0.80 + 0.40 * fine;
	}
	// A night on the ground: grime in patches, and mud from the knees down
	float grime = smoothstep(0.44, 0.80, big * 0.60 + grit * 0.40) * 0.45;
	grime = max(grime, smoothstep(0.62, 0.02, rest.y) * smoothstep(0.30, 0.68, fine * 0.4 + big * 0.4 + grit * 0.2) * 0.75);
	col = mix(col, vec3(0.075, 0.062, 0.046), grime * dirt);
	rough = mix(rough, 0.95, grime * dirt);
	col *= mix(0.42, 1.0, open);
	ALBEDO = col;
	METALLIC = steel * (1.0 - grime);
	ROUGHNESS = rough;
	SPECULAR = shine;
	AO = open;
	AO_LIGHT_AFFECT = 0.6;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 bend = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(max(abs(det), 1e-12) * NORMAL - bend);
}
