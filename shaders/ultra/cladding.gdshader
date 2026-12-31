shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "ultra_common.gdshaderinc"
// Facade sheets with open joints, and the metal parts between them. UVs count sheets; the
// vertex colour holds shade (r) and the size of a sheet (g, b, in units of 4 m). Parts
// without joints have size 0 and UVs in metres.

uniform vec3 color : source_color = vec3(0.5);
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform vec2 joint = vec2(0.012);        // m, width of upright and level joints
uniform vec3 joint_color : source_color = vec3(0.02);
uniform float dust = 0.5;
uniform float glow = 0.0;
uniform float planted = 0.0;
uniform bool baked = true;               // has a light map in UV2
uniform bool metres = false;             // plain UVs in metres, sheets 1.6 x 0.9 m
uniform bool printed = false;            // wood print
uniform sampler2D print_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 size = metres ? vec2(1.6, 0.9) : COLOR.gb * 4.0;
	bool sheets = size.x > 0.05;
	vec2 p = metres ? UV / size : UV;
	vec2 at = sheets ? p * size : UV;     // metres
	vec2 footprint = max(abs(dFdx(at)), abs(dFdy(at)));
	float near = 1.0 - smoothstep(0.004, 0.02, max(footprint.x, footprint.y));
	vec2 spot = abs(world_normal.y) > 0.7 ? world.xz : vec2(world.x + world.z, world.y);
	vec3 broad = texture(noise_tex, spot * 0.045).rgb;
	vec3 fine = texture(noise_tex, spot * 0.7).rgb;
	vec3 base = printed ? texture(print_c, at * 0.5 + vec2(hash(floor(p)), hash(floor(p) + 3.0))).rgb : color;
	// Low plants on a roof: tufts, bare patches and a little red.
	base *= mix(vec3(1.0), vec3(1.25, 1.0, 0.9) * mix(0.35, 1.5, fine.b) * mix(0.7, 1.3, fine.g), planted);
	float gap = 0.0;
	vec2 lean = vec2(0.0);
	if (sheets) {
		vec2 w = joint / size;
		vec2 f = footprint / size;
		vec2 gaps = vec2(lines(p.x, w.x, f.x), lines(p.y, w.y, f.y));
		gap = 1.0 - (1.0 - gaps.x) * (1.0 - gaps.y);
		vec2 cell = floor(p);
		float id = hash(cell);
		base *= mix(0.93, 1.06, id);
		// No sheet hangs perfectly flat, which shows in what it reflects.
		vec2 local = fract(p) - 0.5;
		lean = (vec2(hash(cell + 7.0), hash(cell + 19.0)) - 0.5) * 0.022 + local * 0.012;
		// Folded edges catch the light.
		vec2 rim = (0.5 - abs(local)) * size - joint * 0.5;
		lean += sign(local) * (1.0 - smoothstep(0.0, 0.007, rim)) * 0.55 * near;
	}
	// Rain draws dust downwards; more of it settles near the ground.
	float streak = smoothstep(0.52, 0.80, texture(noise_tex, vec2((world.x + world.z) * 0.55, world.y * 0.035)).g);
	streak *= 1.0 - step(0.5, abs(world_normal.y));
	float low = exp(-max(world.y - 0.25, 0.0) * 1.6);
	float dirt = dust * (streak * 0.028 + broad.r * 0.03 + low * 0.20 * fine.g);
	base = mix(base, vec3(0.30, 0.285, 0.255), dirt);
	ALBEDO = mix(base, joint_color, gap) * mix(0.55, 1.0, COLOR.r);
	ROUGHNESS = clamp(rough + (fine.g - 0.5) * 0.06 + dirt * 0.6 + gap * 0.4, 0.05, 1.0);
	METALLIC = metal * (1.0 - gap);
	SPECULAR = 0.5 * (1.0 - gap);
	EMISSION = color * glow;
	vec3 up = abs(world_normal.y) > 0.9 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(up, world_normal));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(right * lean.x + cross(world_normal, right) * lean.y, 0.0)).xyz);
	if (baked) {
		vec3 sky = unpack_light(texture(light_sky, UV2).rgb);
		IRRADIANCE = vec4(deepen(sky) * sky_color + unpack_light(texture(light_sun, UV2).rgb) * sun_color, 1.0);
		RADIANCE = vec4(sky * sky_color * 0.35, (1.0 - open_sky(sky)) * 0.92);
	} else {
		AO = mix(0.25, 1.0, COLOR.r);
		AO_LIGHT_AFFECT = 0.0;
	}
}
