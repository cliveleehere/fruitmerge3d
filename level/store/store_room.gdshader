// Unshaded, so it's evenly lit like a shop. Placed by world position, so all
// walls line up.
shader_type spatial;
render_mode unshaded;

uniform int part = 0;
uniform vec3 wall_color : source_color = vec3(0.96, 0.93, 0.84);
uniform vec3 trim_color : source_color = vec3(0.14, 0.5, 0.3);
uniform vec3 stripe_color : source_color = vec3(1.0, 0.78, 0.2);
uniform vec3 ceiling_color : source_color = vec3(0.86, 0.86, 0.84);
uniform vec3 light_color : source_color = vec3(1.0, 1.0, 0.97);
uniform float skirting = 0.3;
uniform float band_bottom = 3.4;
uniform float band_top = 4.2;
uniform sampler2D wall_logo : source_color, filter_linear_mipmap, repeat_disable;
uniform float wall_width = 22.0;
// Centered on the stripe in world space so the logo follows its height.
uniform float logo_size = 2.4;
// Kept big, so the grid and panels don't shimmer from afar.
uniform float ceiling_tile = 1.5;

#include "res://level/store/ceiling_lights.gdshaderinc"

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
		float aa = max(fwidth(y) * 0.65, 0.00001);
		float mid = (band_bottom + band_top) * 0.5;
		float dist = abs(y - mid);
		float half_band = (band_top - band_bottom) * 0.5;
		col = mix(col, trim_color, 1.0 - smoothstep(half_band - aa, half_band + aa, dist));
		col = mix(col, stripe_color, 1.0 - smoothstep(0.12 - aa, 0.12 + aa, dist));
		vec2 logo_uv = vec2((UV.x - 0.5) * wall_width, mid - y) / logo_size + 0.5;
		vec4 logo = texture(wall_logo, logo_uv);
		float inside_logo = step(0.0, logo_uv.x) * step(logo_uv.x, 1.0) * step(0.0, logo_uv.y) * step(logo_uv.y, 1.0);
		col = mix(col, logo.rgb, logo.a * inside_logo);
		ALBEDO = col;
	} else {
		vec2 p = world_pos.xz;
		vec3 col = mix(ceiling_color, ceiling_color * 0.8, lines(p / ceiling_tile, 0.02));
		ALBEDO = mix(col, light_color, ceiling_light(p, 0.0));
	}
}
