// Rows baked by bake_shadows.gd in cursor ShadowShape order, excluding Round.
uniform sampler2D profiles : filter_linear, repeat_enable;
uniform int shape : hint_enum("Round", "Lemon", "Peach", "Dragonfruit") = 0;
uniform float scale = 0.1;
uniform vec2 heading = vec2(1.0, 0.0);

float shadow_distance(vec2 offset) {
	float distance_from_center = length(offset) / scale;
	if (shape == 0 || distance_from_center < 0.001) {
		return distance_from_center;
	}
	vec2 side = vec2(-heading.y, heading.x);
	float angle = atan(dot(offset, side), dot(offset, heading));
	vec2 uv = vec2(angle / TAU + 0.5 / 256.0, (float(shape) - 0.5) / 3.0);
	return distance_from_center / max(textureLod(profiles, uv, 0.0).r, 0.001);
}
