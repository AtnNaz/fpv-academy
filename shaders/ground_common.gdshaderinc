// Shared by terrain and grass, so blades always match the ground below them.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D splat_tex : repeat_disable, filter_linear_mipmap;  // r path, g mown lawn, b paved
uniform float terrain_size = 512.0;
uniform int theme = 0;   // 0 meadow, 1 desert, 2 snow, 3 autumn, 4 overgrown ruins

vec3 meadow_color(vec2 world, float mown) {
	float broad = texture(noise_tex, world * 0.006).r;
	float medium = texture(noise_tex, world * 0.035 + 0.3).g;
	if (theme == 1) {
		float ripple = sin(world.x * 3.1 + world.y * 1.2 + medium * 9.0) * 0.5 + 0.5;
		return mix(vec3(0.43, 0.235, 0.115), vec3(0.60, 0.40, 0.225), broad * 0.6 + medium * 0.4) * mix(0.93, 1.05, ripple);
	}
	if (theme == 2) {
		float groomed = sin(world.x * TAU / 0.9) * 0.5 + 0.5;
		return mix(vec3(0.70, 0.76, 0.84), vec3(0.86, 0.89, 0.92), broad * 0.5 + medium * 0.5) * mix(1.0, mix(0.90, 1.0, groomed), mown);
	}
	if (theme == 4) {
		return mix(vec3(0.058, 0.082, 0.020), vec3(0.150, 0.138, 0.056), smoothstep(0.3, 0.7, broad * 0.5 + medium * 0.5));
	}
	vec3 lush = vec3(0.075, 0.150, 0.024);
	vec3 dry = theme == 3 ? vec3(0.27, 0.19, 0.055) : vec3(0.205, 0.205, 0.062);
	vec3 meadow = mix(lush, dry, smoothstep(0.35, 0.75, broad * 0.65 + medium * 0.35));
	// Mowing leaves alternating light and dark stripes.
	float stripe = smoothstep(-0.15, 0.15, sin(world.x * TAU / 8.0));
	vec3 lawn = mix(vec3(0.072, 0.155, 0.026), vec3(0.105, 0.200, 0.036), stripe);
	return mix(meadow, lawn * mix(0.9, 1.1, medium), mown);
}
