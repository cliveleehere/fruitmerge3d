extends SceneTree
## Generates fruit/models/dragonfruit.tres: a dragonfruit lying on its side,
## its long axis along x, centered on the origin, about the volume of a 1-unit
## sphere. Leafy bracts spiral around the magenta body, curling outward and
## turning green at their tips, and close into a crown at the +x end.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_dragonfruit.gd

const OUT := "res://fruit/models/dragonfruit.tres"

const RINGS := 44
const SEGMENTS := 56
## The shape is built upright (crown at +y), then laid on its side.
const HALF_WIDTH := 0.44
const HALF_LENGTH := 0.58
const BLUNT := 0.1            # The crown end is a little narrower.

const BRACTS := 34
const BRACT_LENGTH := 0.26
const BRACT_WIDTH := 0.2
const BRACT_CURL := 0.25      # How far a bract's tip lifts off the skin, per unit length.
const CROWN := 5              # Bracts closing over the top.

const SKIN := Color(0.86, 0.10, 0.42)
const SKIN_DARK := Color(0.66, 0.05, 0.30)
const BRACT_BASE := Color(0.88, 0.16, 0.45)
const BRACT_TIP := Color(0.55, 0.78, 0.22)

## Lays the shape on its side: the +y (crown) end ends up at +x.
const LAY_DOWN := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 21
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_bracts(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

## Point on the skin, upright, at angle `phi` from the crown and `theta` around.
func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * sin(phi)
	var y := HALF_LENGTH * cos(phi)
	radius *= 1.0 - BLUNT * smoothstep(PI * 0.5, 0.0, phi)
	radius *= 1.0 + 0.03 * _noise.get_noise_3d(cos(theta) * 1.5, sin(theta) * 1.5, phi * 1.5)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

## Outward surface normal of the body, from neighbouring points.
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
	# Darker towards the stalk end.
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
	mat.roughness = 0.4  # Smooth, slightly waxy skin.
	st.set_material(mat)
	st.commit(mesh)

func _add_bracts(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Spiral of bracts from the stalk end up towards the crown, a golden angle
	# apart so they never line up in rows.
	for i in BRACTS:
		var t := float(i) / (BRACTS - 1)
		var phi := lerpf(2.75, 0.55, t)
		var theta := i * 2.39996
		# Longest around the middle, shorter towards the ends.
		var length := BRACT_LENGTH * (0.55 + 0.45 * sin(phi))
		_add_bract(st, phi, theta, length, BRACT_WIDTH * (0.6 + 0.4 * sin(phi)))
	# Crown: short bracts closing over the top.
	for k in CROWN:
		_add_bract(st, 0.32, TAU * k / CROWN + 0.4, BRACT_LENGTH * 0.6, BRACT_WIDTH * 0.55)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin bracts: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)

## One bract: a broad, pointed flap rooted on the skin at (`phi`, `theta`),
## lying along the skin towards the crown and curling outward at the tip.
func _add_bract(st: SurfaceTool, phi: float, theta: float, length: float, width: float):
	var root := _body_point(phi, theta)
	var normal := _body_normal(phi, theta)
	# Along the skin towards the crown (decreasing phi).
	var up := (_body_point(phi - 0.01, theta) - _body_point(phi + 0.01, theta)).normalized()
	up = (up - normal * up.dot(normal)).normalized()
	var side := normal.cross(up).normalized()
	var steps := 6
	var rows := []
	for s in steps + 1:
		var u := float(s) / steps
		var half := width * 0.5 * pow(1.0 - u, 0.7)
		var center := root + up * length * u + normal * (-0.008 + 0.02 * u + length * BRACT_CURL * u * u)  # Grows out of the skin.
		# A slight fold along the middle, like a real bract.
		var fold := normal * 0.012 * (1.0 - u)
		var color := BRACT_BASE.lerp(BRACT_TIP, smoothstep(0.2, 0.85, u))
		rows.append([center - side * half, center + fold, center + side * half, color])
	for s in steps:
		var a: Array = rows[s]
		var b: Array = rows[s + 1]
		var ca: Color = a[3]
		var cb: Color = b[3]
		for edge in [[0, 1], [1, 2]]:
			_tri_colored(st, [a[edge[0]], b[edge[0]], a[edge[1]]], [ca, cb, ca], normal)
			_tri_colored(st, [a[edge[1]], b[edge[0]], b[edge[1]]], [ca, cb, cb], normal)

## Adds a triangle facing `outward` (Godot's front faces are clockwise from
## outside), with a color for each corner. Takes upright points and lays them down.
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
