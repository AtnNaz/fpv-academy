// Shared by the shaders of the detailed school.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
// Light worked out in Blender: the sky with its bounces, and the bounces of the sun.
uniform sampler2D light_sky : repeat_disable, filter_linear;
uniform sampler2D light_sun : repeat_disable, filter_linear;
uniform vec3 sky_color = vec3(0.6);     // by weather
uniform vec3 sun_color = vec3(1.0);

vec3 unpack_light(vec3 c) {
	return c * c * 4.0;
}

// Deep corners a little darker than calculated: the eye, like a camera, sets itself to
// the bright yard in front of them.
vec3 deepen(vec3 light) {
	return light * mix(0.62, 1.0, smoothstep(0.0, 0.30, dot(light, vec3(0.3333))));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Share of a pixel covered by lines of width w around every whole number. Exact at any
// distance, so thin joints neither flicker nor break up.
float lines(float x, float w, float footprint) {
	float f = max(footprint, 1e-4);
	vec2 e = vec2(x + 0.5 * f, x - 0.5 * f) + 0.5 * w;
	vec2 i = floor(e) * w + min(fract(e), vec2(w));
	return clamp((i.x - i.y) / f, 0.0, 1.0);
}

// 0 = the reflected sky is hidden from here, 1 = it is all there.
float open_sky(vec3 light) {
	return smoothstep(0.08, 0.42, dot(light, vec3(0.3333)));
}
