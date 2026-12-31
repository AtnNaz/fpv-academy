shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "ultra_common.gdshaderinc"
// A window pane with a room behind it. The room is only calculated: the line of sight is
// followed to the walls of a box, or to the blind that hangs behind the glass. UVs are
// metres from the middle of the sill; vertex colour g = kind of room, b = random number.

uniform float daylight = 1.0;            // brightness of the rooms by weather
uniform float night = 0.0;
varying vec3 world;
varying vec3 world_normal;
varying flat float chance;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Bays are repeated; their place makes every window different.
	chance = fract(COLOR.b + hash(floor(MODEL_MATRIX[3].xz * 1.7)));
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 look = -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	vec3 d = vec3(dot(look, right), look.y, max(-dot(look, n), 0.02));
	vec3 p = vec3(UV.x, 1.0 - UV.y, 0.0);  // glTF counts V downwards
	float kind = COLOR.g;                 // 0 ground floor, 0.5 upper floors, 0.9 stairs, 1 entrance hall
	bool hall = kind > 0.95;
	bool stairs = !hall && kind > 0.7;
	// Bricks of random numbers for this window. Both sashes share all but the last digits.
	float a = floor(chance * 40.0) / 40.0;
	float b = fract(a * 7.31 + 0.17);
	float c = fract(a * 13.7 + 0.41);

	// The room.
	vec3 low = hall ? vec3(-3.2, 0.0, 0.0) : vec3(-1.8 - 2.6 * b, -0.95, 0.0);
	vec3 high = hall ? vec3(3.2, 6.9, 9.0) : vec3(1.8 + 2.6 * c, 2.15, stairs ? 3.2 : 6.4);
	vec3 t3 = (mix(low, high, step(0.0, d)) - p) / (d + vec3(1e-5) * sign(d + 1e-6));
	float t = min(t3.x, min(t3.y, t3.z));
	vec3 hit = p + d * t;
	vec3 room;
	if (t == t3.z) {                      // far wall with a board or a door
		room = vec3(0.50, 0.49, 0.45);
		vec2 q = hit.xy;
		if (hall) {
			room = mix(vec3(0.38, 0.33, 0.27), vec3(0.09, 0.10, 0.11), step(abs(fract(q.x * 0.42) - 0.5), 0.24) * step(q.y, 2.3));
			room = mix(room, vec3(0.20), step(abs(q.y - 3.5), 0.22));
		} else {
			float board = step(abs(q.x + 0.3), 1.5) * step(abs(q.y - 0.6), 0.6);
			room = mix(room, b > 0.5 ? vec3(0.07, 0.16, 0.12) : vec3(0.75), board);
		}
	} else if (t == t3.y) {
		if (d.y > 0.0) {                    // ceiling with lamps
			vec2 q = abs(fract(hit.xz * vec2(0.42, 0.42)) - 0.5);
			float lamp = step(q.x, 0.13) * step(q.y, 0.13);
			room = mix(vec3(0.62), vec3(1.5), lamp * step(0.62, hall ? 1.0 : c));
		} else {
			room = hall ? vec3(0.30, 0.29, 0.27) : vec3(0.22, 0.19, 0.16);
		}
	} else {
		room = vec3(0.55, 0.53, 0.47);
	}
	if (!hall && !stairs) {               // heads of chairs and desks against the light
		float s = (1.1 - p.z) / d.z;
		vec2 q = p.xy + d.xy * s;
		float top = -0.16 + 0.24 * step(0.55, fract(q.x * 0.9 + a * 5.0)) * step(0.3, b);
		if (q.y < top && s < t) {
			room = vec3(0.10, 0.075, 0.05);
			hit.z = 1.1;
		}
	}
	room *= exp(-hit.z * (hall ? 0.20 : 0.42)) * (hall ? 0.30 : 0.26);

	// The blind: dense and thin bands by turns, let down to a different height each time.
	float drop = 0.0;
	if (kind < 0.25) {
		drop = c < 0.12 ? 0.04 : mix(0.30, 0.95, b);
	} else if (!hall && !stairs) {
		drop = a < 0.18 ? 0.05 : (a < 0.45 ? mix(0.35, 0.8, b) : 1.0);
	} else if (stairs) {
		drop = a < 0.75 ? 0.0 : 0.3;
	}
	drop *= 1.0 - 0.10 * fract(chance * 40.0) * step(0.5, c) * step(drop, 0.99);
	vec2 q = p.xy + d.xy * (0.07 / d.z);
	float pixel = fwidth(q.y);
	float edge = 1.40 - drop * 1.38;
	float cover = hall ? 0.0 : smoothstep(edge - pixel, edge + pixel, q.y);
	float bar = cover * (1.0 - smoothstep(edge + 0.022, edge + 0.022 + pixel, q.y));
	float zebra = lines(q.y / 0.115 + b, mix(0.40, 0.55, c), pixel / 0.115);
	bool banded = kind < 0.25 || b > 0.72;
	vec3 cloth = mix(vec3(0.60, 0.585, 0.54), vec3(0.66, 0.66, 0.65), c);
	float dense = banded ? mix(0.50, 1.0, zebra) : 0.97;
	cloth *= banded ? mix(0.62, 1.0, zebra) : 0.985 + 0.015 * sin(q.x * 40.0);
	cloth = mix(cloth, vec3(0.72), bar);
	cover *= max(dense, bar);

	float lit = step(0.52, fract(a * 3.7 + 0.2));
	vec3 lamp_light = mix(vec3(1.0, 0.80, 0.55), vec3(0.85, 0.93, 1.0), step(0.6, b));
	vec3 inside = room * daylight + room * lamp_light * night * (hall ? 5.0 : 5.5 * lit);
	ALBEDO = cloth * cover * 0.78;
	EMISSION = inside * vec3(0.90, 1.0, 0.97) * (1.0 - cover) + cloth * cover * lamp_light * night * lit * 0.35;
	// Large panes are never quite flat.
	vec2 wave = texture(noise_tex, (world.xy + world.zz) * 0.10 + a).rg - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(right * (wave.x * 0.030 + (b - 0.5) * 0.012) + vec3(0.0, wave.y * 0.030, 0.0), 0.0)).xyz);
	ROUGHNESS = 0.09;                       // below this the mirrored sun overflows
	SPECULAR = 0.95;
	METALLIC = 0.0;
}
