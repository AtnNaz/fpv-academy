shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 deep : source_color = vec3(0.03, 0.12, 0.17);
uniform vec3 shallow : source_color = vec3(0.10, 0.28, 0.32);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float swell(vec2 p) {
	return texture(noise_tex, p * 0.021 + TIME * vec2(0.006, 0.004)).g * 0.55
		+ texture(noise_tex, p * 0.063 - TIME * vec2(0.009, 0.005)).g * 0.30
		+ texture(noise_tex, p * 0.19 + TIME * vec2(0.012, -0.015)).g * 0.15;
}

void fragment() {
	vec2 p = world_position.xz;
	float far = smoothstep(60.0, 900.0, -VERTEX.z);
	float e = mix(0.25, 4.0, far);
	float h = swell(p);
	vec3 n = normalize(vec3((h - swell(p + vec2(e, 0.0))) / e, mix(0.55, 2.2, far), (h - swell(p + vec2(0.0, e))) / e));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(shallow, deep, clamp(0.35 + fresnel + far * 0.4 - (h - 0.5) * 0.8, 0.0, 1.0));
	ROUGHNESS = mix(0.06, 0.28, far);
	SPECULAR = 0.6;
	METALLIC = 0.0;
}
