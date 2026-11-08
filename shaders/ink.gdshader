// Ink lines wherever the depth or the surface direction jumps. It's drawn by
// a quad stuck in front of the camera, so every view gets it.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
// Forward+ only; the browser build uses hull_outline.gdshader on characters instead
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform sampler2D normal_texture : filter_nearest, repeat_disable;
#else
uniform sampler2D normal_texture : hint_normal_roughness_texture, filter_nearest, repeat_disable;
#endif
uniform vec4 ink : source_color = vec4(0.2, 0.14, 0.24, 0.9);
uniform float thickness = 1.0;
uniform float depth_edge = 0.08;     // how big a bend in the depth counts
uniform float normal_edge = 0.5;
uniform float fade_start = 14.0;     // metres; far lines get noisy so they fade
uniform float fade_end = 35.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float view_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_texture, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 normal_at(vec2 uv) {
	return texture(normal_texture, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec2 px = thickness / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	float d = view_depth(uv, INV_PROJECTION_MATRIX);
	// 1/depth is flat across a plane, so a bend in it means a corner or an edge
	float iz = 1.0 / d;
	float il = 1.0 / view_depth(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float ir = 1.0 / view_depth(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float iu = 1.0 / view_depth(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float id = 1.0 / view_depth(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float bend = (abs(il + ir - 2.0 * iz) + abs(iu + id - 2.0 * iz)) / iz;
	float near = max(max(il, ir), max(iu, id));
	// only draw on the near side of an edge, so the line hugs the object
	float depth_line = smoothstep(depth_edge, depth_edge * 2.0, bend) * step(near, iz * 1.02);
	vec3 n = normal_at(uv);
	float turn = max(max(1.0 - dot(n, normal_at(uv - vec2(px.x, 0.0))), 1.0 - dot(n, normal_at(uv + vec2(px.x, 0.0)))),
		max(1.0 - dot(n, normal_at(uv - vec2(0.0, px.y))), 1.0 - dot(n, normal_at(uv + vec2(0.0, px.y)))));
	float normal_line = smoothstep(normal_edge, normal_edge + 0.2, turn);
	float line = max(depth_line, normal_line) * (1.0 - smoothstep(fade_start, fade_end, d));
	// grass and floor decals mark themselves with zero roughness: no lines on them.
	// Characters mark themselves 0.5 and draw their own silhouette, so no
	// lines on them or right next to them either.
	float w = texture(normal_texture, uv).w;
	line *= step(0.75, w);
	float wl = texture(normal_texture, uv - vec2(px.x, 0.0)).w;
	float wr = texture(normal_texture, uv + vec2(px.x, 0.0)).w;
	float wu = texture(normal_texture, uv - vec2(0.0, px.y)).w;
	float wd = texture(normal_texture, uv + vec2(0.0, px.y)).w;
	float near_char = step(abs(wl - 0.5), 0.15) + step(abs(wr - 0.5), 0.15) + step(abs(wu - 0.5), 0.15) + step(abs(wd - 0.5), 0.15);
	line *= 1.0 - min(near_char, 1.0);
	ALBEDO = ink.rgb;
	ALPHA = line * ink.a;
}
