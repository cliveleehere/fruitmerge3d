extends SceneTree
## About the volume of a 1-unit sphere, so it looks the same size as the round
## fruits.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_dragonfruit.gd

const OUT := "res://fruit/models/dragonfruit.tres"

const RINGS := 44
const SEGMENTS := 56
const HALF_WIDTH := 0.44
const HALF_LENGTH := 0.58
const BLUNT := 0.1

const BRACTS := 34
const BRACT_LENGTH := 0.28
const BRACT_WIDTH := 0.255
const BRACT_CURL := 0.28
const CROWN := 5

const SKIN := Color(0.86, 0.10, 0.42)
const SKIN_DARK := Color(0.66, 0.05, 0.30)
const BRACT_BASE := Color(0.88, 0.16, 0.45)
const BRACT_TIP := Color(0.58, 0.94, 0.11)

const LAY_DOWN := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 21
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_bracts(mesh)
	preload("res://fruit/models/produce_sticker.gd").add(mesh, "dragonfruit", _sticker_point, Vector2(1.16, 2.02))
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * sin(phi)
	var y := HALF_LENGTH * cos(phi)
	radius *= 1.0 - BLUNT * smoothstep(PI * 0.5, 0.0, phi)
	radius *= 1.0 + 0.03 * _noise.get_noise_3d(cos(theta) * 1.5, sin(theta) * 1.5, phi * 1.5)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_normal(phi: float, theta: float) -> Vector3:
	var e := 0.001
	var d_phi := _body_point(phi + e, theta) - _body_point(phi - e, theta)
	var d_theta := _body_point(phi, theta + e) - _body_point(phi, theta - e)
	var n := d_phi.cross(d_theta).normalized()
	if n.dot(_body_point(phi, theta)) < 0.0:
		n = -n
	return n

func _body_color(phi: float, theta: float) -> Color:
	var patch := _noise.get_noise_3d(cos(theta) * 3.0 + 40.0, sin(theta) * 3.0, phi * 3.0)
	var color := SKIN.lerp(SKIN_DARK, smoothstep(-0.2, 0.6, patch) * 0.6)
	return color.lerp(SKIN_DARK, smoothstep(2.2, PI, phi) * 0.6)

func _add_body(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One vertex per pole, rings without a duplicated seam column: smooth normals.
	st.set_color(_body_color(0.0, 0.0))
	st.add_vertex(LAY_DOWN * _body_point(0.0, 0.0))
	for j in range(1, RINGS):
		var phi := PI * j / RINGS
		for i in SEGMENTS:
			var theta := TAU * i / SEGMENTS
			st.set_color(_body_color(phi, theta))
			st.add_vertex(LAY_DOWN * _body_point(phi, theta))
	var bottom := 1 + (RINGS - 1) * SEGMENTS
	st.set_color(_body_color(PI, 0.0))
	st.add_vertex(LAY_DOWN * _body_point(PI, 0.0))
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
	mat.roughness = 0.49
	st.set_material(mat)
	st.commit(mesh)

func _add_bracts(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A golden angle apart, so they never line up in rows.
	for i in BRACTS:
		var t := float(i) / (BRACTS - 1)
		var phi := lerpf(2.75, 0.55, t)
		var theta := i * 2.39996
		var length := BRACT_LENGTH * (0.55 + 0.45 * sin(phi))
		_add_bract(st, phi, theta, length, BRACT_WIDTH * (0.6 + 0.4 * sin(phi)))
	for k in CROWN:
		_add_bract(st, 0.32, TAU * k / CROWN + 0.4, BRACT_LENGTH * 0.6, BRACT_WIDTH * 0.55)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin bracts: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)

func _add_bract(st: SurfaceTool, phi: float, theta: float, length: float, width: float):
	var root := _body_point(phi, theta)
	var normal := _body_normal(phi, theta)
	var up := (_body_point(phi - 0.01, theta) - _body_point(phi + 0.01, theta)).normalized()
	up = (up - normal * up.dot(normal)).normalized()
	var side := normal.cross(up).normalized()
	var steps := 6
	var rows := []
	for s in steps + 1:
		var u := float(s) / steps
		var half := width * 0.5 * pow(1.0 - u, 0.56)
		var center := root + up * length * u + normal * (-0.008 + 0.02 * u + length * BRACT_CURL * u * u)  # Grows out of the skin.
		var fold := normal * 0.012 * (1.0 - u)
		var color := BRACT_BASE.lerp(BRACT_TIP, smoothstep(0.18, 0.66, u))
		rows.append([center - side * half, center + fold, center + side * half, color])
	for s in steps:
		var a: Array = rows[s]
		var b: Array = rows[s + 1]
		var ca: Color = a[3]
		var cb: Color = b[3]
		for edge in [[0, 1], [1, 2]]:
			_tri_colored(st, [a[edge[0]], b[edge[0]], a[edge[1]]], [ca, cb, ca], normal)
			_tri_colored(st, [a[edge[1]], b[edge[0]], b[edge[1]]], [ca, cb, cb], normal)

## Godot's front faces are clockwise from outside.
func _tri_colored(st: SurfaceTool, points: Array, colors: Array, outward: Vector3):
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var order := [0, 1, 2]
	if (b - a).cross(c - a).dot(outward) > 0.0:
		order = [0, 2, 1]
	for k in order:
		st.set_color(colors[k])
		st.add_vertex(LAY_DOWN * (points[k] as Vector3))

func _sticker_point(phi: float, theta: float) -> Vector3:
	return LAY_DOWN * _body_point(phi, theta)
