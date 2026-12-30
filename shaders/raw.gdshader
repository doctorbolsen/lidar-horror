shader_type spatial;
// Heavy plant: mill-scaled steel, old lagging, cast iron. Rust runs down from
// the joints, grease gathers low, and cold parts grow a rough skin of frost.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.16, 0.165, 0.17);
uniform float rust = 0.5;
uniform float metal = 0.6;
uniform float rough = 0.45;
uniform float frost = 0.0;
varying vec3 lpos;
varying vec3 lnorm;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
}

void fragment() {
	vec3 n = abs(lnorm);
	vec2 p = n.y > 0.6 ? lpos.xz : (n.x > n.z ? lpos.zy : lpos.xy);
	float big = texture(noise_tex, p * 0.23 + 0.31).r;
	float mid = texture(noise_tex, p * 0.9).r;
	float fine = texture(noise_tex, p * 3.7).r;
	float run = texture(noise_tex, vec2(p.x * 1.6, p.y * 0.10)).r; // stains run downwards
	float worn = smoothstep(0.62, 0.40, big * 0.45 + run * 0.35 + fine * 0.2 + (1.0 - rust) * 0.28);
	float grease = smoothstep(0.50, 0.68, mid * 0.6 + big * 0.4) * 0.55;
	vec3 col = paint * mix(0.65, 1.2, mid) * (1.0 - grease);
	vec3 rusty = mix(vec3(0.060, 0.026, 0.013), vec3(0.19, 0.075, 0.028), fine);
	col = mix(col, rusty, worn);
	float height = fine * 0.5 + worn * 0.7 + mid * 0.2;
	float cold = frost * smoothstep(0.38, 0.55, mid * 0.6 + big * 0.4 + (frost - 0.7) * 0.4);
	col = mix(col, vec3(0.60, 0.68, 0.72) * mix(0.55, 1.1, fine), cold);
	height += cold * (0.8 + fine);
	ALBEDO = col;
	METALLIC = metal * (1.0 - worn) * (1.0 - cold);
	ROUGHNESS = clamp(mix(rough + (fine - 0.5) * 0.35 - grease * 0.15, 0.93, max(worn, cold * 0.8)), 0.15, 1.0);
	SPECULAR = 0.45;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float amount = 0.006 * (1.0 - smoothstep(5.0, 14.0, -VERTEX.z));
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * amount);
}
