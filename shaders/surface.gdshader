shader_type spatial;
// Procedural building and equipment surfaces. UV is in metres.

uniform int pattern = 0;
uniform vec3 color_a : source_color = vec3(0.8);
uniform vec3 color_b : source_color = vec3(0.4);
uniform float base_roughness = 0.8;
uniform float base_metallic = 0.0;
uniform float bump = 1.0;
uniform float glow = 0.0;
uniform float night = 0.0;   // 1: lit windows
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;

const int PLAIN = 0;
const int PLANKS = 1;
const int CORRUGATED = 2;
const int ROOF_TILES = 3;
const int PLASTER = 4;
const int CONCRETE = 5;
const int BARK = 6;
const int BRICK = 7;
const int CARBON = 8;
const int CHEVRON = 9;
const int STRATA = 10;
const int FACADE = 11;    // wall with windows, UV from the lower left corner
const int CURTAIN = 12;   // glass front
const int BRICK_LARGE = 13;   // squared stone
const int PANELS = 14;   // facade sheets, 1.6 x 0.9 m
const int SLATS = 15;    // long wood-coloured boards, 0.9 m high
const int PAVER = 16;    // paving stones

// 1 inside a groove of the given half width, 0 outside.
float groove(float x, float period, float half_width) {
	float d = abs(fract(x / period + 0.5) - 0.5) * period;
	return 1.0 - smoothstep(half_width * 0.4, half_width, d);
}

