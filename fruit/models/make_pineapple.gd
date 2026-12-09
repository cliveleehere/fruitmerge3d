extends SceneTree
## Generates fruit/models/pineapple.tres: a pineapple lying on its side, its
## long axis along x with the crown at +x. The body is covered in raised,
## diamond-shaped fruitlets in two crossing spirals; a short crown of stiff,
## pointed leaves sits on top. The whole fruit, crown included, is centered
## on the origin so it reaches no further one way than the other.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_pineapple.gd

const OUT := "res://fruit/models/pineapple.tres"

const RINGS := 72
const SEGMENTS := 120          # Fine enough to shape each fruitlet.
## The shape is built upright (crown at +y), then laid on its side.
const HALF_WIDTH := 0.42
const HALF_LENGTH := 0.52
const FRUITLETS_AROUND := 12   # Diamonds around the body.
const FRUITLET_HEIGHT := 0.15  # Height of each diamond along the body.
const FRUITLET_BUMP := 0.022

const LEAVES := 28
const LEAF_LENGTH := 0.42
const LEAF_WIDTH := 0.045
## Crown height above the body, roughly, used to center the whole fruit.
const CROWN_REACH := 0.36

const GOLD := Color(0.86, 0.62, 0.18)
const BROWN := Color(0.42, 0.30, 0.10)
const GREEN_EDGE := Color(0.40, 0.42, 0.12)
const EYE := Color(0.25, 0.15, 0.06)
const LEAF_DARK := Color(0.16, 0.34, 0.18)
const LEAF_LIGHT := Color(0.38, 0.58, 0.28)

## Lays the shape on its side: the +y (crown) end ends up at +x.
const LAY_DOWN := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))
## Moves the shape down its axis so the crown and the base reach equally far.
const SHIFT := Vector3(0, -CROWN_REACH * 0.5, 0)

func _init():
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_crown(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

## Upright point to final position.
func _place(v: Vector3) -> Vector3:
	return LAY_DOWN * (v + SHIFT)

## Where a point is within its fruitlet: 0 at the middle, 1 at the edge.
func _fruitlet(phi: float, theta: float) -> float:
	var s := theta * FRUITLETS_AROUND / TAU
	var t := HALF_LENGTH * cos(phi) / FRUITLET_HEIGHT
	# Two spirals crossing make diamonds: a cell in (p, q) is a diamond in (s, t).
	var p := s + t
	var q := s - t
	var fp := p - floorf(p)
	var fq := q - floorf(q)
	return maxf(absf(fp - 0.5), absf(fq - 0.5)) * 2.0

func _body_point(phi: float, theta: float) -> Vector3:
	# A barrel: fuller than an ellipse towards the ends, flat-topped under the crown.
	var radius := HALF_WIDTH * pow(sin(phi), 0.75)
	var y := HALF_LENGTH * cos(phi)
	# Each fruitlet bulges in the middle; the bulge fades out at the very ends.
	var e := _fruitlet(phi, theta)
	radius += FRUITLET_BUMP * (1.0 - e * e) * smoothstep(0.0, 0.35, sin(phi))
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var e := _fruitlet(phi, theta)
	var color := GOLD.lerp(BROWN, smoothstep(0.45, 0.95, e))
	# Greenish where the fruitlets meet, more so near the crown (less ripe).
	color = color.lerp(GREEN_EDGE, smoothstep(0.7, 1.0, e) * (0.3 + 0.4 * smoothstep(0.0, 1.2, PI - phi - 1.2)))
	# A small dark point in the middle of each fruitlet.
	return color.lerp(EYE, 1.0 - smoothstep(0.1, 0.22, e))

## Adds a triangle facing `outward` (Godot's front faces are clockwise from
## outside), with a color for each corner. Takes upright points.
func _tri(st: SurfaceTool, points: Array, colors: Array, outward: Vector3):
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var order := [0, 1, 2]
	if (b - a).cross(c - a).dot(outward) > 0.0:
		order = [0, 2, 1]
	for k in order:
		st.set_color(colors[k])
		st.add_vertex(_place(points[k]))

func _add_body(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One vertex per pole, rings without a duplicated seam column: smooth normals.
	st.set_color(_body_color(0.0, 0.0))
	st.add_vertex(_place(_body_point(0.0, 0.0)))
	for j in range(1, RINGS):
		var phi := PI * j / RINGS
		for i in SEGMENTS:
			var theta := TAU * i / SEGMENTS
			st.set_color(_body_color(phi, theta))
			st.add_vertex(_place(_body_point(phi, theta)))
	var bottom := 1 + (RINGS - 1) * SEGMENTS
	st.set_color(_body_color(PI, 0.0))
	st.add_vertex(_place(_body_point(PI, 0.0)))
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
	mat.roughness = 0.6
	st.set_material(mat)
	st.commit(mesh)

## Crown: stiff, pointed leaves in a rosette. Inner leaves stand nearly upright;
## outer ones are shorter and splay out.
func _add_crown(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_y := HALF_LENGTH - 0.02
	for i in LEAVES:
		var t := float(i) / (LEAVES - 1)  # 0 = innermost, 1 = outermost.
		var theta := i * 2.39996           # Golden angle: no two leaves line up.
		var tilt := lerpf(0.12, 1.0, t)    # Angle from upright (radians).
		var length := LEAF_LENGTH * lerpf(1.0, 0.6, t) * (0.9 + 0.1 * sin(i * 1.7))
		var out := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var root := out * lerpf(0.02, 0.09, t) + Vector3(0, top_y, 0)
		var steps := 6
		var rows := []
		for s in steps + 1:
			var u := float(s) / steps
			# Bends further outward towards the tip.
			var a := tilt + 0.35 * u * u
			var dir := Vector3(0, cos(a), 0) + out * sin(a)
			var center := root + dir * length * u * 0.9
			var half := LEAF_WIDTH * pow(1.0 - u, 0.8) * (0.7 + 0.3 * (1.0 - t))
			# V-shaped cross-section: edges raised either side of the midrib.
			var normal := dir.cross(side).normalized()
			var lift := normal * half * 0.6
			var color := LEAF_DARK.lerp(LEAF_LIGHT, smoothstep(0.0, 0.8, u) * 0.7 + 0.3 * t)
			rows.append([center - side * half + lift, center, center + side * half + lift, color, normal])
		for s in steps:
			var a: Array = rows[s]
			var b: Array = rows[s + 1]
			for edge in [[0, 1], [1, 2]]:
				_tri(st, [a[edge[0]], b[edge[0]], a[edge[1]]], [a[3], b[3], a[3]], a[4])
				_tri(st, [a[edge[1]], b[edge[0]], b[edge[1]]], [a[3], b[3], b[3]], a[4])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin leaves: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)
