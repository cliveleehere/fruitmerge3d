// Fixed lights in world space keep the fruit readable while the camera orbits.
// Use vertex colors directly in the Compatibility renderer's sRGB space.
uniform vec3 albedo : source_color = vec3(1.0);
uniform float gloss = 0.0;
uniform float shading = 1.0;
varying vec3 painted;

void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 key = vec3(0.473, 0.707, 0.526);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float diffuse = max(0.0, dot(n, key));
	float fill = max(0.0, dot(n, key * vec3(-1.0, 1.0, -1.0)));
	float bounce = max(-n.y, 0.0);
	float light = 0.48 + 0.53 * diffuse + 0.20 * fill + 0.13 * bounce;
	float highlight = max(dot(n, normalize(key + eye)), 0.0);
	highlight *= highlight;
	highlight *= highlight;
	highlight *= highlight;
	highlight *= highlight;
	highlight *= highlight;
	float edge = 1.0 - abs(dot(n, eye));
	painted = COLOR.rgb * albedo * mix(1.0, light, shading)
		+ gloss * (0.48 * highlight + 0.12 * edge * edge);
}
