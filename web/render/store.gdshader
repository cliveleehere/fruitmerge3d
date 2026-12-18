shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform int part = 0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (part == 0) {
		float band = abs(world.y - 3.8);
		vec3 paint = band < 0.4 || world.y < 0.3 ? vec3(0.14, 0.50, 0.30) : vec3(0.94, 0.91, 0.82);
		ALBEDO = band < 0.12 ? vec3(1.0, 0.78, 0.20) : paint;
	} else if (part == 1) {
		vec2 panel = abs(fract(world.xz / 4.5 + 0.5) - 0.5);
		ALBEDO = panel.x < 0.29 && panel.y < 0.09 ? vec3(1.0, 1.0, 0.97) : vec3(0.86);
	} else {
		vec2 tile = world.xz / 1.5;
		vec2 edge = abs(fract(tile) - 0.5);
		float grout = smoothstep(0.47, 0.47 + max(fwidth(tile.x), 0.01), max(edge.x, edge.y));
		vec3 color = mix(vec3(0.84, 0.83, 0.79), vec3(0.63, 0.74, 0.69), mod(floor(tile.x) + floor(tile.y), 2.0));
		ALBEDO = mix(color, vec3(0.49), grout);
	}
}
