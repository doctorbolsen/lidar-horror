// What the trail effects look like, wherever a route is drawn: on the map at the end, and in
// the little picture of it on the CUSTOMISE page. They lie over the route, which is drawn
// anyway, in a band REACH metres to either side of it.

const float REACH = 1.1;
const float ROUTE = 0.17; // how far the route itself goes to either side
const int GLOW = 1;
const int FADE = 2;
uniform float breath = 1.0; // the slow fade, as on the names: see NameTag

// Is the route left to the effect? Those are in Recap.INSTEAD as well.
bool draws_route(int effect) {
	return effect == FADE;
}

// effect: its place in Profiles.trails, where 0 is none at all
// along:  metres from where the route began
// across: -1 to 1, from one edge of the band to the other
// behind: seconds since the player's dot went by
// now:    seconds, for anything that moves. Nothing may flash three times a second or more
// ink:    the player's colour
vec4 trail_effect(int effect, float along, float across, float behind, float now, vec3 ink) {
	// A new one goes here:  if (effect == 3) { return vec4(colour, how solid); }
	float off = abs(across) * REACH;
	if (effect == GLOW) {
		// White hot where the route runs, and a light round it that drifts along
		float drift = 0.85 + 0.15 * sin(along * 0.9 - now * 1.6);
		float halo = pow(max(0.0, 1.0 - abs(across)), 2.0) * 0.55 * drift;
		float core = 1.0 - smoothstep(0.0, ROUTE * 1.3, off);
		halo *= 1.0 + 0.5 * exp(-behind * 2.0);
		return vec4(mix(ink, vec3(1.0), 0.7 * core), max(halo, core * 0.9));
	}
	if (effect == FADE) {
		float soft = fwidth(off);
		float there = 1.0 - smoothstep(ROUTE - soft, ROUTE + soft, off);
		return vec4(ink * sqrt(1.0 + 0.8 * exp(-behind * 2.0)), there * breath);
	}
	return vec4(0.0);
}
