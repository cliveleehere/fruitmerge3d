shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_prepass_alpha;
#include "res://web/render/lighting.gdshaderinc"
uniform float opacity = 0.8;
void fragment() {
	ALBEDO = painted * 1.12;
	ALPHA = opacity;
}
