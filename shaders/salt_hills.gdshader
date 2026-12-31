shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// Bare, dry mountains round the lake.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float cover = texture(noise_tex, local.xz * 0.0016 + local.y * 0.0007).g;
	float gully = texture(noise_tex, vec2(atan(local.x, local.z) * 9.0, local.y * 0.0011)).g;
	vec3 color = mix(vec3(0.27, 0.20, 0.145), vec3(0.45, 0.365, 0.27), cover);
	ALBEDO = mix(vec3(0.52, 0.50, 0.47), color, smoothstep(2.0, 45.0, local.y)) * mix(1.0, mix(0.72, 1.15, gully), smoothstep(15.0, 90.0, local.y));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
