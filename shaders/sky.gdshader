shader_type sky;

// Seconds for the drifting clouds, set by OutdoorSky. Never use TIME in here: Godot
// then works out the light of the whole sky again in every single frame, which is
// more than a weak graphics chip needs for the entire map.
global uniform float cloud_time;

uniform vec3 zenith : source_color = vec3(0.17, 0.36, 0.68);
uniform vec3 horizon : source_color = vec3(0.66, 0.76, 0.86);
uniform vec3 below : source_color = vec3(0.30, 0.34, 0.30);
uniform float cloud_cover = 0.5;
uniform vec3 cloud_tint : source_color = vec3(1.0);
uniform float stars = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void sky() {
	float up = EYEDIR.y;
	vec3 color = mix(horizon, zenith, pow(clamp(up, 0.0, 1.0), 0.55));
	float toward_sun = LIGHT0_ENABLED ? max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0) : 0.0;
	color += vec3(1.0, 0.82, 0.55) * pow(toward_sun, 12.0) * 0.18 * (1.0 - stars);

	if (stars > 0.0 && up > 0.0) {
		vec3 cell = floor(EYEDIR * 190.0);
		float chance = fract(sin(dot(cell, vec3(12.99, 78.23, 37.7))) * 43758.5);
		float spot = 1.0 - smoothstep(0.1, 0.45, length(fract(EYEDIR * 190.0) - 0.5));
		color += vec3(0.9, 0.95, 1.0) * step(0.9965, chance) * spot * stars * smoothstep(0.0, 0.25, up);
	}
	if (up > 0.015) {
		vec2 uv = EYEDIR.xz / (up + 0.12);
		vec2 drift = vec2(cloud_time * 0.0011, cloud_time * 0.0004);
		float shape = textureLod(noise_tex, uv * 0.055 + drift, 0.0).r * 0.62
			+ textureLod(noise_tex, uv * 0.17 + drift * 1.6, 0.0).g * 0.26
			+ textureLod(noise_tex, uv * 0.51 + drift * 2.1, 0.0).g * 0.12;
		float density = smoothstep(1.0 - cloud_cover, 1.24 - cloud_cover, shape);
		density *= smoothstep(0.015, 0.22, up);
		vec3 lit = mix(vec3(1.05, 1.03, 1.0), vec3(0.62, 0.68, 0.76), density * density * 0.7);
		lit += vec3(1.0, 0.9, 0.7) * pow(toward_sun, 6.0) * 0.25 * (1.0 - stars);
		color = mix(color, lit * cloud_tint, density * 0.9);
	}
	color = mix(color, below, smoothstep(0.0, -0.08, up));
	if (LIGHT0_ENABLED && !AT_CUBEMAP_PASS) {
		color += LIGHT0_COLOR * smoothstep(0.99985, 0.99996, toward_sun + stars * 0.00005) * 12.0;
	}
	COLOR = color;
}
