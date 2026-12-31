shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 color_dark : source_color = vec3(0.10, 0.20, 0.05);
uniform vec3 color_light : source_color = vec3(0.32, 0.45, 0.12);
uniform float sway = 0.12;
uniform float tree_height = 9.0;
uniform vec3 wind = vec3(0.0);
uniform float snow = 0.0;

varying float shade;
varying float tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	tint = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 437.58);
	float height = clamp(VERTEX.y / tree_height, 0.0, 1.2);
	float phase = TIME * 1.1 + root.x * 0.13 + root.z * 0.17;
	float gust = 1.0 + length(wind) * 0.18;
	VERTEX.x += sin(phase) * sway * gust * height * height;
	// Lean with the wind; instances are rotated, so bring it into local space.
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * wind) * 0.035 * height * height * tree_height * 0.12;
	VERTEX.z += cos(phase * 0.8) * sway * 0.6 * height * height;
	VERTEX.y += sin(TIME * 3.1 + VERTEX.x * 2.0 + VERTEX.z * 2.3) * sway * 0.2 * height;
	shade = COLOR.r;  // baked: 0 deep inside the crown, 1 at its surface
}

void fragment() {
	vec4 leaf = texture(leaf_tex, UV);
	ALBEDO = mix(color_dark, color_light, leaf.g) * mix(0.35, 1.15, shade) * mix(0.8, 1.2, tint);
	// Snow lies on the outer twigs, more on the lighter, upper leaves.
	float cover = snow * smoothstep(0.25, 0.6, leaf.g) * smoothstep(0.12, 0.75, shade);
	ALBEDO = mix(ALBEDO, vec3(0.80, 0.85, 0.92), cover);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.7;
	AO = mix(0.35, 1.0, shade);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
