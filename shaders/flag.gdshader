shader_type spatial;
render_mode cull_back;
// Cloth fastened at x = 0. Every colour of a flag bends by the same rule.

uniform vec3 color : source_color = vec3(1.0);

float wave(float x, float z, float t) {
	return (sin(x * 5.2 - t * 5.5 + z * 0.8) * 0.10 + sin(x * 9.1 - t * 8.3) * 0.03) * smoothstep(0.0, 1.0, x);
}

void vertex() {
	float t = TIME + MODEL_MATRIX[3].x;
	float e = 0.05;
	float slope = (wave(VERTEX.x + e, VERTEX.y, t) - wave(VERTEX.x, VERTEX.y, t)) / e;
	float side = sign(NORMAL.z);
	VERTEX.z += wave(VERTEX.x, VERTEX.y, t);
	VERTEX.y -= VERTEX.x * VERTEX.x * 0.10;
	NORMAL = normalize(vec3(-slope, 0.0, 1.0)) * side;
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	BACKLIGHT = color * 0.35;
}
