// Looks up the surface behind each pixel in the depth buffer and darkens it if
// it's inside a cylinder around the drop line, rather than drawing a flat
// disc, so the shadow follows the shape of every fruit it falls on.
shader_type spatial;

// Multiplying darkens the surface while keeping its colour, like a real shadow.
render_mode unshaded, blend_mul, cull_back, shadows_disabled, depth_draw_never;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

uniform vec3 shade : source_color = vec3(0.55, 0.55, 0.6);
uniform float softness : hint_range(0.0, 1.0) = 0.35;

uniform vec2 center_xz;
#include "res://cursor/shadow_profile.gdshaderinc"
uniform float top_y = 2.0;
uniform float bottom_y = 0.0;


void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;

	float dist = shadow_distance(world.xz - center_xz);
	float inside = 1.0 - smoothstep(1.0 - softness, 1.0, dist);
	inside *= step(bottom_y, world.y) * step(world.y, top_y);

	ALBEDO = mix(vec3(1.0), shade, inside);
}
