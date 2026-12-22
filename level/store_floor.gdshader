// Unshaded, like the walls and ceiling: the scene's lights are aimed for the
// fruit, and on the floor they left a bright glare and uneven patches.
shader_type spatial;
render_mode unshaded;

uniform vec3 tile_a : source_color = vec3(0.95, 0.94, 0.9);
uniform vec3 tile_b : source_color = vec3(0.72, 0.84, 0.78);
uniform vec3 grout_color : source_color = vec3(0.55, 0.56, 0.54);
// Big tiles and a wide grout line: small ones shimmer when seen from afar.
uniform float tile_size = 1.5;
uniform float grout_width = 0.04;

// The ceiling lights' reflections, faked: a real reflection (a mirror camera
// or screen-space reflections) would draw the scene again, and the
// Compatibility renderer has no screen-space reflections.
#include "res://level/ceiling_lights.gdshaderinc"
uniform float ceiling_y = 6.0;
// Share of the real ceiling height the reflections are placed at. A true
// mirror (1) puts them as far below the floor as the ceiling is above it, which
// from the play field bunched them up away from their panels; lower spreads
// them out towards the floor under each panel.
uniform float reflection_depth : hint_range(0.0, 1.0) = 0.5;
uniform vec3 reflection_color : source_color = vec3(1.0, 1.0, 0.97);
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.75;
// How blurred the reflections are, in metres of edge fade: a polished floor
// isn't a mirror.
uniform float gloss_blur = 0.35;
// Below 1, so the reflections, at full brightness, stand out on the pale tiles.
uniform float tile_brightness = 0.88;
uniform float cart_shadow_half_width = 0.8;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz / tile_size;
	vec2 cell = floor(p);
	float checker = mod(cell.x + cell.y, 2.0);
	// Fade the detail out where a pixel covers much of a tile, or it shimmers.
	float blur = clamp(length(fwidth(p)) * 1.5, 0.0, 1.0);
	checker = mix(checker, 0.5, blur);
	vec2 f = abs(fract(p) - 0.5);
	float edge = 0.5 - max(f.x, f.y);
	float grout = (1.0 - smoothstep(grout_width * 0.5, grout_width * 0.5 + fwidth(p.x), edge)) * (1.0 - blur);
	vec3 tiles = mix(mix(tile_a, tile_b, checker), grout_color, grout) * tile_brightness;
	vec3 view = world_pos - CAMERA_POSITION_WORLD;
	vec2 seen = world_pos.xz + view.xz * (ceiling_y - world_pos.y) * reflection_depth / max(-view.y, 1e-4);
	// Softened further where the reflection is small on screen, so far-off
	// panels blur rather than shimmer.
	float soft = gloss_blur + length(fwidth(seen));
	// The rough grout reflects less than the glazed tiles.
	float shine = ceiling_light(seen, soft) * reflection_strength * (1.0 - 0.7 * grout);
	// The replay camera excludes shelf layer 4, including its baked shadows.
	float shelf_shade = (CAMERA_VISIBLE_LAYERS & 8u) != 0u ? COLOR.r : 1.0;
	// A soft contact shadow under the cart, including the padded wheel footprint.
	vec2 cart_delta = abs(world_pos.xz - room_center);
	vec2 outside_cart = max(cart_delta - vec2(cart_shadow_half_width * 0.65), vec2(0.0));
	float cart_shade = 1.0 - 0.38 * (1.0 - smoothstep(0.0, 0.55, length(outside_cart)));
	ALBEDO = mix(tiles, reflection_color, shine) * shelf_shade * cart_shade;
}
