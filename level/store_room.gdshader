// Unshaded, so it's evenly lit like a shop. Placed by world position, so all
// walls line up.
shader_type spatial;
render_mode unshaded;

// 0 = wall, 1 = ceiling.
uniform int part = 0;
uniform vec3 wall_color : source_color = vec3(0.96, 0.93, 0.84);
uniform vec3 trim_color : source_color = vec3(0.14, 0.5, 0.3);
uniform vec3 stripe_color : source_color = vec3(1.0, 0.78, 0.2);
uniform vec3 ceiling_color : source_color = vec3(0.86, 0.86, 0.84);
uniform vec3 light_color : source_color = vec3(1.0, 1.0, 0.97);
uniform float skirting = 0.3;
uniform float band_bottom = 3.4;
uniform float band_top = 4.2;
// Kept big, so the grid and panels don't shimmer from afar.
uniform float ceiling_tile = 1.5;
uniform float light_spacing = 4.5;
uniform vec2 light_size = vec2(2.6, 0.8);
// Set by supermarket.gd, so the light panels can stop `light_margin` short of
// every wall: an endless grid ran its outer panels into the walls.
uniform vec2 room_center = vec2(0.0);
uniform float room_half_size = 11.0;
uniform float light_margin = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float lines(vec2 p, float width) {
	vec2 f = abs(fract(p) - 0.5);
	float edge = 0.5 - max(f.x, f.y);
	return 1.0 - smoothstep(width, width + fwidth(p.x) * 1.5, edge);
}

void fragment() {
	if (part == 0) {
		float y = world_pos.y;
		vec3 col = wall_color * mix(0.92, 1.0, smoothstep(0.0, band_bottom, y));
		col = mix(col, trim_color, step(y, skirting));
		float in_band = step(band_bottom, y) * step(y, band_top);
		col = mix(col, trim_color, in_band);
		float mid = (band_bottom + band_top) * 0.5;
		col = mix(col, stripe_color, step(abs(y - mid), 0.12));
		ALBEDO = col;
	} else {
		vec2 p = world_pos.xz;
		vec3 col = mix(ceiling_color, ceiling_color * 0.8, lines(p / ceiling_tile, 0.02));
		vec2 count = floor((2.0 * (room_half_size - light_margin) - light_size) / light_spacing) + 1.0;
		vec2 q = (p - room_center) / light_spacing + (count - 1.0) * 0.5;
		vec2 index = round(q);
		float inside = step(0.0, min(index.x, index.y)) * step(index.x, count.x - 1.0) * step(index.y, count.y - 1.0);
		vec2 cell = abs(q - index) * light_spacing;
		float panel = step(cell.x, light_size.x * 0.5) * step(cell.y, light_size.y * 0.5) * inside;
		ALBEDO = mix(col, light_color, panel);
	}
}
