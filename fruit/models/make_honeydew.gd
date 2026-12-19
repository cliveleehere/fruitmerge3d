extends SceneTree
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_honeydew.gd

const OUT := "res://fruit/models/honeydew.tres"

const RINGS := 48
const SEGMENTS := 64
const HALF_HEIGHT := 0.47
const SCAR_ANGLE := 0.16
const SCAR_DEPTH := 0.02
const SPOT_ANGLE := 0.1

const GREEN := Color(0.69, 0.92, 0.68)
const GREEN_DEEP := Color(0.39, 0.75, 0.49)
const CREAM := Color(1.0, 0.94, 0.65)
const SCAR := Color(0.62, 0.56, 0.34)
const SPOT := Color(0.58, 0.55, 0.36)
const STEM_COLOR := Color(0.52, 0.46, 0.26)

const RIPE_DIR := Vector3(-0.48, 0.27, -0.84)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 13
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_stem(mesh)
	preload("res://fruit/models/produce_sticker.gd").add(mesh, "honeydew", _body_point, Vector2(1.04, 1.75))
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
	color = color.lerp(CREAM, smoothstep(0.33, 0.78, ripe))
	color = color.lerp(SCAR, 1.0 - smoothstep(SCAR_ANGLE * 0.5, SCAR_ANGLE * 1.1, phi))
	return color.lerp(SPOT, 1.0 - smoothstep(SPOT_ANGLE * 0.6, SPOT_ANGLE * 1.2, PI - phi))

## Godot's front faces are clockwise from outside.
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
	mat.roughness = 0.59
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
		_tri(st, base + p0 * 1.4, hi + p0 * 0.8, base + p1 * 1.4, out)
		_tri(st, base + p1 * 1.4, hi + p0 * 0.8, hi + p1 * 0.8, out)
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	st.set_material(mat)
	st.commit(mesh)
