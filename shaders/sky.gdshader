// Clouds are static (no TIME) so the sky's radiance isn't recomputed every
// frame, which matters on the GL Compatibility renderer.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.30, 0.55, 0.92);
uniform vec3 horizon_color : source_color = vec3(0.80, 0.90, 0.99);
uniform vec3 below_color : source_color = vec3(0.55, 0.62, 0.55);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_scale = 1.6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, clamp(pow(max(h, 0.0), 0.6), 0.0, 1.0));
	if (h < 0.0) {
		col = mix(horizon_color, below_color, clamp(-h * 5.0, 0.0, 1.0));
	} else {
		vec2 uv = d.xz / (h + 0.12) * cloud_scale;
		float c = fbm(uv);
		c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.22, c);
		float shade = 0.85 + 0.15 * fbm(uv * 2.0 + 7.0);
		col = mix(col, vec3(shade), c * clamp(h * 8.0, 0.0, 1.0) * 0.92);
	}
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += LIGHT0_COLOR * (smoothstep(0.9993, 0.9997, s) * 2.0 + pow(s, 64.0) * 0.25) * float(LIGHT0_ENABLED);
	COLOR = col;
}
