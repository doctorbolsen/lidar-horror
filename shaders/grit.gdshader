shader_type spatial;
// Everything made of metal or paint: scratched, chipped to the steel along its
// edges, dirty near the floor, and nowhere evenly shiny.
// Kit's boxes say how far each point is from an edge: UV is the place on the face
// and UV2 half its size, both in metres. Anything else leaves UV2 at zero.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.24, 0.26, 0.27);
uniform float rough = 0.5;
uniform float bare = 0.0; // 1 for unpainted steel
uniform float wear = 1.0; // 0 for wood, card and cloth
uniform float still = 0.0; // 1 for what never moves: wear then differs from place to place
uniform float stripes_below = -100.0; // local height
varying vec3 lpos;
varying vec3 lnorm;
varying float ground; // height above the floor
varying flat vec2 vary;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	vary = still * fract(MODEL_MATRIX[3].xz * vec2(0.137, 0.173));
}

void fragment() {
	vec3 n = abs(lnorm);
	bool level = n.y > max(n.x, n.z);
	vec2 at = level ? lpos.xz : (n.x > n.z ? lpos.zy : lpos.xy);
	vec2 p = at + vary * 7.0;
	float big = texture(noise_tex, p * 0.31 + 0.17).r;
	float fine = texture(noise_tex, p * 2.3).r;
	float brushed = texture(noise_tex, p.yx * vec2(9.0, 0.45) + big * 0.12).r;
	float drip = level ? 0.0 : texture(noise_tex, vec2(p.x * 2.6, p.y * 0.22)).r;

	float edge = 0.0;
	if (UV2.x > 0.0) {
		vec2 left = UV2 - abs(UV);
		float width = clamp(min(UV2.x, UV2.y) * 0.22, 0.002, 0.022);
		edge = 1.0 - smoothstep(0.0, width, min(left.x, left.y));
	}
	float chip = smoothstep(0.665, 0.715, fine * 0.58 + big * 0.32 + edge * 0.18) * wear;
	chip = max(chip, smoothstep(0.72, 0.76, brushed * 0.75 + fine * 0.25) * 0.4 * wear);
	float rust = smoothstep(0.55, 0.74, big * 0.65 + fine * 0.35);
	float low = still * smoothstep(0.75, 0.0, ground) * (level ? 0.4 : 1.0);
	float dirt = clamp(smoothstep(0.58, 0.80, drip * 0.7 + big * 0.3) * mix(0.34, 0.2, bare) + low * (0.35 + fine * 0.7) + smoothstep(0.54, 0.76, big) * 0.3, 0.0, 0.85);

	vec3 coat = paint;
	if (lpos.y < stripes_below) {
		coat = fract((at.x + at.y) * 2.5) < 0.5 ? vec3(0.30, 0.21, 0.04) : vec3(0.025);
	}
	vec3 steel = mix(vec3(0.17, 0.17, 0.165), vec3(0.115, 0.058, 0.032), rust);
	vec3 painted = mix(coat * mix(0.70, 1.10, big), mix(steel, vec3(0.15), 0.4), chip);
	vec3 raw = mix(coat * mix(0.62, 1.0, brushed), steel, rust * 0.45 * wear);
	raw = mix(raw, coat * 1.25, edge * 0.45);
	vec3 col = mix(painted, raw, bare);
	ALBEDO = mix(col, col * vec3(0.24, 0.225, 0.205) + 0.005, dirt);
	METALLIC = mix(chip * 0.65, 0.55 * (1.0 - rust * 0.6), bare) * (1.0 - dirt * 0.7);
	float dull = mix(rough + 0.22 + (fine - 0.5) * 0.5, 0.40 + (brushed - 0.5) * 0.6 + rust * 0.35, max(bare, chip * 0.7));
	ROUGHNESS = clamp(mix(dull, 0.92, dirt), 0.32, 1.0);
	SPECULAR = 0.4;
	AO = 1.0 - dirt * 0.3;
	// Dents and the lip of the chipped paint, faded out with distance
	float height = fine * 0.35 + brushed * 0.25 * max(bare, 0.3) + big * 0.8 - chip * (1.0 - bare) * 0.7;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float amount = 0.0026 * (1.0 - smoothstep(3.0, 9.0, -VERTEX.z));
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * amount);
}
