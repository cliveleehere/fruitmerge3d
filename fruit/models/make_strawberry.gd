extends SceneTree
## Generates fruit/models/strawberry.tres: a strawberry 1 unit across at its
## widest, a little taller than wide, centered on the origin. Leaves point up (+y).
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_strawberry.gd

const OUT := "res://fruit/models/strawberry.tres"

const RINGS := 40
const SEGMENTS := 48
const TOP_HEIGHT := 0.42    # Height of the rounded shoulders above the widest point.
const TIP_LENGTH := 0.62    # Length of the cone below the widest point.
const TIP_NARROWING := 0.35 # How much the cone narrows towards the tip (0 = egg).
const LIFT := 0.1           # Raises the shape so it is centered on the origin.
const DIMPLE_ANGLE := 0.35  # Where the leaves attach: a shallow dip on top.
const DIMPLE_DEPTH := 0.05

const SEED_SPACING := 0.11  # Distance between seeds along a row.
const SEED_ROW_STEP := 0.2  # Angle between rows of seeds (radians).
const SEPALS := 8
const LEAF_LENGTH := 0.38
const LEAF_WIDTH := 0.075
const STEM_HEIGHT := 0.07
const STEM_RADIUS := 0.03

const RED := Color(0.80, 0.06, 0.08)
const RED_TIP := Color(0.62, 0.03, 0.06)
const RED_SHOULDER := Color(0.88, 0.22, 0.18)
const SEED_COLOR := Color(0.93, 0.82, 0.35)
const LEAF_COLOR := Color(0.24, 0.52, 0.14)
const STEM_COLOR := Color(0.30, 0.48, 0.16)

func _init():
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_seeds(mesh)
	_add_calyx(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

## Point on the body at angle `phi` from the top (0..PI) and `theta` around.
func _body_point(phi: float, theta: float) -> Vector3:
	var c := cos(phi)
	var radius := 0.5 * sin(phi)
	var y: float
	if c >= 0.0:
		y = TOP_HEIGHT * c                 # Squat, rounded shoulders.
	else:
		var depth := -c
		y = -TIP_LENGTH * depth            # Longer cone below...
		radius *= 1.0 - TIP_NARROWING * depth  # ...narrowing to the tip.
	if phi < DIMPLE_ANGLE:
		y -= DIMPLE_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / DIMPLE_ANGLE)
	# Gentle lumps, as real strawberries are never perfectly smooth.
	radius *= 1.0 + 0.02 * sin(4.0 * theta + 3.0 * phi) + 0.012 * sin(7.0 * theta - 2.0 * phi)
	return Vector3(radius * cos(theta), y + LIFT, radius * sin(theta))

## Outward surface normal of the body, from neighbouring points.
func _body_normal(phi: float, theta: float) -> Vector3:
	var e := 0.001
	var d_phi := _body_point(phi + e, theta) - _body_point(phi - e, theta)
	var d_theta := _body_point(phi, theta + e) - _body_point(phi, theta - e)
	var n := d_phi.cross(d_theta).normalized()
	var p := _body_point(phi, theta)
	if n.dot(Vector3(p.x, 0, p.z)) < 0.0 and phi > 0.1 and phi < PI - 0.1:
		n = -n
	return n

func _body_color(phi: float) -> Color:
	var t := phi / PI
	var color := RED.lerp(RED_TIP, smoothstep(0.55, 1.0, t))
	return RED_SHOULDER.lerp(color, smoothstep(0.08, 0.3, t))

## Adds a triangle facing `outward` (Godot's front faces are clockwise from outside).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _material(roughness: float, double_sided := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _add_body(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One vertex per pole, rings without a duplicated seam column: smooth normals.
	st.set_color(_body_color(0.0))
	st.add_vertex(_body_point(0.0, 0.0))
	for j in range(1, RINGS):
		var phi := PI * j / RINGS
		for i in SEGMENTS:
			st.set_color(_body_color(phi))
			st.add_vertex(_body_point(phi, TAU * i / SEGMENTS))
	var bottom := 1 + (RINGS - 1) * SEGMENTS
	st.set_color(_body_color(PI))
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
	st.set_material(_material(0.3))  # Glossy skin.
	st.commit(mesh)

