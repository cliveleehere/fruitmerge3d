// Fixed lights in world space keep the fruit readable while the camera orbits.
// Use vertex colors directly in the Compatibility renderer's sRGB space.
uniform vec3 albedo : source_color = vec3(1.0);
uniform float gloss = 0.0;
uniform float shading = 1.0;

// Interpolate the normals, not the highlights. The two highlights follow
// the camera even on the low-poly fruit displayed on the shelves.
vec3 surface_color(vec3 color, vec3 n, vec3 eye) {
	vec3 key = vec3(0.473, 0.707, 0.526);
	vec3 back = key * vec3(-1.0, 1.0, -1.0);
	float diffuse = max(0.0, dot(n, key));
	float fill = max(0.0, dot(n, back));
	float bounce = max(-n.y, 0.0);
	float light = 0.45 + 0.58 * diffuse + 0.21 * fill + 0.16 * bounce;
	vec3 base = color * albedo * mix(1.0, light, shading);
	// Unglazed shelves, fridge doors and cart fabric only need diffuse color.
	if (gloss <= 0.0) {
		return base;
	}
	// A peach has a wide, faint sheen. An apple has a tight white glint.
	float power = 8.0 + 96.0 * gloss * gloss;
	float shine = pow(max(dot(n, normalize(key + eye)), 0.0), power);
	float secondary = pow(max(dot(n, normalize(back + eye)), 0.0), power * 0.5);
	float edge = 1.0 - abs(dot(n, eye));
	return base + gloss * (0.68 * shine * diffuse + 0.24 * secondary * fill + 0.16 * edge * edge);
}
