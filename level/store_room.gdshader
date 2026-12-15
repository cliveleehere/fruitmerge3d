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

#include "res://level/ceiling_lights.gdshaderinc"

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
		// Soften each painted edge across roughly one screen pixel.
		float aa = max(fwidth(y) * 0.65, 0.00001);
		float mid = (band_bottom + band_top) * 0.5;
		float dist = abs(y - mid);
		float half_band = (band_top - band_bottom) * 0.5;
		col = mix(col, trim_color, 1.0 - smoothstep(half_band - aa, half_band + aa, dist));
		col = mix(col, stripe_color, 1.0 - smoothstep(0.12 - aa, 0.12 + aa, dist));
		ALBEDO = col;
	} else {
		vec2 p = world_pos.xz;
		vec3 col = mix(ceiling_color, ceiling_color * 0.8, lines(p / ceiling_tile, 0.02));
		ALBEDO = mix(col, light_color, ceiling_light(p, 0.0));
	}
}
