// Wires placed by world position, so they keep their spacing however the
// panels are sized. Laid out like a real cart's: upright wires on the walls
// with a few thicker horizontal bars, and wires running one way on the floor;
// an even grid looked like a cage and was much busier. Only the wires are
// drawn, and only from inside the cart: a panel seen from outside stands
// between the camera and the fruit, so it isn't drawn at all.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never;

uniform vec3 wire_color : source_color = vec3(0.86, 0.88, 0.92);
uniform float wire_spacing = 0.14;
// In screen pixels, so wires stay crisp at any distance.
uniform float wire_width = 1.6;
uniform vec3 bar_color : source_color = vec3(0.95, 0.96, 0.98);
uniform float bar_width = 4.0;
uniform int bar_count = 2;
uniform float wire_alpha : hint_range(0.0, 1.0) = 0.8;
// A panel seen at a slant squeezes its wires into dense, shimmering stripes,
// so it fades out: fully gone when facing the camera less than slant_hidden
// (the cosine of the angle to the view), fully shown above slant_shown.
uniform float slant_hidden : hint_range(0.0, 1.0) = 0.2;
uniform float slant_shown : hint_range(0.0, 1.0) = 0.6;
// Set by PlayField. The bars are spaced evenly between floor and rim.
uniform float floor_y;
uniform float wall_height = 2.0;
// Set by PlayField. Fading by depth relative to the cart's centre, not by
// distance from the camera, keeps the look the same at any zoom.
uniform vec3 cart_center;
uniform float fade_range = 1.0;
// How opaque the wires are at the point nearest the camera, from 1.0 at the
// cart's centre depth and beyond.
uniform float near_alpha : hint_range(0.0, 1.0) = 0.55;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float line(float coord, float width) {
	float dist = abs(fract(coord - 0.5) - 0.5) / max(fwidth(coord), 1e-5);
	return clamp(width * 0.5 + 0.5 - dist, 0.0, 1.0);
}

void fragment() {
	float wire;
	float bar = 0.0;
	if (abs(world_normal.y) > 0.5) {
		wire = line(world_pos.x / wire_spacing, wire_width);
	} else {
		// Across the wall, whichever horizontal axis that is.
		float along = abs(world_normal.x) > abs(world_normal.z) ? world_pos.z : world_pos.x;
		wire = line(along / wire_spacing, wire_width);
		float level = (world_pos.y - floor_y) / wall_height * float(bar_count + 1);
		// None at the floor or the rim, which have their own tubes.
		float inside = step(0.5, level) * step(level, float(bar_count) + 0.5);
		bar = line(level, bar_width) * inside;
	}
	float facing = abs(dot(NORMAL, VIEW));
	float center_depth = -(VIEW_MATRIX * vec4(cart_center, 1.0)).z;
	float nearness = clamp((center_depth + VERTEX.z) / fade_range, 0.0, 1.0);
	// Bars fully opaque and brighter than the wires: as faint as the wires,
	// they were lost among the store floor's grout lines behind them.
	ALBEDO = mix(wire_color, bar_color, bar);
	ALPHA = max(wire * wire_alpha, bar) * smoothstep(slant_hidden, slant_shown, facing)
		* mix(1.0, near_alpha, nearness);
	ROUGHNESS = 0.3;
}