void fragment() {
	vec2 uv = UV;
	vec3 coarse = texture(noise_tex, uv * 0.11).rgb;
	vec3 fine = texture(noise_tex, uv * 0.9).rgb;
	float height = 0.0;   // metres
	float blend = 0.0;    // 0 = color_a, 1 = color_b
	float tone = mix(0.86, 1.08, coarse.r);
	float rough = base_roughness;
	float metal = base_metallic;
	vec3 light = vec3(0.0);

	// How well a pattern of the given size can be resolved here: 1 = clearly,
	// 0 = smaller than a pixel. Fading it out prevents shimmering.
	float pixel = max(fwidth(uv.x), fwidth(uv.y));
	#define VISIBLE(size) (1.0 - smoothstep(0.18, 0.5, pixel / (size)))

	if (pattern == PLAIN) {
		height = fine.g * 0.0004;
	} else if (pattern == PLANKS) {
		float row = floor(uv.y / 0.17);
		float gap = groove(uv.y, 0.17, 0.008) * VISIBLE(0.17);
		vec3 grain = texture(noise_tex, vec2(uv.x * 0.25 + row * 0.37, uv.y * 3.0)).rgb;
		blend = grain.r * 0.6;
		tone *= mix(0.82, 1.1, fract(row * 0.618)) * mix(1.0, 0.35, gap);
		height = grain.g * 0.002 - gap * 0.008;
	} else if (pattern == CORRUGATED) {
		float wave = mix(0.5, sin(uv.x * TAU / 0.16) * 0.5 + 0.5, VISIBLE(0.16));
		height = wave * 0.018;
		tone *= mix(0.72, 1.05, wave);
		blend = smoothstep(0.74, 0.95, coarse.g) * 0.45;
		rough = mix(base_roughness, 0.9, blend);
	} else if (pattern == ROOF_TILES) {
		float row = floor(uv.y / 0.32);
		float v = fract(uv.y / 0.32);
		float u = uv.x + mod(row, 2.0) * 0.11;
		float id = floor(u / 0.22) + row * 17.0;
		float across = fract(u / 0.22);
		height = sin(across * PI) * 0.02 + (1.0 - v) * 0.02;
		tone *= mix(0.93, mix(0.75, 1.12, fract(sin(id * 12.99) * 437.5)), VISIBLE(0.22));
		tone *= mix(0.86, mix(0.45, 1.0, smoothstep(0.0, 0.14, 1.0 - v)) * mix(0.6, 1.0, smoothstep(0.0, 0.12, across)), VISIBLE(0.22));
		blend = smoothstep(0.55, 0.8, coarse.b) * 0.5;
	} else if (pattern == PLASTER) {
		height = fine.r * 0.003 + fine.g * 0.002;
		blend = smoothstep(0.55, 0.9, coarse.g) * 0.35;
	} else if (pattern == CONCRETE) {
		float joint = max(groove(uv.x, 2.5, 0.012), groove(uv.y, 2.5, 0.012));
		height = fine.g * 0.002 - joint * 0.006;
		tone *= mix(1.0, 0.5, joint);
		blend = smoothstep(0.4, 0.75, coarse.b) * 0.5;
	} else if (pattern == BARK) {
		vec3 ridges = texture(noise_tex, vec2(uv.x * 1.6, uv.y * 0.22)).rgb;
		height = ridges.g * 0.03;
		blend = smoothstep(0.35, 0.7, ridges.g);
		tone *= mix(0.55, 1.2, ridges.g);
	} else if (pattern == BRICK) {
		float row = floor(uv.y / 0.075);
		float u = uv.x + mod(row, 2.0) * 0.12;
		float mortar = mix(0.16, max(groove(uv.y, 0.075, 0.007), groove(u, 0.24, 0.007)), VISIBLE(0.075));
		float id = floor(u / 0.24 + 0.5) + floor(uv.y / 0.075 + 0.5) * 31.0;
		tone *= mix(0.93, mix(0.72, 1.15, fract(sin(id * 78.23) * 437.5)), VISIBLE(0.075));
		blend = mortar;
		height = fine.g * 0.002 - mortar * 0.008;
	} else if (pattern == BRICK_LARGE) {
		float row = floor(uv.y / 0.55);
		float u = uv.x + mod(row, 2.0) * 0.6;
		float joint = max(groove(uv.y, 0.55, 0.022), groove(u, 1.2, 0.022)) * VISIBLE(0.3);
		float id = floor(u / 1.2 + 0.5) + floor(uv.y / 0.55 + 0.5) * 31.0;
		tone *= mix(0.95, mix(0.82, 1.1, fract(sin(id * 78.23) * 437.5)), VISIBLE(0.5));
		blend = max(joint * 0.9, smoothstep(0.5, 0.85, coarse.g) * 0.5);
		height = fine.r * 0.012 - joint * 0.03;
	} else if (pattern == PANELS || pattern == SLATS) {
		vec2 size = pattern == PANELS ? vec2(1.6, 0.9) : vec2(3.2, 0.9);
		float joint = max(groove(uv.x, size.x, 0.014), groove(uv.y, size.y, 0.014)) * VISIBLE(0.12);
		float id = floor(uv.x / size.x + 0.5) + floor(uv.y / size.y + 0.5) * 31.0;
		tone = mix(1.0, mix(0.96, 1.04, fract(sin(id * 78.23) * 437.5)), VISIBLE(0.4));
		if (pattern == SLATS) {
			tone *= mix(1.0, mix(0.90, 1.08, texture(noise_tex, vec2(uv.x * 0.22, uv.y * 2.2)).g), VISIBLE(0.2));
		}
		blend = joint;
		height = -joint * 0.010;
	} else if (pattern == PAVER) {
		float row = floor(uv.y / 0.30);
		float u = uv.x + mod(row, 2.0) * 0.30;
		float joint = max(groove(uv.y, 0.30, 0.010), groove(u, 0.60, 0.010)) * VISIBLE(0.2);
		float id = floor(u / 0.60 + 0.5) + floor(uv.y / 0.30 + 0.5) * 31.0;
		tone *= mix(0.97, mix(0.86, 1.06, fract(sin(id * 78.23) * 437.5)), VISIBLE(0.3));
		blend = joint * 0.8 + smoothstep(0.55, 0.9, coarse.g) * 0.3;
		height = fine.g * 0.002 - joint * 0.006;
	} else if (pattern == CARBON) {
		vec2 cell = uv / 0.004;
		float over = step(0.5, fract((floor(cell.x) + floor(cell.y)) * 0.25));
		over = mix(0.5, over, VISIBLE(0.004));
		blend = mix(0.2, 0.8, over);
		rough = mix(0.28, 0.5, over);
	} else if (pattern == CHEVRON) {
		float d = fract((uv.x + abs(uv.y)) / 0.6);
		float edge = fwidth(uv.x + uv.y) / 0.6;
		blend = smoothstep(0.5 - edge, 0.5 + edge, d) - smoothstep(1.0 - edge, 1.0, d);
		height = fine.g * 0.001;
	} else if (pattern == STRATA) {
		// Layers of sediment, bent a little by noise.
		float level = uv.y + texture(noise_tex, uv * 0.022).r * 3.0 + fine.r * 0.08;
		float band = texture(noise_tex, vec2(level * 0.16, 0.37)).g;
		float thin = texture(noise_tex, vec2(level * 0.9, 0.11)).g;
		blend = smoothstep(0.36, 0.62, band * 0.7 + thin * 0.3);
		tone *= mix(0.72, 1.15, fine.g);
		height = fine.g * 0.02 + thin * 0.03;
	} else if (pattern == FACADE || pattern == CURTAIN) {
		vec2 size = pattern == FACADE ? vec2(3.0, 3.3) : vec2(1.5, 3.3);
		vec2 cell = floor(uv / size);
		vec2 q = fract(uv / size) * size;
		vec2 low = pattern == FACADE ? vec2(0.65, 0.95) : vec2(0.05, 0.10);
		vec2 high = size - (pattern == FACADE ? vec2(0.65, 0.55) : vec2(0.05, 0.55));
		vec2 inside = step(low, q) * step(q, high);
		float window = inside.x * inside.y;
		vec2 edge = min(q - low, high - q);
		float frame = window * (1.0 - step(0.07, min(edge.x, edge.y)));
		frame = max(frame, window * step(abs(q.x - size.x * 0.5), 0.03) * (pattern == FACADE ? 1.0 : 0.0));
		frame *= VISIBLE(0.6);
		float id = fract(sin(dot(cell, vec2(12.99, 78.23))) * 437.58);
		float pane = window * (1.0 - frame);
		// Sill below each window.
		float sill = inside.x * step(low.y - 0.12, q.y) * step(q.y, low.y) * (pattern == FACADE ? 1.0 : 0.0);
		tone *= mix(1.0, 1.25, sill);
		blend = max(frame, pattern == CURTAIN ? 1.0 - window : 0.0);
		height = fine.g * 0.002 * (1.0 - pane) - pane * 0.05;
		rough = mix(rough, 0.08 + id * 0.05, pane);
		metal = mix(metal, 0.55, pane);
		tone = mix(tone, mix(0.10, 0.22, id), pane);
		float lit = step(0.55, fract(id * 7.31)) * night;
		light = mix(vec3(1.0, 0.72, 0.40), vec3(0.75, 0.88, 1.0), step(0.75, fract(id * 3.7))) * pane * lit * mix(0.25, 1.0, fract(id * 5.1));
	}

	// Occlusion baked in Blender arrives in the vertex colour; it is white elsewhere.
	float shade = COLOR.r;
	ALBEDO = mix(color_a, color_b, clamp(blend, 0.0, 1.0)) * tone * mix(0.55, 1.0, shade);
	AO = shade;
	AO_LIGHT_AFFECT = 0.15;
	ROUGHNESS = clamp(rough + (fine.b - 0.5) * 0.15, 0.05, 1.0);
	METALLIC = metal;
	EMISSION = ALBEDO * glow + light;

	// Bump mapping from screen-space derivatives (Mikkelsen), so meshes need no
	// tangents. Faded out where the pattern is smaller than a few pixels.
	float detail = 1.0 - smoothstep(0.01, 0.05, max(fwidth(uv.x), fwidth(uv.y)));
	if (detail > 0.0) {
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		vec3 r1 = cross(py, NORMAL);
		vec3 r2 = cross(NORMAL, px);
		float det = dot(px, r1);
		vec3 gradient = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
		NORMAL = normalize(abs(det) * NORMAL - bump * detail * gradient);
	}
}
