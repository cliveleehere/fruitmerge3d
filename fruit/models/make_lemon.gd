extends SceneTree
## Run headless with -s res://fruit/models/make_lemon.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/lemon.tres"

const PRINT_ANCHOR := Vector2(1.68, 2.13)
const RINGS := 25
const SEGMENTS := 32
const HALF_WIDTH := 0.445
const HALF_LENGTH := 0.635
const STEM_TIP := 0.095
const BLOSSOM_TIP := 0.125
const TIP_SPREAD := 0.25

const PEEL := Color(0.98, 0.84, 0.10)
const PEEL_DEEP := Color(0.95, 0.76, 0.06)
const PEEL_GREEN := Color(0.54, 0.76, 0.055)
const BUTTON_COLOR := Color(0.42, 0.48, 0.16)
const STEM_COLOR := Color(0.48, 0.42, 0.20)

const LAY_DOWN := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))

func _init():
	var image := Baker.texture("lemon", _body_color, _sticker_point, PRINT_ANCHOR, 512)
	var mesh := Baker.body("lemon", image, _sticker_point, RINGS, SEGMENTS, 0.49)
	if mesh == null:
		quit(1)
		return
	_add_button(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * sin(phi)
	var y := HALF_LENGTH * cos(phi)
	y += STEM_TIP * exp(-pow(phi / TIP_SPREAD, 2.0))
	y -= BLOSSOM_TIP * exp(-pow((PI - phi) / TIP_SPREAD, 2.0))
	# Lemons are a little lumpy and never quite symmetric.
	radius *= 1.0 + 0.015 * sin(3.0 * theta + 2.0 * phi) + 0.01 * sin(5.0 * theta - 3.0 * phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var blotch := 0.5 + 0.5 * sin(2.0 * theta + 3.0 * phi) * sin(3.0 * theta - phi + 1.0)
	var color := PEEL.lerp(PEEL_DEEP, 0.40 * blotch)
	var ends := maxf(1.0 - phi / 0.5, 1.0 - (PI - phi) / 0.45)
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var shoulder := dir.dot(Vector3(-0.56, 0.74, 0.38).normalized()) + 0.1 * (blotch - 0.5)
	var green := maxf(0.72 * smoothstep(0.0, 1.0, ends), smoothstep(0.67, 0.97, shoulder))
	return color.lerp(PEEL_GREEN, 0.66 * green)

## Godot's front faces are clockwise from outside.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(LAY_DOWN * a)
	st.add_vertex(LAY_DOWN * b)
	st.add_vertex(LAY_DOWN * c)

func _add_button(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := 5
	var outer := 0.05
	var inner := 0.028
	var center := Vector3(0, _surface_y(0.0) + 0.008, 0)
	st.set_color(BUTTON_COLOR)
	for k in points * 2:
		var a0 := TAU * k / (points * 2)
		var a1 := TAU * (k + 1) / (points * 2)
		var r0 := outer if k % 2 == 0 else inner
		var r1 := outer if (k + 1) % 2 == 0 else inner
		# Rim sits just above the peel so it hugs the nub.
		var p0 := Vector3(r0 * cos(a0), _surface_y(r0) + 0.004, r0 * sin(a0))
		var p1 := Vector3(r1 * cos(a1), _surface_y(r1) + 0.004, r1 * sin(a1))
		_tri(st, center, p0, p1, Vector3.UP)
	st.set_color(STEM_COLOR)
	var segs := 8
	var radius := 0.016
	var height := 0.03
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var lo := center - Vector3(0, 0.005, 0)
		var hi := center + Vector3(0.003, height, 0)
		var out := (p0 + p1).normalized()
		_tri(st, lo + p0, hi + p0 * 0.85, lo + p1, out)
		_tri(st, lo + p1, hi + p0 * 0.85, hi + p1 * 0.85, out)
		_tri(st, hi, hi + p0 * 0.85, hi + p1 * 0.85, Vector3.UP)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.commit(mesh)

func _surface_y(r: float) -> float:
	# Search the profile for the angle at that radius (monotonic near the end).
	var lo := 0.0
	var hi := PI * 0.5
	for i in 24:
		var mid := (lo + hi) * 0.5
		if HALF_WIDTH * sin(mid) < r:
			lo = mid
		else:
			hi = mid
	return _body_point(lo, 0.0).y

func _sticker_point(phi: float, theta: float) -> Vector3:
	return LAY_DOWN * _body_point(phi, theta)
