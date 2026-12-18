shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://web/render/lighting.gdshaderinc"

// The floor uses the blue channel of the cart shadow mask. White elsewhere.
uniform sampler2D wire_mask : hint_default_white, filter_linear_mipmap, repeat_disable;
void fragment() {
	mat3 world = mat3(INV_VIEW_MATRIX);
	ALBEDO = surface_color(COLOR.rgb, world * NORMAL, world * VIEW) * texture(wire_mask, UV).b;
}
