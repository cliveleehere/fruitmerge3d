// World-space grid for the play field's floor and walls.
// Lines are placed by world position, so squares are the same real size on
// every surface and line up with the floor (at 0) and the walls when they
// stand on a line.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.78);
uniform vec3 line_color : source_color = vec3(0.32);
// Distance between thin lines and between thick lines, in world units.
uniform float minor_spacing = 0.25;
uniform float major_spacing = 1.0;
// Line widths in screen pixels, so lines stay crisp at any distance.
uniform float minor_width = 1.0;
uniform float major_width = 2.5;
// How dark thin lines are compared to thick ones (0 = invisible, 1 = same).
uniform float minor_strength : hint_range(0.0, 1.0) = 0.5;
// How dark thick lines are (0 = none: every line is a thin one, as on the floor).
uniform float major_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Coverage (0..1) of grid lines with the given spacing and pixel width.
float grid(vec3 p, vec3 n, float spacing, float width) {
	vec3 coord = p / spacing;
	// Screen-space size of one grid unit; guarded because the axis along the
	// surface normal doesn't change across the surface.
	vec3 fw = max(fwidth(coord), vec3(1e-5));
	// Distance to the nearest line, in pixels.
	vec3 dist = abs(fract(coord - 0.5) - 0.5) / fw;
	vec3 lines = clamp(width * 0.5 + 0.5 - dist, 0.0, 1.0);
	// Ignore the axis along the normal: on the floor y is constant (0), which
	// would otherwise make the whole floor a line.
	vec3 along_surface = 1.0 - abs(n);
	lines *= along_surface;
	return max(max(lines.x, lines.y), lines.z);
}

void fragment() {
	vec3 n = normalize(world_normal);
	float minor = grid(world_pos, n, minor_spacing, minor_width) * minor_strength;
	float major = grid(world_pos, n, major_spacing, major_width) * major_strength;
	ALBEDO = mix(base_color, line_color, max(minor, major));
}