func _add_seeds(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(SEED_COLOR)
	var row := 0
	var phi := 0.75  # Start below the leaves.
	while phi < PI - 0.22:
		var ring_radius := Vector2(_body_point(phi, 0.0).x, _body_point(phi, 0.0).z).length()
		var count := maxi(4, roundi(TAU * ring_radius / SEED_SPACING))
		for k in count:
			# Every other row is shifted half a step, so seeds sit staggered.
			var theta := TAU * (k + 0.5 * (row % 2)) / count
			_add_seed(st, phi, theta)
		phi += SEED_ROW_STEP
		row += 1
	st.generate_normals()  # No shared vertices: crisp facets.
	st.set_material(_material(0.6))
	st.commit(mesh)

## A small diamond-shaped seed, pointing down the berry, half sunk into the skin.
func _add_seed(st: SurfaceTool, phi: float, theta: float):
	var n := _body_normal(phi, theta)
	var down := (_body_point(phi + 0.01, theta) - _body_point(phi, theta)).normalized()
	var side := n.cross(down).normalized()
	var c := _body_point(phi, theta) + n * 0.002
	var ends := [c - down * 0.02, c + side * 0.011, c + down * 0.02, c - side * 0.011]
	var top := c + n * 0.01
	var under := c - n * 0.006
	for k in 4:
		var e0: Vector3 = ends[k]
		var e1: Vector3 = ends[(k + 1) % 4]
		var mid := (e0 + e1) * 0.5
		_tri(st, top, e0, e1, (mid - c) + n * 0.5)
		_tri(st, under, e1, e0, (mid - c) - n * 0.5)

## Height of the body's top surface at distance `r` from the center line.
func _top_y(r: float) -> float:
	var phi := asin(clampf(r / 0.5, 0.0, 1.0))
	return _body_point(phi, 0.0).y

func _add_calyx(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(LEAF_COLOR)
	var steps := 8
	for k in SEPALS:
		var theta := TAU * k / SEPALS + 0.2 * sin(k * 2.3)  # Slightly uneven spacing.
		var length := LEAF_LENGTH * (0.85 + 0.15 * sin(k * 1.7))
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var rows := []
		for s in steps + 1:
			var t := float(s) / steps
			var r := 0.04 + length * t
			# Lies on the shoulders, arching up a little in the middle.
			var y := _top_y(r) + 0.012 + 0.025 * sin(PI * t)
			var center := dir * r + Vector3(0, y, 0)
			var half_width := LEAF_WIDTH * sin(PI * pow(t, 0.65)) * (1.0 - 0.15 * t)
			# Raised midrib, so the leaf has a crease rather than being flat.
			rows.append([center - side * half_width, center + Vector3(0, 0.008, 0), center + side * half_width])
		for s in steps:
			var a: Array = rows[s]
			var b: Array = rows[s + 1]
			for edge in [[0, 1], [1, 2]]:
				_tri(st, a[edge[0]], b[edge[0]], a[edge[1]], Vector3.UP)
				_tri(st, a[edge[1]], b[edge[0]], b[edge[1]], Vector3.UP)
	# Short stem in the middle.
	st.set_color(STEM_COLOR)
	var base_y := _top_y(0.0) + 0.01
	var segs := 8
	var lean := Vector3(0.015, 0, 0.01)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * STEM_RADIUS
		var p1 := Vector3(cos(a1), 0, sin(a1)) * STEM_RADIUS
		var lo := Vector3(0, base_y, 0)
		var hi := Vector3(0, base_y + STEM_HEIGHT, 0) + lean
		var out := (p0 + p1).normalized()
		_tri(st, lo + p0, hi + p0 * 0.8, lo + p1, out)
		_tri(st, lo + p1, hi + p0 * 0.8, hi + p1 * 0.8, out)
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)  # Cut end.
	st.generate_normals()
	st.set_material(_material(0.7, true))  # Thin leaves: visible from both sides.
	st.commit(mesh)
