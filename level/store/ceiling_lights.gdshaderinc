// Shared by the ceiling, which draws the light panels, and the floor, which
// reflects them, so the reflections always line up with the panels.

uniform float light_spacing = 4.5;
uniform vec2 light_size = vec2(2.6, 0.8);
// Set by supermarket.gd, so the light panels can stop `light_margin` short of
// every wall: an endless grid ran its outer panels into the walls.
uniform vec2 room_center = vec2(0.0);
uniform float room_half_size = 11.0;
uniform float light_margin = 1.0;

// `soft` is how far, in world units, a panel's edge fades in and out.
float ceiling_light(vec2 p, float soft) {
	vec2 count = floor((2.0 * (room_half_size - light_margin) - light_size) / light_spacing) + 1.0;
	vec2 q = (p - room_center) / light_spacing + (count - 1.0) * 0.5;
	// Clamped, so points past the last panel measure from it and fall outside.
	vec2 index = clamp(round(q), vec2(0.0), count - 1.0);
	vec2 outside = abs(q - index) * light_spacing - light_size * 0.5;
	// Never exactly 0: smoothstep needs its two edges apart.
	soft = max(soft, 1e-4);
	vec2 inside = 1.0 - smoothstep(-soft, soft, outside);
	return inside.x * inside.y;
}
