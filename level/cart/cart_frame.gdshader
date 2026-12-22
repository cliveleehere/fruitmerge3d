// The cart's top rim, corner posts and handle, which turn see-through (not
// invisible: they still outline the cart) while they stand between the camera
// and the fruit (see cart_fade.gdshaderinc). No depth write, so a see-through
// part never hides what is drawn behind it after it.
shader_type spatial;
render_mode blend_mix, shadows_disabled;

#include "res://level/cart/cart_fade.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.1);
uniform float roughness : hint_range(0.0, 1.0) = 0.35;
uniform float specular : hint_range(0.0, 1.0) = 0.6;

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	ALPHA = cart_fade_alpha(CAMERA_POSITION_WORLD);
}
