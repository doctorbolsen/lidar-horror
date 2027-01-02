shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/trail_effects.gdshaderinc"
// A player's trail effect on the lidar map, over their route. UV.x is when each part was
// reached, UV.y is 1 in the tunnels; UV2 is how far along the route it is, and which side of it.
uniform int effect = 0;
uniform vec3 ink = vec3(1.0);
uniform float clock = 0.0;
uniform float pace = 1.0;

void fragment() {
	if (UV.x > clock) {
		discard;
	}
	vec4 look = trail_effect(effect, UV2.x, UV2.y, (clock - UV.x) / pace, TIME, ink);
	look.rgb *= mix(1.0, 0.7, UV.y);
	ALBEDO = look.rgb * look.rgb; // as bright as the routes: see recap_lines
	ALPHA = clamp(look.a, 0.0, 1.0);
}
