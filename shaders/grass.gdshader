// Tufts of cartoon grass. Darker at the root, lighter at the tip, swaying in
// the wind in big slow waves. Every blade uses the ground's normal so the
// field shades as one soft carpet instead of a thousand little cards. It
// stays out of the depth buffer so the ink lines leave it alone.
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

uniform vec4 root_color : source_color = vec4(0.22, 0.48, 0.2, 1.0);
uniform vec4 tip_color : source_color = vec4(0.62, 0.86, 0.36, 1.0);
uniform vec4 shade_color : source_color = vec4(0.5, 0.48, 0.8, 1.0);
uniform float shade_strength : hint_range(0.0, 1.0) = 0.5;
uniform float sway = 0.25;
uniform float wind_speed = 1.3;
uniform vec2 wind_dir = vec2(0.8, 0.6);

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
	float h = UV.y * UV.y;
	float gust = noise(world_pos.xz * 0.08 - wind_dir * TIME * wind_speed * 0.15);
	float wave = sin(TIME * wind_speed * 2.0 + dot(world_pos.xz, wind_dir) * 0.4) * 0.4 + gust;
	vec3 push = vec3(wind_dir.x, 0.0, wind_dir.y) * wave * sway * h;
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * push);
	NORMAL = (inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
}

void fragment() {
	float patchy = noise(world_pos.xz * 0.15) * 0.5 + noise(world_pos.xz * 0.7) * 0.5;
	vec3 tip = mix(tip_color.rgb, tip_color.rgb * vec3(1.1, 1.05, 0.7), patchy);
	ALBEDO = mix(root_color.rgb, tip, UV.y);
	ALPHA = 1.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float lit = smoothstep(0.0, 0.1, dot(NORMAL, LIGHT)) * smoothstep(0.25, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += mix(shade_color.rgb * (1.0 - shade_strength), vec3(1.0), lit) * LIGHT_COLOR / PI;
}
