shader_type spatial;
// The lining of the maintenance tunnels: ribbed steel, rusting; concrete, old lagging.
// All of it goes by where it is in the world, so no two stretches look the same.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.2);
uniform float metal = 0.5;
uniform float rust = 0.6;
uniform float rough = 0.5;
uniform float ribbed = 0.0; // 1: corrugated sheets, riveted at the seams
uniform float wrapped = 0.0; // 1: cloth wound round a pipe
uniform float trodden = 0.0; // 1: what you crawl on
uniform float ground = -9.0; // height of the floor
uniform float water = -100.0; // and of the water
varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(wnorm);
	bool level = n.y > 0.72;
	vec2 p = level ? wpos.xz : vec2(n.x > n.z ? wpos.z : wpos.x, wpos.y - ground);
	float h = wpos.y - ground;
	float close = 1.0 - smoothstep(3.0, 9.0, -VERTEX.z);
	float big = texture(noise_tex, p * 0.19 + 0.31).r;
	float mid = texture(noise_tex, p * 0.83).r;
	float fine = texture(noise_tex, p * 3.9).r;
	float run = level ? mid : texture(noise_tex, vec2(p.x * 1.9, p.y * 0.16)).r;
	float height = (fine * 0.40 + mid * 0.25) * (level && trodden < 0.5 ? 0.45 : 1.0);

	// Seams every metre, half way between the ribs, with a row of rivets on either side
	float seam = 0.0;
	if (ribbed > 0.0) {
		float along = abs(fract(p.x) - 0.5);
		seam = 1.0 - smoothstep(0.004, 0.010, along);
		if (!level) {
			height += ribbed * (0.5 + 0.5 * cos(p.x * 31.416)) * smoothstep(0.03, 0.06, along) * smoothstep(0.28, 0.34, h) * 3.6;
		}
		vec2 to = vec2(along - 0.034, (fract(p.y / 0.11) - 0.5) * 0.11);
		height += (1.0 - smoothstep(0.007, 0.014, length(to))) * 2.6 * close;
		height -= seam * 1.5;
	}
	if (wrapped > 0.0) { // wound on at a slant
		float turns = fract((wpos.x + wpos.z) * 9.0 + h * 3.0);
		height += abs(turns - 0.5) * 1.6;
		seam = smoothstep(0.40, 0.5, abs(turns - 0.5)) * 0.5;
	}

	float eaten = smoothstep(0.66, 0.40, big * 0.42 + run * 0.40 + fine * 0.18 + (1.0 - rust) * 0.30 - seam * 0.05 - smoothstep(0.30, 0.0, h) * 0.07);
	vec3 col = paint * mix(0.60, 1.20, mid);
	vec3 rusty = mix(vec3(0.050, 0.022, 0.012), vec3(0.20, 0.078, 0.030), fine * fine * 1.5);
	col = mix(col, rusty, eaten);
	height += eaten * 0.6;
	// Dirt: runs down from the roof, lies along the foot of the walls, and is thick on
	// the floor except where knees have gone
	float dirt = smoothstep(0.50, 0.72, run * 0.7 + big * 0.3) * 0.55 + smoothstep(0.24, 0.0, h) * 0.45 * (1.0 - trodden);
	dirt = mix(dirt, 0.35 + smoothstep(0.38, 0.62, big * 0.5 + mid * 0.5) * 0.6, trodden);
	dirt = clamp(max(dirt, seam * 0.8), 0.0, 0.92);
	col *= mix(vec3(1.0), vec3(0.20, 0.175, 0.15), dirt);
	// Oil and seepage on the floor, which the lamps catch
	float film = trodden * smoothstep(0.52, 0.60, big * 0.6 + mid * 0.4);
	// What the water has reached stays dark and slick, with a line of scum at the top
	float wet = 1.0 - smoothstep(0.0, 0.07 + mid * 0.06, wpos.y - water);
	float scum = smoothstep(0.03, 0.0, abs(wpos.y - water - 0.015 - mid * 0.02)) * step(-50.0, water);
	col = mix(col, col * 0.5, wet);
	col = mix(col, vec3(0.13, 0.11, 0.07), scum * 0.5);
	wet = max(wet, film);

	ALBEDO = col;
	METALLIC = metal * (1.0 - eaten) * (1.0 - dirt * 0.8);
	float dull = mix(rough + (fine - 0.5) * 0.4, 0.92, max(eaten, dirt * 0.8));
	ROUGHNESS = clamp(mix(dull, 0.16 + fine * 0.12, wet * 0.9), 0.1, 1.0);
	SPECULAR = 0.45;
	height *= 1.0 - film * 0.8;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float amount = 0.007 * (1.0 - smoothstep(4.0, 12.0, -VERTEX.z));
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * amount);
}
