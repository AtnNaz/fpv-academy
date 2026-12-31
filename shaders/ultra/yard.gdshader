shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "ultra_common.gdshaderinc"
// Paving, poured concrete, kerbs and stone steps. The pattern lies fixed in the world, so
// slabs built from separate boxes run on into each other. The forecourt has a light map
// seen from above; walls and everything outside it use the light of the engine.

const int PAVER = 0;
const int DRIVE = 1;
const int KERB = 2;
const int STONE = 3;
const int COVER = 4;                     // cast iron lid

uniform int kind = 0;
uniform bool baked = false;              // own light map in UV2 instead of the one from above
uniform sampler2D surface_c : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_r : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D yard_sky : repeat_disable, filter_linear;
uniform sampler2D yard_sun : repeat_disable, filter_linear;
uniform vec3 yard = vec3(0.0, 82.0, 96.0);
uniform float metres = 2.0;
uniform float tone = 1.0;
varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(world_normal);
	bool flat_part = n.y > 0.6;
	vec2 p = flat_part ? world.xz : vec2(abs(n.x) > abs(n.z) ? world.z : world.x, -world.y);
	vec3 side = flat_part ? vec3(1.0, 0.0, 0.0) : (abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 footprint = max(abs(dx), abs(dy));
	float pixel = max(footprint.x, footprint.y);
	vec3 broad = texture(noise_tex, world.xz * 0.013).rgb;
	vec3 medium = texture(noise_tex, world.xz * 0.071 + 0.3).rgb;
	vec2 uv = p / metres;
	vec3 color = texture(surface_c, uv).rgb;
	vec3 orm = texture(surface_r, uv).rgb;
	vec3 bump = texture(surface_n, uv).rgb;
	float rough = orm.g;
	float gap = 0.0;

	if (kind == PAVER) {
		// The picture repeats every 2 m, the tone of the stones never.
		float row = floor(p.y / 0.2);
		vec2 stone = vec2(floor(p.x / 0.4 + 0.5 * mod(row, 2.0)), row);
		float sure = 1.0 - smoothstep(0.06, 0.25, pixel);
		float id = hash(mod(stone, 971.0));
		color *= mix(1.0, mix(0.87, 1.10, id), sure) * mix(vec3(1.0), mix(vec3(1.02, 1.0, 0.97), vec3(0.98, 1.0, 1.01), fract(id * 7.0)), sure);
		// Rain water runs along the same lines for years.
		float stain = smoothstep(0.50, 0.78, medium.g) * 0.16 + smoothstep(0.52, 0.85, broad.g) * 0.15;
		color = mix(color, color * vec3(0.74, 0.72, 0.67), stain);
		color *= mix(0.95, 1.05, broad.r);
		rough = mix(rough, rough * 0.86, stain);
	} else if (kind == DRIVE) {
		vec3 other = texture(surface_c, vec2(-uv.y, uv.x) * 0.37 + 0.31).rgb;
		color = mix(color, other, smoothstep(0.38, 0.62, medium.r));
		vec2 slab = vec2(lines(p.x / 4.6 + 0.28, 0.008 / 4.6, footprint.x / 4.6), lines(p.y / 5.2 + 0.5, 0.008 / 5.2, footprint.y / 5.2));
		gap = 1.0 - (1.0 - slab.x) * (1.0 - slab.y);
		color *= mix(0.93, 1.05, hash(floor(p / vec2(4.6, 5.2) + vec2(0.78, 1.0))));
		float stain = smoothstep(0.48, 0.75, broad.b * 0.4 + medium.g * 0.6);
		color = mix(color, color * vec3(0.72, 0.71, 0.68), stain * 0.55);
		// Tyres leave two darker tracks, a little less each time it rains.
		color *= mix(0.90, 1.03, texture(noise_tex, vec2(p.x * 0.012, p.y * 0.21)).r);
	} else if (kind == KERB) {
		// Stones one metre long; UV.x runs along them.
		float along = UV.x;
		float f = max(abs(dFdx(along)), abs(dFdy(along)));
		gap = lines(along, 0.014, f);
		float id = hash(vec2(floor(along + 0.5), 3.0));
		color *= mix(0.80, 1.02, id) * 0.86;
		float grime = smoothstep(0.35, 0.8, texture(noise_tex, vec2(along * 0.35, world.y * 1.3)).g);
		color = mix(color, vec3(0.115, 0.115, 0.085), grime * (flat_part ? 0.18 : 0.42));
		color = mix(color, vec3(0.07, 0.085, 0.035), (1.0 - smoothstep(0.02, 0.07, world.y)) * smoothstep(0.45, 0.7, medium.b));
	} else if (kind == COVER) {
		// Short ribs that change direction from field to field.
		vec2 q = p / 0.052;
		vec2 cell = floor(q);
		vec2 f = fract(q) - 0.5;
		if (mod(cell.x + cell.y, 2.0) > 0.5) {
			f = f.yx;
		}
		float rib = smoothstep(0.02, -0.02, max(abs(f.x) - 0.40, abs(f.y) - 0.17)) * (1.0 - smoothstep(0.004, 0.02, pixel));
		color = mix(vec3(0.050, 0.046, 0.042), vec3(0.11, 0.105, 0.10), rib) * mix(vec3(1.0), vec3(1.35, 1.0, 0.75), medium.g);
		bump = vec3(0.5) + vec3(-sign(f) * vec2(step(0.34, abs(f.x)), step(0.12, abs(f.y))) * rib * 0.35, 0.5);
		rough = mix(0.75, 0.42, rib);
	} else {
		// Slabs 1.0 x 0.33 m on the level, one metre long on edges.
		vec2 size = flat_part ? vec2(1.0, 0.5) : vec2(1.0, 8.0);
		vec2 q = p / size + vec2(0.0, flat_part ? 0.1 : 0.5);
		gap = lines(q.x, 0.004 / size.x, footprint.x / size.x);
		if (flat_part) {
			gap = max(gap, lines(q.y, 0.004 / size.y, footprint.y / size.y));
		}
		float id = hash(floor(q + 0.5) + (flat_part ? 0.0 : floor(world.y / 0.15 + 0.4) * 5.0));
		color = texture(surface_c, uv + vec2(id, fract(id * 9.0))).rgb * mix(0.86, 1.08, id);
		color = mix(color, color * vec3(0.72, 0.71, 0.68), smoothstep(0.45, 0.8, medium.g) * 0.4);
		rough = mix(0.45, 0.75, orm.g);
	}
	color = mix(color, vec3(0.055, 0.052, 0.042), gap * 0.85);
	ALBEDO = color * tone;
	ROUGHNESS = clamp(rough + gap * 0.2, 0.1, 1.0);
	SPECULAR = 0.4 * mix(0.3, 1.0, orm.r);
	vec3 along_u = (VIEW_MATRIX * vec4(side, 0.0)).xyz;
	vec3 along_v = (VIEW_MATRIX * vec4(flat_part ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0), 0.0)).xyz;
	vec2 slope = (bump.xy * 2.0 - 1.0) * (1.0 - smoothstep(0.01, 0.06, pixel)) * 1.15;
	NORMAL = normalize(NORMAL + along_u * slope.x - along_v * slope.y);
	if (baked) {
		vec3 sky = unpack_light(texture(light_sky, UV2).rgb);
		IRRADIANCE = vec4(deepen(sky) * sky_color + unpack_light(texture(light_sun, UV2).rgb) * sun_color, 1.0);
		RADIANCE = vec4(sky * sky_color * 0.4, (1.0 - open_sky(sky)) * 0.92);
	} else {
		vec2 q = (world.xz - yard.xy) / yard.z + 0.5;
		vec2 rim = smoothstep(vec2(0.5), vec2(0.45), abs(q - 0.5));
		vec2 lookup = flat_part ? q : q + n.xz * 0.35 / yard.z;
		vec3 sky = unpack_light(texture(yard_sky, lookup).rgb);
		vec3 light = deepen(sky) * sky_color + unpack_light(texture(yard_sun, lookup).rgb) * sun_color;
		float share = rim.x * rim.y * step(world.y, 0.26);
		IRRADIANCE = vec4(light * (flat_part ? 1.0 : 0.62), share);
		RADIANCE = vec4(sky * sky_color * 0.4, share * (1.0 - open_sky(sky)) * 0.92);
		AO = mix(1.0, orm.r, 0.5);
	}
}
