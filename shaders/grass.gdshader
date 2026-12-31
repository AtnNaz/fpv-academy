shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_burley;
#include "ground_common.gdshaderinc"

// A fixed pool of grass clumps that follows the camera. Each clump keeps its
// place in the world and jumps to the far side only when it leaves the patch,
// so the cost stays constant whatever the size of the map.

uniform sampler2D height_tex : repeat_disable, filter_linear;
uniform float patch_size = 80.0;
uniform vec3 wind = vec3(0.0);

varying float tip;
varying vec3 ground_color;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 local = VERTEX - origin;
	vec2 camera = CAMERA_POSITION_WORLD.xz;
	vec2 place = origin.xz + floor((camera - origin.xz) / patch_size + 0.5) * patch_size;

	vec2 uv = place / terrain_size + 0.5;
	vec3 splat = textureLod(splat_tex, uv, 0.0).rgb;
	vec3 variation = textureLod(noise_tex, place * 0.05, 0.0).rgb;
	float size = mix(mix(0.55, 1.35, variation.r), 0.32, splat.g);
	size *= 1.0 - smoothstep(0.12, 0.35, max(splat.r, splat.b));
	size *= 1.0 - smoothstep(0.32, 0.5, distance(place, camera) / patch_size);
	size *= step(max(abs(uv.x - 0.5), abs(uv.y - 0.5)), 0.495);

	tip = UV.y;
	float gust = textureLod(noise_tex, place * 0.012 - TIME * 0.035, 0.0).r;
	vec2 bend = vec2(0.10, 0.05) * sin(TIME * 2.3 + place.x * 0.7 + place.y * 0.5) * gust
		+ wind.xz * 0.035 * gust;
	local.xz += bend * tip * tip;

	float ground = textureLod(height_tex, uv, 0.0).r;
	// Collapsed clumps go below ground, where they cover no pixels.
	VERTEX = vec3(place.x, ground - (size < 0.05 ? 2.0 : 0.03), place.y) + local * size;
	NORMAL = normalize(vec3(local.x * 0.5, 1.0, local.z * 0.5));
	ground_color = meadow_color(place, splat.g) * mix(0.85, 1.25, variation.b);
}

void fragment() {
	ALBEDO = ground_color * mix(0.65, 1.75, tip);
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = ground_color * 0.5 * tip;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
