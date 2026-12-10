shader_type spatial;

render_mode unshaded, blend_mix, cull_disabled;

uniform vec4 line_color : source_color = vec4(0.2, 0.8, 1.0, 1.0);
// Distance from one dash to the next, in world units. Measured in the world
// rather than along the mesh, so dashes keep their size however long the line is.
uniform float dash_spacing = 0.2;
// Share of each spacing that is dash (the rest is gap).
uniform float dash_length = 0.5;
// Dashes per second the pattern moves down the line.
uniform float speed = 1.0;

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	// Adding time moves each dash to a lower height: the pattern flows down.
	float pattern = fract(world_y / dash_spacing + TIME * speed);
	float dash = step(pattern, dash_length);

	ALBEDO = line_color.rgb;
	ALPHA = dash * line_color.a;
}
