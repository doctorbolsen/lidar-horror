shader_type spatial;
render_mode cull_disabled;
// An old projection screen, and the picture thrown onto it.
uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float hang = 1.0; // how much of the sheet is out of its roller
uniform float lamp = 0.0;
uniform float sharp = 1.0;
uniform float collapse = 0.0; // 1: the whole picture has shrunk to a dot

vec3 thrown(vec2 at) {
	if (at.x < 0.0 || at.x > 1.0 || at.y < 0.0 || at.y > 1.0) {
		return vec3(0.0);
	}
	return texture(picture, at).rgb;
}

void fragment() {
	vec2 at = vec2(UV.x, UV.y * hang);
	vec2 metres = at * vec2(5.4, 2.48);
	float big = texture(noise_tex, metres * 0.13).r;
	float run = texture(noise_tex, vec2(metres.x * 0.7, metres.y * 0.05)).r;
	float cloth = 0.62 * mix(0.80, 1.08, big) * (1.0 - 0.35 * smoothstep(0.55, 0.75, run));
	float seam = smoothstep(0.012, 0.0, abs(fract(metres.x / 1.8) - 0.5) * 1.8);
	cloth *= 1.0 - 0.18 * seam;
	cloth *= 1.0 - 0.10 * smoothstep(0.02, 0.0, abs(fract(metres.y * 1.9 + 0.3) - 0.5) - 0.0); // creases from the roller
	float hem = step(at.x, 0.012) + step(0.988, at.x);
	ALBEDO = vec3(0.92, 0.90, 0.84) * mix(cloth * 0.72, 0.03, min(hem, 1.0));
	ROUGHNESS = 0.96;
	SPECULAR = 0.1;
	// Down to a line, then to a dot, which flares before it goes
	vec2 shrink = vec2(mix(1.0, 0.003, smoothstep(0.35, 1.0, collapse)), mix(1.0, 0.0075, smoothstep(0.0, 0.5, collapse)));
	vec2 q = (at - 0.5) / shrink + 0.5;
	float soft = (1.0 - sharp) * 0.012;
	vec3 pic = thrown(q);
	if (soft > 0.0) {
		pic = (pic + thrown(q + vec2(soft, 0.0)) + thrown(q - vec2(soft, 0.0)) + thrown(q + vec2(0.0, soft * 2.5)) + thrown(q - vec2(0.0, soft * 2.5))) / 5.0;
	}
	vec2 edge = smoothstep(vec2(0.0), vec2(0.012, 0.03), q) * smoothstep(vec2(0.0), vec2(0.012, 0.03), 1.0 - q);
	float gate = edge.x * edge.y;
	vec2 c = (at - 0.5) * vec2(1.0, 0.8);
	float hot = 1.0 - 0.75 * smoothstep(0.0, 0.62, length(c));
	vec3 tint = mix(vec3(1.0, 0.55, 0.22), vec3(1.0), sharp); // not warm yet
	vec3 haze = vec3(0.008, 0.017, 0.021) * hot;
	vec3 flare = vec3(0.75, 0.95, 1.0) * smoothstep(0.15, 0.7, collapse) * 1.6;
	EMISSION = FRONT_FACING ? (pic * 1.5 * mix(0.75, 1.0, hot) + haze * mix(4.0, 1.0, sharp) + flare) * gate * tint * lamp * (1.0 - hem * 0.8) * mix(0.85, 1.1, big) : vec3(0.0);
}
