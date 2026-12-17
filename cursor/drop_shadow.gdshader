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
uniform vec2 radii = vec2(0.1);
uniform vec2 heading = vec2(1.0, 0.0);
uniform int shape : hint_enum("Round", "Lemon", "Peach", "Dragonfruit") = 0;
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

	vec2 offset = world.xz - center_xz;
	vec2 side = vec2(-heading.y, heading.x);
	vec2 local = vec2(dot(offset, heading), dot(offset, side));
	vec2 p = local / radii;
	if (shape == 1) {
		// Match make_lemon.gd: the body ends at 0.60, with rounded nubs
		// extending 0.07 at the stem (+X) and 0.10 at the blossom (-X).
		float tip = p.x > 0.0 ? 0.07 : 0.10;
		// Narrow the tips slightly so the soft edge leaves a visible shoulder.
		float nub = 1.0 - smoothstep(0.05, 0.27, abs(p.y));
		p.x *= 0.70 / (0.60 + tip * nub);
	} else if (shape == 2) {
		// The peach's crease faces +X, between two rounded cheeks.
		float crease = (1.0 - smoothstep(0.0, 0.32, abs(p.y))) * smoothstep(0.0, 0.5, p.x);
		p.x *= 1.05 + 0.16 * crease;
	} else if (shape == 3) {
		// The outer bracts (9 through 16) spiral around the upright fruit
		// at the golden angle, as in make_dragonfruit.gd.
		vec2 direction = p / max(length(p), 0.0001);
		float nearest = 0.0;
		for (int i = 9; i <= 16; i++) {
			float angle = float(i) * 2.39996;
			nearest = max(nearest, dot(direction, vec2(cos(angle), sin(angle))));
		}
		float bract = max(0.0, 1.0 - 3.2 * sqrt(max(0.0, 2.0 - 2.0 * nearest)));
		p /= 0.83 + 0.15 * bract * bract;
	}
	float dist = length(p);
	float inside = 1.0 - smoothstep(1.0 - softness, 1.0, dist);
	inside *= step(bottom_y, world.y) * step(world.y, top_y);

	ALBEDO = mix(vec3(1.0), shade, inside);
}
