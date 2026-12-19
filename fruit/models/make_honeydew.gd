extends SceneTree
## Run headless with -s res://fruit/models/make_honeydew.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/honeydew.tres"

const PRINT_ANCHOR := Vector2(1.04, 1.75)
const RINGS := 21
const SEGMENTS := 29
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
	var image := Baker.texture("honeydew", _body_color, _body_point, PRINT_ANCHOR, 512)
	var mesh := Baker.body("honeydew", image, _body_point, RINGS, SEGMENTS, 0.59)
	if mesh == null:
		quit(1)
		return
	_add_stem(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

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
