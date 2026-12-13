// The cart's fabric floor, with fake shadows of a wire grid under it. Opaque,
// unlike the sides, so the drop shadow (which reads the depth buffer) lands on
// it.
shader_type spatial;

#include "res://level/cart_wire_shadows.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.75);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

void fragment() {
	ALBEDO = albedo * (1.0 - wire_shadow(UV));
	ROUGHNESS = roughness;
}
