shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Distant tree: one card that turns about its trunk to face the camera.

uniform sampler2D photo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);

uniform float snow = 0.0;

varying float shade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 toward = CAMERA_POSITION_WORLD - root;
	toward.y = 0.0;
	toward = length(toward) > 0.01 ? normalize(toward) : vec3(0.0, 0.0, 1.0);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), toward));
	float chance = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 437.58);
	vec3 world = root + side * VERTEX.x * size.x * (chance > 0.5 ? 1.0 : -1.0) + vec3(0.0, VERTEX.y * size.y, 0.0);
	// Rounded normals light the flat card like a solid crown.
	vec3 normal = normalize(toward * 0.6 + side * VERTEX.x * 0.12 + vec3(0.0, 0.75, 0.0));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * normal);
	shade = mix(0.85, 1.15, chance);
}

void fragment() {
	vec4 p = texture(photo, UV);
	ALBEDO = p.rgb * tint * shade;
	ALBEDO = mix(ALBEDO, vec3(0.74, 0.80, 0.88), snow * smoothstep(0.03, 0.13, p.g));
	ALPHA = p.a;
	ALPHA_SCISSOR_THRESHOLD = 0.3;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = ALBEDO * 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
