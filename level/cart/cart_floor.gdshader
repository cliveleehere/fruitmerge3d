// The drop shadow reads the depth buffer, so the floor must stay opaque.
shader_type spatial;

#include "res://level/cart/cart_wire_shadows.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.75);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

void fragment() {
	ALBEDO = albedo * (1.0 - wire_shadow(UV));
	ROUGHNESS = roughness;
}
