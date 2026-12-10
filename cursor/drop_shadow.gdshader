// Fake drop shadow for the next fruit: darkens whatever lies under the drop
// line (fruits, floor) within the next fruit's footprint, as if lit from
// straight above. Drawn on an invisible cylinder around the line: for each
// pixel it looks up the surface behind it in the depth buffer and darkens it if
// that surface is inside the cylinder. So the shadow follows the shape of every
// fruit it falls on, rather than being a flat disc.
shader_type spatial;

// Multiplying darkens the surface while keeping its colour, like a real shadow.
render_mode unshaded, blend_mul, cull_back, shadows_disabled, depth_draw_never;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

// Colour the surface is multiplied by in the middle of the shadow (white = none).
uniform vec3 shade : source_color = vec3(0.55, 0.55, 0.6);
// Share of the radius over which the edge fades out (0 = hard edge).
uniform float softness : hint_range(0.0, 1.0) = 0.35;

// Set by the cursor every frame, in world units.
uniform vec2 center_xz;
uniform float radius = 0.1;
uniform float top_y = 2.0;
uniform float bottom_y = 0.0;

void fragment() {
	// The visible surface behind this pixel, in world space.
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;

	// Inside the footprint (and between the top of the walls and the floor)?
	float dist = length(world.xz - center_xz);
	float inside = 1.0 - smoothstep(radius * (1.0 - softness), radius, dist);
	inside *= step(bottom_y, world.y) * step(world.y, top_y);

	ALBEDO = mix(vec3(1.0), shade, inside);
}
