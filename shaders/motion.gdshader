shader_type canvas_item;
// Radial speed blur: none in the middle, growing towards the edges.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 0.0;

void fragment() {
	vec2 away = SCREEN_UV - 0.5;
	float edge = smoothstep(0.18, 0.75, length(away));
	vec2 stride = away * edge * strength;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		sum += texture(screen_tex, SCREEN_UV - stride * (float(i) / 7.0)).rgb;
	}
	COLOR = vec4(sum / 8.0, 1.0);
}
