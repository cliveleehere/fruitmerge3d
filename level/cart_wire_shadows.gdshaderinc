// Fake shadows of the cart's wires on its fabric, seen from inside, so the
// player can judge the size of the cart and the fruit against them. Shared by
// the sides (cart_side.gdshader) and the floor (cart_floor.gdshader). Set by
// PlayField from the same numbers that place the wires, so they line up.

// Darkening right under a wire.
uniform float wire_shadow_strength : hint_range(0.0, 1.0) = 0.0;
// The panel's size in metres, along UV's x and y.
uniform vec2 panel_size = vec2(1.0);
// Grid lines between the panel's edges, across x and up y.
uniform int grid_columns = 4;
uniform int grid_rows = 5;
// Shadow widths in metres: the thin grid wires, and the frame round the
// edges (and the diagonal).
uniform float wire_shadow_width = 0.03;
uniform float frame_shadow_width = 0.05;
// 1 for a diagonal from UV (0, 0) to (1, 1), -1 from (1, 0) to (0, 1), 0 for
// none.
uniform float diagonal = 0.0;

float _shadow_line(float distance_m, float width) {
	// Soft-edged like a real shadow, with enough blur to never alias.
	float blur = width * 0.5 + fwidth(distance_m);
	return 1.0 - smoothstep(width * 0.25, width * 0.5 + blur, distance_m);
}

// 0 in the open, up to 1 right under a wire.
float wire_shadow(vec2 uv) {
	vec2 cells = vec2(float(grid_columns + 1), float(grid_rows + 1));
	vec2 grid = abs(fract(uv * cells + 0.5) - 0.5) / cells * panel_size;
	float shadow = max(_shadow_line(grid.x, wire_shadow_width), _shadow_line(grid.y, wire_shadow_width));
	vec2 edge = min(uv, 1.0 - uv) * panel_size;
	shadow = max(shadow, _shadow_line(min(edge.x, edge.y), frame_shadow_width));
	if (diagonal != 0.0) {
		float along = diagonal > 0.0 ? uv.x : 1.0 - uv.x;
		float across = abs(uv.y - along) * panel_size.x * panel_size.y / length(panel_size);
		shadow = max(shadow, _shadow_line(across, frame_shadow_width));
	}
	return shadow * wire_shadow_strength;
}
