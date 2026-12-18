shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_always;

uniform vec3 albedo : source_color;
uniform sampler2D wire_mask : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform float diagonal = 0.0;
uniform float roughness = 0.9;
uniform float specular = 0.5;
uniform vec3 main_camera_position = vec3(1e9);
uniform float main_alpha = 1.0;
uniform float hidden_alpha = 0.0;
uniform vec3 side_point;
uniform vec3 side_normal;
uniform bool two_sides = false;
uniform vec3 side_point_b;
uniform vec3 side_normal_b;
varying float fade;
varying vec2 mask_uv;

void vertex() {
	// The main camera animates the fade. The independent recap camera
	// sees through its own near walls, even when the player has orbited.
	vec3 eye = CAMERA_POSITION_WORLD;
	bool outside = dot(eye - side_point, side_normal) > 0.0;
	outside = outside && (!two_sides || dot(eye - side_point_b, side_normal_b) > 0.0);
	fade = distance(eye, main_camera_position) < 0.01 ? main_alpha : (outside ? hidden_alpha : 1.0);
	mask_uv = vec2(diagonal < 0.0 ? 1.0 - UV.x : UV.x, UV.y);
}

void fragment() {
	if (fade < 0.001) { discard; }
	vec2 mask = texture(wire_mask, mask_uv).rg;
	float tint = mix(mask.r, mask.g, abs(diagonal));
	mat3 world = mat3(INV_VIEW_MATRIX);
	vec3 n = world * NORMAL;
	vec3 key = vec3(0.473, 0.707, 0.526);
	float light = 0.70 + 0.25 * dot(n, key);
	vec3 color = albedo * light * tint;
	// The steel tubes reflect a broad strip of bright ceiling. Keep the
	// highlight wide enough to read on wires just a few pixels across.
	if (roughness < 0.8) {
		vec3 eye = world * VIEW;
		vec3 reflected = reflect(-eye, n);
		float ceiling = smoothstep(0.15, 0.95, reflected.y);
		float shine = pow(max(dot(reflected, key), 0.0), 8.0);
		float edge = 1.0 - abs(dot(n, eye));
		color += specular * (1.0 - roughness) * (0.50 * ceiling + 0.72 * shine + 0.25 * edge * edge);
	}
	ALBEDO = color;
	ALPHA = fade;
}
