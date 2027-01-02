shader_type canvas_item;
#include "res://shaders/trail_effects.gdshaderinc"
// A player's route as on the map at the end, running on for ever, for the CUSTOMISE page.
uniform int effect = 0;
uniform vec3 ink = vec3(1.0);
uniform vec2 extent = vec2(300.0, 60.0); // in pixels
const float METRE = 15.0; // in pixels
const float SPEED = 2.6; // metres a second

float bend(float along) {
	return sin(along * 0.42) * 0.75 + sin(along * 0.17 + 1.0) * 0.55;
}

void fragment() {
	vec2 at = (UV - vec2(0.0, 0.5)) * extent / METRE;
	float head = extent.x / METRE - 1.6;
	float along = at.x + TIME * SPEED;
	float slope = bend(along + 0.05) - bend(along - 0.05);
	float off = (at.y - bend(along)) / sqrt(1.0 + slope * slope * 100.0);
	float soft = 1.2 / METRE;
	vec3 col = vec3(0.016, 0.022, 0.026);
	if (at.x < head) {
		float behind = (head - at.x) / SPEED;
		if (!draws_route(effect)) {
			col = mix(col, ink * (0.72 + 0.28 * exp(-behind * 2.0)), 1.0 - smoothstep(ROUTE - soft, ROUTE + soft, abs(off)));
		}
		if (effect > 0 && abs(off) < REACH) {
			vec4 look = trail_effect(effect, along, off / REACH, behind, TIME, ink);
			col = mix(col, look.rgb, clamp(look.a, 0.0, 1.0));
		}
	}
	float ball = length(at - vec2(head, bend(head + TIME * SPEED)));
	col = mix(col, ink, 1.0 - smoothstep(0.48 - soft, 0.48 + soft, ball));
	COLOR = vec4(col, 1.0);
}
