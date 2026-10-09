// Pond water, also used for the milk.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 deep : source_color = vec3(0.10, 0.36, 0.72);
uniform vec3 shallow : source_color = vec3(0.32, 0.62, 0.92);
uniform float wave_scale = 0.35;
uniform float speed = 0.35;
uniform float glint = 0.35;
uniform float glow = 0.0;

varying vec3 world_pos;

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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * wave_scale;
	float n = noise(p + vec2(TIME * speed, TIME * speed * 0.6));
	n = n * 0.6 + 0.4 * noise(p * 2.3 - vec2(TIME * speed * 0.8, -TIME * speed * 0.3));
	ALBEDO = mix(deep, shallow, n);
	ALBEDO += vec3(smoothstep(0.78, 0.92, n)) * glint;
	EMISSION = ALBEDO * glow;
	ROUGHNESS = 0.2;
	SPECULAR = 0.6;
}
