shader_type spatial;
render_mode diffuse_burley;
// Dry salt lake with a groomed course along Z. The markings are drawn here, so
// they stay sharp and never flicker over two kilometres.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float half_width = 12.0;
uniform float half_length = 1000.0;
uniform float trap = 100.0;      // half length of the measured stretch

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Antialiased band of a half width around 0.
float band(float d, float half_size) {
	float w = max(fwidth(d), 0.002);
	// Narrower than a pixel: fade instead of flickering.
	return (1.0 - smoothstep(half_size - w * 0.5, half_size + w * 0.5, abs(d))) * min(1.0, half_size * 2.0 / w + 0.15);
}

void fragment() {
	vec2 p = world_position.xz;
	float broad = texture(noise_tex, p * 0.0021).r;
	float medium = texture(noise_tex, p * 0.027 + 0.4).g;
	float fine = texture(noise_tex, p * 0.8).g;
	vec2 bent = p + (vec2(medium, texture(noise_tex, p * 0.031 + 0.7).g) - 0.5) * 1.6;
	float cells = texture(noise_tex, bent * 0.047).b;
	float near = 1.0 - smoothstep(25.0, 140.0, -VERTEX.z);

	float course = (1.0 - smoothstep(half_width - 0.4, half_width + 1.2, abs(p.x) + (medium - 0.5) * 1.6))
		* (1.0 - smoothstep(half_length - 1.0, half_length + 3.0, abs(p.y)));
	// Raised rims between the salt plates, planed off on the course.
	float rim = (1.0 - smoothstep(0.03, 0.20, cells)) * mix(1.0, 0.12, course);

	vec3 color = mix(vec3(0.50, 0.485, 0.465), vec3(0.66, 0.65, 0.635), broad * 0.6 + medium * 0.4);
	color = mix(color, vec3(0.74, 0.735, 0.725), rim * mix(0.25, 0.9, near));
	color *= mix(1.0, mix(0.90, 1.07, fine), near);
	// Damp hollows far off the course reflect the sky.
	float wet = smoothstep(0.57, 0.70, broad) * (1.0 - course) * smoothstep(30.0, 90.0, abs(p.x));
	color = mix(color, vec3(0.33, 0.345, 0.36), wet * 0.65);

	// The groomed lane: packed salt with drag marks and tyre tracks.
	float drag = texture(noise_tex, vec2(p.x * 0.9, p.y * 0.006)).g;
	color = mix(color, vec3(0.475, 0.465, 0.45) * mix(0.90, 1.08, drag), course * 0.85);
	float tyres = band(abs(p.x + sin(p.y * 0.006) * 1.5) - 0.85, 0.16) + band(abs(p.x - 4.0 + sin(p.y * 0.004 + 1.0)) - 0.8, 0.14);
	color *= 1.0 - 0.20 * clamp(tyres, 0.0, 1.0) * course * smoothstep(0.30, 0.6, drag);

	float inside = step(abs(p.y), half_length);
	float lines = band(p.x, 0.14) + band(abs(p.x) - (half_width - 1.0), 0.16);
	float step_z = mod(p.y + 50.0, 100.0) - 50.0;
	lines += band(step_z, 0.20) * step(abs(p.x), half_width - 1.0);
	vec3 ink = vec3(0.030, 0.032, 0.038);
	color = mix(color, ink, clamp(lines, 0.0, 1.0) * inside * mix(0.72, 0.95, fine));
	// Measured stretch: red edges and bars every ten metres, thick at both ends.
	float in_trap = step(abs(p.y), trap + 0.6);
	float red = band(abs(p.x) - (half_width - 0.2), 0.42);
	float bars = band(mod(p.y + 5.0, 10.0) - 5.0, 0.22) * step(half_width - 3.2, abs(p.x)) * step(abs(p.x), half_width);
	float ends = band(abs(p.y) - trap, 0.6) * step(abs(p.x), half_width);
	color = mix(color, vec3(0.52, 0.030, 0.022), clamp(red + bars + ends, 0.0, 1.0) * in_trap * 0.93);

	ALBEDO = color;
	ROUGHNESS = mix(0.88, 0.16, wet);
	SPECULAR = mix(0.25, 0.5, wet);

	float height = (rim * 0.030 + fine * 0.006) * near * (1.0 - wet);
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 r1 = cross(py, NORMAL);
	vec3 r2 = cross(NORMAL, px);
	float det = dot(px, r1);
	vec3 gradient = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - 0.6 * gradient);
}
