extends SceneTree
## Generates fruit/models/honeydew.tres: a honeydew melon 1 unit across,
## slightly squashed, centered on the origin, stem end up (+y). Smooth, pale
## green skin that ripens to cream on one side, with soft blotches and a faint
## fine texture; a sunken stem scar with a woody stub on top, and a small
## rough spot underneath.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_honeydew.gd

const OUT := "res://fruit/models/honeydew.tres"

const RINGS := 48
const SEGMENTS := 64
const HALF_HEIGHT := 0.47
const SCAR_ANGLE := 0.16      # Size of the stem scar's dip.
const SCAR_DEPTH := 0.02
const SPOT_ANGLE := 0.1       # Size of the spot underneath.

const GREEN := Color(0.78, 0.86, 0.56)
const GREEN_DEEP := Color(0.66, 0.78, 0.44)
const CREAM := Color(0.93, 0.90, 0.66)        # The riper side.
const SCAR := Color(0.62, 0.56, 0.34)
const SPOT := Color(0.58, 0.55, 0.36)
const STEM_COLOR := Color(0.52, 0.46, 0.26)

## Direction the creamy, riper side faces.
const RIPE_DIR := Vector3(-0.7, 0.2, -0.7)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 13
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_stem(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	if phi < SCAR_ANGLE:
		y -= SCAR_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / SCAR_ANGLE)
	# Very gentle lumps: melons are close to round, but not perfect.
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	radius *= 1.0 + 0.015 * _noise.get_noise_3dv(dir * 1.2)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var blotch := _noise.get_noise_3dv(dir * 3.0 + Vector3(50, 0, 0))
	var color := GREEN.lerp(GREEN_DEEP, smoothstep(-0.1, 0.6, blotch) * 0.6)
	var ripe := dir.dot(RIPE_DIR.normalized()) + 0.3 * _noise.get_noise_3dv(dir * 2.0 + Vector3(0, 70, 0))
	color = color.lerp(CREAM, smoothstep(-0.1, 0.8, ripe) * 0.85)
	# Stem scar on top and the rough spot underneath.
	color = color.lerp(SCAR, 1.0 - smoothstep(SCAR_ANGLE * 0.5, SCAR_ANGLE * 1.1, phi))
	return color.lerp(SPOT, 1.0 - smoothstep(SPOT_ANGLE * 0.6, SPOT_ANGLE * 1.2, PI - phi))

## Adds a triangle facing `outward` (Godot's front faces are clockwise from outside).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _skin_material() -> StandardMaterial3D:
	# A faint, fine unevenness so the skin isn't plastic-smooth.
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.frequency = 0.05
	noise.seed = 2
	var bumps := NoiseTexture2D.new()
	bumps.width = 256
	bumps.height = 256
	bumps.seamless = true
	bumps.as_normal_map = true
	bumps.bump_strength = 4.0
	bumps.noise = noise

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.5  # Smooth and slightly waxy.
	mat.normal_enabled = true
	mat.normal_texture = bumps
	mat.normal_scale = 0.2
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 2.0
	return mat

func _add_body(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One vertex per pole, rings without a duplicated seam column: smooth normals.
	st.set_color(_body_color(0.0, 0.0))
	st.add_vertex(_body_point(0.0, 0.0))
	for j in range(1, RINGS):
		var phi := PI * j / RINGS
		for i in SEGMENTS:
			var theta := TAU * i / SEGMENTS
			st.set_color(_body_color(phi, theta))
			st.add_vertex(_body_point(phi, theta))
	var bottom := 1 + (RINGS - 1) * SEGMENTS
	st.set_color(_body_color(PI, 0.0))
	st.add_vertex(_body_point(PI, 0.0))
	for i in SEGMENTS:
		var n := (i + 1) % SEGMENTS
		st.add_index(0); st.add_index(1 + i); st.add_index(1 + n)
	for j in range(1, RINGS - 1):
		var row := 1 + (j - 1) * SEGMENTS
		for i in SEGMENTS:
			var n := (i + 1) % SEGMENTS
			var a := row + i
			var b := row + SEGMENTS + i
			st.add_index(a); st.add_index(b); st.add_index(row + n)
			st.add_index(row + n); st.add_index(b); st.add_index(row + SEGMENTS + n)
	var last := 1 + (RINGS - 2) * SEGMENTS
	for i in SEGMENTS:
		st.add_index(last + i); st.add_index(bottom); st.add_index(last + (i + 1) % SEGMENTS)
	st.generate_normals()
	st.set_material(_skin_material())
	st.commit(mesh)

## A short, thick woody stub in the middle of the stem scar.
func _add_stem(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(STEM_COLOR)
	var base := Vector3(0, _body_point(0.0, 0.0).y - 0.005, 0)
	var segs := 10
	var radius := 0.03
	var hi := base + Vector3(0.006, 0.04, 0.003)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var out := (p0 + p1).normalized()
		# Flares out where it meets the skin.
		_tri(st, base + p0 * 1.4, hi + p0 * 0.8, base + p1 * 1.4, out)
		_tri(st, base + p1 * 1.4, hi + p0 * 0.8, hi + p1 * 0.8, out)
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)  # Broken-off end.
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	st.set_material(mat)
	st.commit(mesh)
