shader_type spatial;
render_mode diffuse_burley;
#include "ground_common.gdshaderinc"

uniform bool far_land = false;
uniform float asphalt = 0.0;   // roads painted in the map designer
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

void fragment() {
	vec2 p = world_position.xz;
	vec3 fine = texture(noise_tex, p * 0.45).rgb;
	vec3 grain = texture(noise_tex, p * 2.3).rgb;
	float distance_fade = 1.0 - smoothstep(20.0, 90.0, -VERTEX.z);
	vec3 color;
	float height = 0.0;

	if (far_land) {
		// Forested hills seen from a distance.
		float cover = texture(noise_tex, p * 0.004).g;
		float canopy = texture(noise_tex, p * 0.03).b;
		color = mix(vec3(0.10, 0.135, 0.04), vec3(0.028, 0.060, 0.018), smoothstep(0.35, 0.55, cover));
		color *= mix(0.65, 1.2, canopy);
		if (theme == 1) {
			float band = texture(noise_tex, vec2(world_position.y * 0.011 + cover * 0.2, 0.37)).g;
			color = mix(vec3(0.33, 0.155, 0.075), vec3(0.58, 0.36, 0.20), smoothstep(0.35, 0.62, band)) * mix(0.8, 1.1, cover);
			color = mix(color, meadow_color(p, 0.0), smoothstep(0.86, 0.97, world_normal.y));
		} else if (theme == 2) {
			float bare = smoothstep(0.80, 0.62, world_normal.y + (cover - 0.5) * 0.35);
			color = mix(mix(vec3(0.72, 0.78, 0.86), color * 0.8, smoothstep(0.42, 0.62, cover) * smoothstep(190.0, 90.0, world_position.y) * 0.75), vec3(0.20, 0.21, 0.23), bare);
		} else if (theme == 4) {
			// Alps: forest below, rock above, snow where it can lie.
			float rough = texture(noise_tex, p * 0.0021 + world_position.y * 0.0013).g;
			vec3 stone = mix(vec3(0.145, 0.142, 0.138), vec3(0.27, 0.255, 0.235), texture(noise_tex, vec2(p.x + p.y * 0.4, world_position.y * 1.1 + p.y) * 0.0043).g);
			color = mix(mix(vec3(0.11, 0.115, 0.05), color * 0.75, smoothstep(0.3, 0.5, cover)), stone, smoothstep(70.0, 150.0, world_position.y + (rough - 0.5) * 130.0));
			float lies = smoothstep(130.0, 215.0, world_position.y + (rough - 0.5) * 190.0) * smoothstep(0.42, 0.68, world_normal.y + (canopy - 0.5) * 0.35);
			color = mix(color, vec3(0.80, 0.84, 0.90), lies);
		}
	} else {
		vec3 splat = texture(splat_tex, p / terrain_size + 0.5).rgb;
		color = meadow_color(p, splat.g) * mix(0.72, 1.18, mix(0.5, grain.g, distance_fade));

		// Bare soil on steep ground.
		float steep = smoothstep(0.80, 0.68, world_normal.y + (fine.r - 0.5) * 0.12);
		vec3 soil = vec3(0.165, 0.112, 0.066);
		if (theme == 1) {
			// Rock layers show wherever the canyon walls are steep.
			float level = world_position.y + texture(noise_tex, p * 0.018).r * 5.0 + fine.r * 0.12;
			float band = texture(noise_tex, vec2(level * 0.085, 0.37)).g * 0.65 + texture(noise_tex, vec2(level * 0.5, 0.11)).g * 0.35;
			soil = mix(vec3(0.29, 0.125, 0.058), vec3(0.60, 0.355, 0.19), smoothstep(0.36, 0.62, band));
			steep = smoothstep(0.90, 0.76, world_normal.y + (fine.r - 0.5) * 0.12);
		} else if (theme == 2) {
			soil = vec3(0.22, 0.22, 0.235);
		}
		color = mix(color, soil * mix(0.7, 1.2, fine.g), steep);

		// Gravel paths with ragged edges.
		float path = smoothstep(0.38, 0.62, splat.r + (fine.r - 0.5) * 0.45);
		float stones = texture(noise_tex, p * 3.7).b;
		vec3 gravel = mix(vec3(0.20, 0.165, 0.125), vec3(0.40, 0.35, 0.285), stones);
		if (theme == 1) {
			gravel = mix(vec3(0.50, 0.34, 0.20), vec3(0.66, 0.49, 0.32), stones);
		} else if (theme == 2) {
			gravel = mix(vec3(0.60, 0.64, 0.70), vec3(0.74, 0.78, 0.83), stones);
		}
		color = mix(color, gravel * mix(0.8, 1.1, fine.g), path);
		float road = smoothstep(0.42, 0.58, splat.b) * asphalt;
		color = mix(color, mix(vec3(0.058, 0.060, 0.063), vec3(0.092, 0.093, 0.095), fine.g) * mix(0.8, 1.15, grain.b), road);
		path = max(path, road);
		height = mix(grain.g * 0.012 + fine.g * 0.02, stones * 0.02, path) * distance_fade;
	}

	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;

	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, NORMAL);
	vec3 r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	vec3 gradient = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - 0.6 * gradient);
}
