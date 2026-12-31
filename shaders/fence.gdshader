shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Fence wires that melt into a light veil in the distance. UV is in metres.

uniform bool panel = false;   // false: diagonal chain link, true: welded panel

void fragment() {
	float wire;
	float pixel;
	if (panel) {
		// Upright wires every 5 cm, level ones every 20 cm.
		const vec2 cell = vec2(0.05, 0.2);
		vec2 off = (0.5 - abs(fract(UV / cell) - 0.5)) * cell;
		vec2 size = fwidth(UV);
		vec2 line = 1.0 - smoothstep(vec2(0.0026), vec2(0.0026) + size, off);
		wire = max(line.x, line.y);
		pixel = max(size.x, size.y) / cell.x;
	} else {
		vec2 p = vec2(UV.x + UV.y, UV.x - UV.y) / 0.085;
		vec2 d = abs(fract(p) - 0.5);
		const float width = 0.045;
		pixel = max(fwidth(p.x), fwidth(p.y));
		wire = 1.0 - smoothstep(width, width + pixel, 0.5 - max(d.x, d.y));
	}
	ALBEDO = vec3(0.035, 0.13, 0.09);
	ROUGHNESS = 0.6;
	ALPHA = mix(wire, 0.20, smoothstep(0.25, 0.9, pixel)) * 0.95;
}
