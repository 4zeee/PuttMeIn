// The game's look: flat colour, a hard split between light and shade with
// cool purple shadows, a warm rim on the lit side, and a bit of painted grain
// so big surfaces aren't dead flat.
// Shared by toon.gdshader and toon_cutout.gdshader.
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 shade_color : source_color = vec4(0.56, 0.5, 0.82, 1.0);
uniform float shade_strength : hint_range(0.0, 1.0) = 0.28;
uniform float terminator : hint_range(-1.0, 1.0) = 0.04;
uniform float softness : hint_range(0.0, 0.5) = 0.03;
uniform float highlight : hint_range(0.0, 1.0) = 0.1;
uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.75, 1.0);
uniform float rim : hint_range(0.0, 1.0) = 0.2;
uniform vec2 rim_range = vec2(0.55, 0.62);    // where on the silhouette the rim starts and is full
// a touch darker at the feet and lighter at the top (the beans use it for some volume)
uniform float height_tint : hint_range(0.0, 0.3) = 0.0;
uniform float height_top = 1.6;
uniform float grain : hint_range(0.0, 0.5) = 0.015;
uniform float grain_scale = 2.5;
// decals lying on a surface (turf offcuts) turn this off so their edges get no ink
uniform bool outlined = true;
// what the screen ink reads from roughness: 1 for the world, 0.5 for the
// characters (they get a silhouette of their own instead of lines inside)
uniform float ink_id = 1.0;

varying vec3 world_pos;
varying float upright;      // 1 for walls, 0 for floors and roofs
varying float local_y;
// a shader that defines FACE declares `varying vec3 obj_pos` and a
// face(inout vec3 c) before including this

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_y = VERTEX.y;
#ifdef FACE
	obj_pos = VERTEX;
#endif
	upright = 1.0 - smoothstep(0.45, 0.85, abs(normalize(MODEL_NORMAL_MATRIX * NORMAL).y));
}

void fragment() {
	vec4 tex = texture(base_texture, UV);
	vec3 c = base_color.rgb * tex.rgb;
#ifdef CUTOUT
	ALPHA = tex.a * base_color.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#endif
	float n = noise(world_pos * grain_scale) * 0.65 + noise(world_pos * grain_scale * 4.3) * 0.35;
	c *= 1.0 + (n - 0.5) * 2.0 * grain;
	c *= mix(1.0 - height_tint, 1.0 + height_tint * 0.6, clamp(local_y / height_top, 0.0, 1.0));
#ifdef FACE
	face(c);
#endif
	ALBEDO = c;
	ROUGHNESS = outlined ? ink_id : 0.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
#ifdef FACE
	// characters take cast shadows softly and only partly, so a hat brim
	// doesn't cut a hard line across the face
	float lit = smoothstep(terminator - softness, terminator + softness, ndl) * mix(1.0, smoothstep(0.05, 0.95, ATTENUATION), 0.6);
#else
	float lit = smoothstep(terminator - softness, terminator + softness, ndl) * smoothstep(0.25, 0.6, ATTENUATION);
#endif
	float hi = smoothstep(0.75 - softness, 0.75 + softness, ndl) * lit * highlight;
	vec3 shade = mix(shade_color.rgb * (1.0 - shade_strength), vec3(1.0), lit) + hi;
	// shadows go cool, and the edge where light turns to shade goes a little warm
	float term = clamp(1.0 - abs(ndl - terminator) / 0.12, 0.0, 1.0);
	shade += vec3(1.0, 0.55, 0.36) * 0.18 * term * (1.0 - lit);
	// a lamp only reaches so far: fade its whole contribution with distance,
	// or its shade colour lands on every screen tile it's been handed and
	// draws blocky steps. For the sun, attenuation is just the shadow.
	float reach = LIGHT_IS_DIRECTIONAL ? 1.0 : clamp(ATTENUATION, 0.0, 1.0);
	DIFFUSE_LIGHT += shade * LIGHT_COLOR / PI * reach;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	SPECULAR_LIGHT += rim_color.rgb * smoothstep(rim_range.x, rim_range.y, edge) * lit * rim * upright * LIGHT_COLOR / PI;
}
