shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// A falling drop that a lidar beam happened to hit. Gone again in a moment.
// INSTANCE_CUSTOM: when that was, and how high the floor is there.
uniform float clock = 0.0;
uniform float life = 0.4;

void vertex() {
	float age = clock - INSTANCE_CUSTOM.x;
	float y = MODEL_MATRIX[3].y - age * 6.0;
	bool there = age >= 0.0 && age < life && y > INSTANCE_CUSTOM.y;
	VERTEX = VERTEX * (there ? 1.0 - age / life * 0.5 : 0.0) - vec3(0.0, age * 6.0, 0.0);
}

void fragment() {
	ALBEDO = vec3(1.0);
}
