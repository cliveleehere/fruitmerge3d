// One side of the cart (its fabric, or its wires), which must not hide the
// fruit: fades out while it stands between the camera and the fruit (see
// cart_fade.gdshaderinc).
shader_type spatial;
// Drawn from both sides: a side fading out is seen from outside, the others
// from inside. Writes depth so the wires and fabric sort right against each
// other while fully shown.
render_mode blend_mix, depth_draw_always, cull_disabled, shadows_disabled;

#include "res://level/cart_fade.gdshaderinc"
// The fabric also shows the fake shadows of its wires; the wires leave
// wire_shadow_strength at 0.
#include "res://level/cart_wire_shadows.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.1);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	float alpha = cart_fade_alpha(CAMERA_POSITION_WORLD);
	if (alpha <= 0.001) {
		discard;
	}
	ALBEDO = albedo * (1.0 - wire_shadow(UV));
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	ALPHA = alpha;
}
