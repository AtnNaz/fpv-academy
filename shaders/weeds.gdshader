shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D light_tex : repeat_disable, filter_linear;
uniform float light_size = 180.0;
uniform vec3 sky_light = vec3(1.0);
uniform vec3 wind = vec3(0.0);
uniform float hanging = 0.0;     // ivy: fixed to its wall, no light from the ground map
varying vec3 root;
varying float height;

void vertex() {
	root = MODEL_MATRIX[3].xyz;
	height = UV2.y;
	float t = TIME * 1.7 + root.x * 0.9 + root.z * 0.6;
	float reach = height * height * (1.0 - hanging * 0.8);
	vec3 push = vec3(sin(t), 0.0, cos(t * 0.8)) * 0.035 + wind * 0.022 * (0.7 + 0.3 * sin(t * 1.7));
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push * reach;
}

void fragment() {
	vec4 leaf = texture(picture, UV);
	float tone = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 437.5);
	ALBEDO = leaf.rgb * leaf.rgb * 0.4 + leaf.rgb * 0.55;
	ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.3, 0.6, 0.1))), ALBEDO, 0.80);
	ALBEDO *= mix(0.75, 1.15, tone) * mix(0.55, 1.05, height);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.55;
	if (hanging < 0.5) {
		vec3 light = texture(light_tex, root.xz / light_size + 0.5).rgb;
		light = max(light, vec3(0.30));      // under a roof the map of the yard is black
		IRRADIANCE = vec4(light * light * 4.0 * sky_light * mix(0.55, 1.0, height), 1.0);
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
