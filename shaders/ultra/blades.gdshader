shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Mown grass at the foot of the east wall and weeds in the joints of the kerb.
// UV.y = 0 at the root, 1 at the tip; UV.x = random number of the blade.

uniform vec3 young : source_color = vec3(0.30, 0.40, 0.12);
uniform vec3 old : source_color = vec3(0.42, 0.40, 0.19);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float dry;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float broad = textureLod(noise_tex, at.xz * 0.11, 0.0).g;
	dry = clamp(smoothstep(0.35, 0.75, broad) * 0.7 + UV.x * 0.5 - 0.2, 0.0, 1.0);
	VERTEX.y *= 0.75 + broad * 0.5;
	VERTEX.xz += sin(TIME * 1.7 + at.x * 2.0 + at.z * 1.3 + UV.x * 6.0) * 0.004 * UV.y;
	// Lit like the lawn as a whole, not like single upright leaves.
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75));
}

void fragment() {
	ALBEDO = mix(young, old, dry) * mix(0.30, 1.0, UV.y) * 0.62;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = ALBEDO * 0.5;
	AO = mix(0.35, 1.0, UV.y);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
