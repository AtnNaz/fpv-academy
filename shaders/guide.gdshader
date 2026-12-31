shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Translucent training and race markers.
uniform vec4 color : source_color = vec4(0.95, 0.16, 0.12, 1.0);
uniform int style = 0;   // 0 gate plane, 1 soft sphere, 2 vertical wall

void fragment() {
	float strength;
	if (style == 0) {
		// Bright border with chevrons running inwards.
		vec2 p = abs(UV * 2.0 - 1.0);
		float border = smoothstep(0.86, 0.97, max(p.x, p.y));
		float wave = smoothstep(0.75, 1.0, sin((max(p.x, p.y) * 3.0 + TIME * 1.1) * TAU) * 0.5 + 0.5);
		strength = max(border, wave * 0.18) + 0.03;
	} else if (style == 1) {
		float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		strength = pow(rim, 2.2) * 0.75 + 0.08;
	} else {
		strength = pow(1.0 - UV.y, 2.0) * 0.55 * (0.75 + 0.25 * sin(TIME * 2.5));
	}
	ALBEDO = color.rgb * 1.6;
	ALPHA = clamp(strength, 0.0, 1.0) * color.a;
}
