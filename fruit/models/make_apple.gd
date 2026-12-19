extends SceneTree
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_apple.gd

const OUT := "res://fruit/models/apple.tres"

const RINGS := 72
const SEGMENTS := 110
const HALF_HEIGHT := 0.477
const TAPER := 0.066
const LOBES := 5
const LOBE_DEPTH := 0.006
const HOLLOW_ANGLE := 0.5
const HOLLOW_DEPTH := 0.145
const DIMPLE_ANGLE := 0.4
const DIMPLE_DEPTH := 0.053
const STEM_LENGTH := 0.225
const STEM_RADIUS := 0.021

const RED := Color(0.79, 0.044, 0.076)
const RED_DEEP := Color(0.51, 0.01, 0.042)
const STREAK := Color(1.0, 0.32, 0.16)
const GREEN := Color(0.97, 0.73, 0.22)
const CALYX_COLOR := Color(0.30, 0.20, 0.12)
const STEM_COLOR := Color(0.36, 0.24, 0.13)

const SUN_DIR := Vector3(-0.5, 0.3, 0.8)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 5
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_stem_and_calyx(mesh)
	preload("res://fruit/models/produce_sticker.gd").add(mesh, "apple", _body_point, Vector2(1.24, 1.86))
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _body_point(phi: float, theta: float) -> Vector3:
	var lat := cos(phi)
	var belt := sin(phi)
	var lobe := cos(LOBES * theta + 0.28 * lat + 0.19 * sin(2.0 * theta))
	var rib := lobe + 0.3 * sin(theta - 0.3)
	var radius := 0.51 * belt * (1.0 + TAPER * lat + 0.035 * lat * lat)
	radius *= 1.0 + 0.006 * sin(3.0 * theta + phi) + 0.008 * lat * lat * rib
	var y := HALF_HEIGHT * lat * (1.0 + 0.044 * belt * belt)
	y -= HOLLOW_DEPTH * exp(-pow(phi / (HOLLOW_ANGLE * 0.62), 2.0))
	y += DIMPLE_DEPTH * exp(-pow((PI - phi) / (DIMPLE_ANGLE * 0.68), 2.0))
	y += LOBE_DEPTH * rib * lat * belt * 1.05 * (1.0 + 0.38 * maxf(-lat, 0.0))
	y += 0.008 * cos(theta + 0.38) * belt
	return Vector3(radius * cos(theta) + 0.007 * belt * belt, y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var sun := dir.dot(SUN_DIR.normalized())
	var patch := 0.18 * _noise.get_noise_3dv(dir * 3.0)
	var color := GREEN.lerp(RED, smoothstep(-1.26, -0.56, sun + patch))
	color = color.lerp(RED_DEEP, smoothstep(0.1, 0.9, sun + patch) * 0.7)
	var around := Vector3(cos(theta) * 8.0, sin(theta) * 8.0, phi * 0.8)
	var streak := _noise.get_noise_3dv(around + Vector3(0, 0, 20))
	var red_amount := smoothstep(-0.92, -0.37, sun + patch) * sin(phi)
	color = color.lerp(STREAK, smoothstep(0.04, 0.44, streak) * 0.39 * red_amount)
	var speck := _noise.get_noise_3dv(dir * 85.0)
	color = color.lerp(Color(1.0, 0.80, 0.49), 0.56 * smoothstep(0.56, 0.87, speck))
	var hidden := maxf(1.0 - phi / (HOLLOW_ANGLE * 1.1), 1.0 - (PI - phi) / (DIMPLE_ANGLE * 0.9))
	return color.lerp(GREEN, 0.7 * smoothstep(0.0, 1.0, hidden))

## Godot's front faces are clockwise from outside.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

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
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.405
	st.set_material(mat)
	st.commit(mesh)

func _add_stem_and_calyx(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(STEM_COLOR)
	var base := Vector3(0, _body_point(0.0, 0.0).y - 0.01, 0)
	var steps := 6
	var segs := 8
	var rings := []
	for s in steps + 1:
		var t := float(s) / steps
		var center := base + Vector3(0.112 * t * t - 0.036 * sin(t * PI), STEM_LENGTH * t, 0.025 * t)
		var r := STEM_RADIUS * (1.0 - 0.25 * t) * (1.0 + 0.5 * (1.0 - smoothstep(0.0, 0.2, t)))
		var ring := []
		for i in segs:
			var a := TAU * i / segs
			ring.append(center + Vector3(cos(a), 0, sin(a)) * r)
		rings.append([center, ring])
	for s in steps:
		var lo: Array = rings[s][1]
		var hi: Array = rings[s + 1][1]
		for i in segs:
			var n := (i + 1) % segs
			var out: Vector3 = (lo[i] + lo[n]) * 0.5 - rings[s][0]
			_tri(st, lo[i], hi[i], lo[n], out)
			_tri(st, lo[n], hi[i], hi[n], out)
	var top: Vector3 = rings[steps][0]
	var top_ring: Array = rings[steps][1]
	for i in segs:
		_tri(st, top, top_ring[i], top_ring[(i + 1) % segs], Vector3.UP)

	st.set_color(CALYX_COLOR)
	var bottom_y := _body_point(PI, 0.0).y
	for k in 5:
		var theta := TAU * k / 5 + 0.3
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var root := dir * 0.012 + Vector3(0, bottom_y - 0.004, 0)
		var tip := dir * 0.045 + Vector3(0, bottom_y - 0.012, 0)
		_tri(st, root - side * 0.012, root + side * 0.012, tip, Vector3.DOWN)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	st.set_material(mat)
	st.commit(mesh)
