shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Weathered surface with real textures and light worked out in Blender. The light map
// holds the sky and everything that bounces; the sun itself is the engine's.

uniform sampler2D color_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D light_tex : repeat_disable, filter_linear;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float metres = 4.0;                  // what one repeat of the textures covers
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 sky_light = vec3(1.0);          // by weather
uniform float bump = 1.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV / metres;
	// A second, larger copy in places hides the repetition.
	vec2 far_uv = uv * 0.587 + vec2(0.37, 0.11);
	vec3 patches = texture(noise_tex, vec2(world.x + world.y * 0.7, world.z + world.y) * 0.021).rgb;
	float other = smoothstep(0.44, 0.60, patches.g);
	vec3 color = mix(texture(color_tex, uv).rgb, texture(color_tex, far_uv).rgb, other * 0.75);
	vec3 orm = texture(rough_tex, uv).rgb;
	color = mix(vec3(dot(color, vec3(0.3, 0.6, 0.1))), color, 0.74);
	ALBEDO = color * tint * mix(0.80, 1.10, patches.r);
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	SPECULAR = 0.35;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = bump * (1.0 - 0.5 * other);
	vec3 light = texture(light_tex, UV2).rgb;
	light *= light * 4.0;
	// A camera opens up in the dark; so do these rooms.
	light *= 1.0 + 2.9 * exp(-dot(light, vec3(2.2)));
	IRRADIANCE = vec4(light * sky_light * mix(0.6, 1.0, orm.r), 1.0);
	// Reflections of the open sky do not belong in a dark room.
	float open = clamp(dot(light, vec3(0.45)), 0.0, 1.0);
	RADIANCE = vec4(light * sky_light * 0.6, 1.0 - open);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
