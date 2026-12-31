shader_type canvas_item;
// Analogue video with a weak radio link: snow, torn lines and lost colour.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

float random(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float frame = floor(TIME * 24.0);
	float line = floor(SCREEN_UV.y * 270.0);
	float torn = step(1.0 - strength * 0.55, random(vec2(line, frame))) * (random(vec2(line + 7.0, frame)) - 0.5) * 0.25 * strength;
	float roll = smoothstep(0.55, 1.0, strength) * sin(SCREEN_UV.y * 9.0 + frame * 1.7) * 0.02;
	vec2 uv = vec2(fract(SCREEN_UV.x + torn + roll), SCREEN_UV.y);
	vec3 picture = texture(screen, uv).rgb;
	picture = mix(picture, vec3(dot(picture, vec3(0.3, 0.59, 0.11))), smoothstep(0.1, 0.6, strength));
	float snow = random(vec2(floor(SCREEN_UV.x * 480.0), line) + frame * 0.37);
	float bar = step(1.0 - strength * 0.4, random(vec2(floor(SCREEN_UV.y * 24.0), frame + 3.0)));
	float amount = clamp(strength * strength * 0.85 + bar * strength * 0.5, 0.0, 0.95);
	COLOR = vec4(mix(picture, vec3(snow), amount), 1.0);
}
