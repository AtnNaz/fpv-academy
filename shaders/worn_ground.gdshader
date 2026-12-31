shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Overgrown ground of the detailed maps: moss and leaves, bare earth where people and
// machines went. splat r = bare, b = built over.

uniform sampler2D moss_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D splat_tex : repeat_disable, filter_linear_mipmap;
uniform sampler2D light_tex : repeat_disable, filter_linear;
uniform float terrain_size = 512.0;
uniform float light_size = 180.0;
uniform vec3 sky_light = vec3(1.0);
varying vec3 world;
varying vec3 world_up;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = NORMAL;
	TANGENT = normalize(cross(vec3(0.0, 0.0, -1.0), NORMAL));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

vec3 twice(sampler2D t, vec2 p, float other) {
	return mix(texture(t, p / 4.0).rgb, texture(t, vec2(p.y, -p.x) / 7.3 + 0.21).rgb, other);
}

void fragment() {
	vec2 p = world.xz;
	vec3 broad = texture(noise_tex, p * 0.011).rgb;
	vec3 medium = texture(noise_tex, p * 0.06).rgb;
	float other = smoothstep(0.40, 0.62, medium.g);
	vec3 splat = texture(splat_tex, p / terrain_size + 0.5).rgb;
	float bare = smoothstep(0.35, 0.65, max(splat.r, splat.b) + (medium.r - 0.5) * 0.7 + smoothstep(0.62, 0.78, broad.g) * 0.6);
	bare = max(bare, smoothstep(0.86, 0.74, world_up.y));
	vec3 color = mix(twice(moss_c, p, other), twice(dirt_c, p, other), bare);
	// From afar the pattern blurs into meadow tones.
	vec3 meadow = mix(vec3(0.050, 0.074, 0.018), vec3(0.120, 0.112, 0.046), smoothstep(0.3, 0.7, broad.r * 0.6 + medium.r * 0.4));
	color = mix(color, meadow * 1.15, smoothstep(30.0, 170.0, -VERTEX.z) * (1.0 - bare) * 0.7);
	ALBEDO = color * mix(0.72, 1.18, broad.r);
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
	NORMAL_MAP = mix(texture(moss_n, p / 4.0).rgb, texture(dirt_n, p / 4.0).rgb, bare);
	NORMAL_MAP_DEPTH = 1.0 - smoothstep(12.0, 60.0, -VERTEX.z);
	vec2 q = p / light_size + 0.5;
	vec2 rim = smoothstep(vec2(0.5), vec2(0.46), abs(q - 0.5));
	vec3 light = texture(light_tex, q).rgb;
	light *= light * 4.0;
	IRRADIANCE = vec4(light * sky_light, rim.x * rim.y);
}
