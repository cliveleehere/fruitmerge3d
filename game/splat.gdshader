// A splat of fruit juice: a wide, wobbly blob with spikes thrown out around
// it, each ending in a droplet, a darker rim and a glossy highlight. Drawn on
// a ColorRect; the splat sits in its middle and keeps its shape whatever the
// rect's proportions (set `aspect` to width / height).
shader_type canvas_item;

uniform vec4 juice_color : source_color = vec4(0.93, 0.2, 0.4, 1.0);
uniform vec4 rim_color : source_color = vec4(0.6, 0.04, 0.22, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.62, 0.72, 1.0);
// Width / height of the rect.
uniform float aspect = 1.6;
// Changes the splat's shape: spike directions, lengths and wobble.
uniform float seed = 1.0;
// Half the blob's height, as a share of the rect's height, and how much wider
// than tall it is.
uniform float body_radius = 0.27;
uniform float body_stretch = 1.8;

const int SPIKES = 11;

float hash(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
}

// Distance from the middle to the blob's (stretched) edge in direction `a`.
float body_edge(float a) {
	float c = cos(a) / body_stretch;
	float s = sin(a);
	return body_radius / sqrt(c * c + s * s);
}

// How far inside the splat `p` is: negative inside, positive outside. Not an
// exact distance, but smooth enough to antialias the edge with.
float splat(vec2 p) {
	float a = atan(p.y, p.x);
	float edge = body_edge(a);
	// Wobble, so the edge isn't a clean ellipse.
	edge += 0.018 * sin(a * 5.0 + seed) + 0.012 * sin(a * 11.0 + seed * 2.3)
		+ 0.006 * sin(a * 23.0 + seed * 4.1);
	float d = length(p) - edge;
	for (int i = 0; i < SPIKES; i++) {
		float fi = float(i);
		float dir = (fi + hash(fi) * 0.7) / float(SPIKES) * 2.0 * PI;
		float len = 0.03 + 0.09 * hash(fi + 17.0);
		// A spike: a narrow bump on the edge in direction `dir`.
		float da = abs(mod(a - dir + PI, 2.0 * PI) - PI);
		float spike = len * exp(-da * da * 900.0 * body_radius);
		d = min(d, length(p) - (edge + spike));
		// A droplet flung past the end of most spikes.
		if (hash(fi + 31.0) < 0.75) {
			float r = 0.012 + 0.016 * hash(fi + 43.0);
			vec2 at = vec2(cos(dir), sin(dir)) * (body_edge(dir) + len + 0.02 + r);
			d = min(d, length(p - at) - r);
		}
	}
	return d;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float d = splat(p);
	float aa = fwidth(d) * 0.75;
	float inside = 1.0 - smoothstep(-aa, aa, d);
	// Darker rim along the edge, and a glossy light patch up and to the left.
	vec3 col = mix(juice_color.rgb, rim_color.rgb, smoothstep(-0.035, -0.002, d));
	float gloss = (1.0 - smoothstep(0.0, body_radius * 1.1, length((p - vec2(-0.16, -0.09)) * vec2(0.6, 1.0))))
		* smoothstep(0.0, -0.06, d);
	col = mix(col, highlight_color.rgb, gloss * 0.6);
	COLOR = vec4(col, inside * juice_color.a);
}
