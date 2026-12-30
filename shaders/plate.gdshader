shader_type canvas_item;
// The light lying across a steel plate that is painted already. All it does is slide a
// picture along: see tools/make_plates.py for how that is made.
uniform sampler2D sheen : repeat_enable, filter_linear;
uniform vec4 place = vec4(0.0, 0.0, 220.0, 108.0); // where the plate is, and its size
uniform float much = 0.20;

void fragment() {
	vec2 p = place.xy + UV * place.zw;
	vec4 light = texture(sheen, vec2(p.x * 0.8 + p.y * 0.35, p.y * 2.0) / vec2(1024.0, 512.0));
	COLOR = vec4(light.rgb, light.a * much);
}
