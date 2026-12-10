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

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Position along the dash pattern at height y: dash where fract() <= dash_length.
// Adding time moves each dash to a lower height: the pattern flows down.
float pattern_at(float y) {
	return y / dash_spacing + TIME * speed;
}

void fragment() {
	float u = pattern_at(world_pos.y);
	float dash = step(fract(u), dash_length);

	if (!FRONT_FACING) {
		// Inside wall of the tube. The dashes are slices of a hollow tube, so
		// looking into one from its end would show this wall, and through it,
		// where the wall is in a gap, the scene behind: a hole. Instead, treat
		// every dash as a solid piece: colour this pixel if the view ray passed
		// through a dash between entering the tube and reaching here.
		vec3 axis = MODEL_MATRIX[3].xyz;
		vec3 ray = world_pos - CAMERA_POSITION_WORLD;
		// Where the ray enters the (vertical) tube: solve for the first t in
		// camera + t * ray at the tube's radius, measured across (x and z).
		vec2 o = CAMERA_POSITION_WORLD.xz - axis.xz;
		vec2 d = ray.xz;
		float r = length(world_pos.xz - axis.xz);
		float a = dot(d, d);
		float b = dot(o, d);
		float c = dot(o, o) - r * r;
		float t_enter = (-b - sqrt(max(b * b - a * c, 0.0))) / max(a, 1e-6);
		float y_enter = CAMERA_POSITION_WORLD.y + t_enter * ray.y;
		// It can't have entered above the top or below the bottom of the line.
		float top = (MODEL_MATRIX * vec4(0.0, 0.5, 0.0, 1.0)).y;
		float bottom = (MODEL_MATRIX * vec4(0.0, -0.5, 0.0, 1.0)).y;
		y_enter = clamp(y_enter, bottom, top);
		// Did the pattern pass through a dash between the two heights? Each
		// period starts with a dash, so it did if it crossed into a new period
		// or started inside a dash.
		float u_enter = pattern_at(y_enter);
		float lo = min(u, u_enter);
		float hi = max(u, u_enter);
		if (floor(hi) > floor(lo) || fract(lo) <= dash_length) {
			dash = 1.0;
		}
	}

	ALBEDO = line_color.rgb;
	ALPHA = dash * line_color.a;
}
