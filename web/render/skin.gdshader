shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
#include "res://web/render/lighting.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap;

void fragment() {
	mat3 world = mat3(INV_VIEW_MATRIX);
	ALBEDO = surface_color(texture(skin, UV).rgb, world * NORMAL, world * VIEW);
}
