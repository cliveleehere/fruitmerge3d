shader_type spatial;
render_mode unshaded, blend_mul, shadows_disabled, depth_draw_never, fog_disabled;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec2 center_xz;
uniform vec2 radii;
uniform vec2 heading;
uniform float top_y;
uniform float bottom_y;

// A soft ellipse projected onto both the floor and the fruit pile.
void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 delta = world.xz - center_xz;
	vec2 uv = vec2(dot(delta, heading), dot(delta, vec2(-heading.y, heading.x))) / radii;
	float mask = (1.0 - smoothstep(0.42, 1.0, dot(uv, uv))) * step(bottom_y, world.y) * step(world.y, top_y);
	ALBEDO = vec3(1.0) - vec3(0.45, 0.45, 0.4) * mask;
}
