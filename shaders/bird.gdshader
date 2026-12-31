shader_type spatial;
render_mode cull_disabled;

uniform vec3 color : source_color = vec3(0.1);

void vertex() {
	float phase = float(INSTANCE_ID) * 1.7;
	// A few beats, then a glide.
	float beat = smoothstep(-0.2, 0.5, sin(TIME * 0.7 + phase));
	VERTEX.y += (sin(TIME * 11.0 + phase * 3.0) * 0.32 * beat + 0.10) * UV.x * UV.x;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = color;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
