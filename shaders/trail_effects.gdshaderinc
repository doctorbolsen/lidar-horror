// What the trail effects look like, wherever a route is drawn: on the map at the end, and in
// the little picture of it on the CUSTOMISE page. They lie over the route, which is drawn
// anyway, in a band REACH metres to either side of it.

const float REACH = 1.1;
const float ROUTE = 0.17; // how far the route itself goes to either side

// effect: its place in Profiles.trails, where 0 is none at all
// along:  metres from where the route began
// across: -1 to 1, from one edge of the band to the other
// behind: seconds since the player's dot went by
// now:    seconds, for anything that moves. Nothing may flash three times a second or more
// ink:    the player's colour
vec4 trail_effect(int effect, float along, float across, float behind, float now, vec3 ink) {
	// A new one goes here:  if (effect == 1) { return vec4(colour, how solid); }
	return vec4(0.0);
}
