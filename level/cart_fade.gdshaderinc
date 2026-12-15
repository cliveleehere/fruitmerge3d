// Fading for the parts of the cart that can stand between the camera and the
// fruit. For the game's camera PlayField animates main_alpha; other cameras
// (the recap's, the editor's) just drop to hidden_alpha whenever they are
// outside the part's side (or, for a corner post, outside both its sides).
// The fragment can't tell which viewport it is drawn into, so it recognises
// the game's camera by its position.

// The side's plane, its normal pointing out of the cart.
uniform vec3 side_point;
uniform vec3 side_normal = vec3(0.0, 0.0, 1.0);
// A corner post stands between two sides and only gets in the way when the
// camera is outside both.
uniform bool two_sides = false;
uniform vec3 side_point_b;
uniform vec3 side_normal_b = vec3(0.0, 0.0, 1.0);
uniform float hidden_alpha : hint_range(0.0, 1.0) = 0.0;
// Updated by PlayField as the camera moves. Far away by default, so no camera matches
// until it is set.
uniform vec3 main_camera_position = vec3(1e9);
uniform float main_alpha : hint_range(0.0, 1.0) = 1.0;

float cart_fade_alpha(vec3 camera) {
	if (distance(camera, main_camera_position) < 0.01) {
		return main_alpha;
	}
	bool outside = dot(camera - side_point, side_normal) > 0.0;
	if (two_sides) {
		outside = outside && dot(camera - side_point_b, side_normal_b) > 0.0;
	}
	return outside ? hidden_alpha : 1.0;
}
