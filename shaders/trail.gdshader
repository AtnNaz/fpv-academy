shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Flight path in a replay. UV.x is the moment of the flight in seconds, so the
// part to show is chosen without building the mesh again.

uniform float now = 0.0;
uniform float span = 8.0;

void vertex() {
	// The mesh is a bare line; it gets its thickness here, about the same on
	// screen from near and far.
	float away = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * clamp(away * 0.0016, 0.006, 0.2);
}

void fragment() {
	float age = now - UV.x;
	if (age < 0.0 || age > span) {
		discard;
	}
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * 0.75;
	ALPHA = 0.85 * (1.0 - smoothstep(span * 0.6, span, age));
}
