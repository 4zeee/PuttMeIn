// The characters' silhouette line, on every renderer: the mesh drawn again
// inside out and pushed out a couple of pixels, in a dark shade of their colour.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec4 ink : source_color = vec4(0.2, 0.14, 0.24, 1.0);
uniform float width = 1.8;           // roughly pixels at 900p
// push straight out from the middle instead of along the normals, for hard
// edged meshes (hats) whose split normals would crack the hull open
uniform bool radial = false;
uniform float fade_start = 20.0;     // metres; thinner far away
uniform float fade_end = 45.0;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * (radial ? normalize(VERTEX) : NORMAL));
	float dist = -v.z;
	float fade = 1.0 - 0.6 * smoothstep(fade_start, fade_end, dist);
	// a pixel covers about 0.0017 of the distance at the default fov
	v.xyz += n * width * 0.0017 * dist * fade;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = ink.rgb;
}
