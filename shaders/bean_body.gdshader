// A bean's body: the toon look plus a painted mouth, so the face is part of
// the body instead of bits stuck on the front of it. Distances, not images,
// so it stays sharp at any size.
shader_type spatial;

#define FACE

varying vec3 obj_pos;

uniform float mouth_y = 0.85;        // height on the body, in the body's own metres
uniform float mouth_w = 0.17;        // half width
uniform float mouth_open : hint_range(0.0, 1.6) = 0.0;
uniform float mouth_curve : hint_range(-1.0, 1.0) = 1.0;   // smile up, frown down
uniform float mouth_tilt = 0.0;      // radians, for a smirk
uniform bool grin = false;           // open, but only the bottom half (a big D)
uniform bool tongue = false;
uniform vec4 mouth_color : source_color = vec4(0.231, 0.078, 0.141, 1.0);
uniform vec4 tongue_color : source_color = vec4(0.949, 0.478, 0.576, 1.0);
uniform vec4 lip_color : source_color = vec4(0.09, 0.23, 0.48, 1.0);
uniform float lip_w = 0.012;

float ellipse(vec2 q, vec2 r) {
	return (length(q / r) - 1.0) * min(r.x, r.y);
}

void face(inout vec3 c) {
	if (obj_pos.z > -0.1) {
		return;
	}
	vec2 q = obj_pos.xy - vec2(0.0, mouth_y);
	float cs = cos(mouth_tilt);
	float sn = sin(mouth_tilt);
	q = vec2(cs * q.x + sn * q.y, -sn * q.x + cs * q.y);
	float d;
	float h = mix(0.02, 0.16, mouth_open);
	if (mouth_open > 0.01) {
		d = ellipse(q, vec2(mouth_w, h));
		if (grin) {
			d = max(d, q.y);
		}
	} else {
		// a line with round ends, bent into a smile or a frown
		float bend = q.y - mouth_curve * 0.35 * q.x * q.x / mouth_w;
		d = length(vec2(max(abs(q.x) - mouth_w, 0.0), bend)) - 0.02;
	}
	float aa = max(fwidth(d), 0.0005);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	vec3 m = mouth_color.rgb;
	if (tongue && mouth_open > 0.01) {
		float t = ellipse(q - vec2(0.0, -0.7 * h), vec2(0.55 * mouth_w, 0.45 * h));
		m = mix(m, tongue_color.rgb, 1.0 - smoothstep(-aa, aa, max(t, d)));
	}
	c = mix(c, m, inside);
	// an open mouth gets a rim of the bean's ink colour; a closed one is just a line
	float ring = mouth_open > 0.01 ? 1.0 - smoothstep(lip_w - aa, lip_w + aa, abs(d)) : 0.0;
	c = mix(c, lip_color.rgb, ring);
}

#include "res://shaders/toon.gdshaderinc"
