// The supermarket's floor: big glossy checkerboard tiles with thin grout
// lines, placed by world position. Far away, where tiles would shimmer, the
// checkerboard fades to the average of its two colours.
shader_type spatial;

uniform vec3 tile_a : source_color = vec3(0.95, 0.94, 0.9);
uniform vec3 tile_b : source_color = vec3(0.72, 0.84, 0.78);
uniform vec3 grout_color : source_color = vec3(0.55, 0.56, 0.54);
// Big tiles and a wide grout line: small ones shimmer when seen from afar.
uniform float tile_size = 1.5;
// Grout line width, as a share of a tile.
uniform float grout_width = 0.04;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz / tile_size;
	vec2 cell = floor(p);
	float checker = mod(cell.x + cell.y, 2.0);
	// How many tiles one pixel covers: fade detail out as that grows.
	float blur = clamp(length(fwidth(p)) * 1.5, 0.0, 1.0);
	checker = mix(checker, 0.5, blur);
	vec2 f = abs(fract(p) - 0.5);
	float edge = 0.5 - max(f.x, f.y);  // Distance to the tile's edge.
	float grout = (1.0 - smoothstep(grout_width * 0.5, grout_width * 0.5 + fwidth(p.x), edge)) * (1.0 - blur);
	ALBEDO = mix(mix(tile_a, tile_b, checker), grout_color, grout);
	ROUGHNESS = mix(0.25, 0.8, grout);
	SPECULAR = 0.6;
}
