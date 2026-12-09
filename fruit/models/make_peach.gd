extends SceneTree
## Generates fruit/models/peach.tres: a peach 1 unit across, centered on the
## origin, stem up (+y). A crease runs down one side (+x), from the stem to a
## small point at the bottom. The skin is matte with a soft glow at the edges,
## which reads as fuzz, and is blushed red on one side over golden yellow.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_peach.gd

const OUT := "res://fruit/models/peach.tres"

const RINGS := 44
const SEGMENTS := 64
const HALF_HEIGHT := 0.47     # A little less tall than wide.
const CREASE_DEPTH := 0.035   # Depth of the groove down the +x side.
const CREASE_WIDTH := 0.22    # Angle (radians around) the groove spans.
const CHEEK := 0.025          # The two halves bulge a little either side of it.
const STEM_ANGLE := 0.3       # Size of the dip around the stem.
const STEM_DEPTH := 0.06
const TIP := 0.02             # Small point at the bottom.
const LEAF_LENGTH := 0.34
const LEAF_WIDTH := 0.085

const GOLD := Color(0.98, 0.72, 0.34)
const GOLD_PALE := Color(0.99, 0.82, 0.50)  # Around the stem.
const BLUSH := Color(0.88, 0.30, 0.22)
const BLUSH_DEEP := Color(0.68, 0.13, 0.16)
const STEM_COLOR := Color(0.40, 0.28, 0.16)
const LEAF_COLOR := Color(0.28, 0.50, 0.16)

## Direction the blush faces: the side that got the most sun.
const BLUSH_DIR := Vector3(0.6, 0.35, 0.72)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 3
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_stem_and_leaf(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

## Signed angle from the crease (theta = 0), in -PI..PI.
func _from_crease(theta: float) -> float:
	return wrapf(theta, -PI, PI)

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	var d := _from_crease(theta)
	# Groove down the +x side, strongest around the middle, fading at the ends.
	var along := sin(phi)
	radius *= 1.0 - CREASE_DEPTH / 0.5 * exp(-pow(d / (CREASE_WIDTH * 0.5), 2.0)) * along
	# Cheeks: each half bulges at its own center, so the groove sits between them.
	radius *= 1.0 + CHEEK / 0.5 * pow(sin(d), 2.0) * along
	# Stem dip on top.
	if phi < STEM_ANGLE:
		y -= STEM_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / STEM_ANGLE)
	# Small point at the bottom.
	y -= TIP * exp(-pow((PI - phi) / 0.25, 2.0))
	# Gentle, uneven lumps.
	radius *= 1.0 + 0.012 * sin(3.0 * theta + 2.0 * phi + 1.0) + 0.008 * sin(5.0 * theta - phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var sun := dir.dot(BLUSH_DIR.normalized())
	# Blotchy edge to the blush, as on real peaches: smooth noise over the
	# surface, sampled in 3D so it has no seam or pattern around the stem.
	var mottle := 0.35 * _noise.get_noise_3dv(dir * 2.5) + 0.12 * _noise.get_noise_3dv(dir * 7.0 + Vector3(9, 0, 0))
	var blush := smoothstep(-0.05, 0.6, sun + mottle)
	var color := GOLD.lerp(BLUSH, blush)
	color = color.lerp(BLUSH_DEEP, smoothstep(0.6, 1.05, sun + mottle * 0.7) * 0.7)
	# Paler around the stem, where the leaves shaded it.
	return color.lerp(GOLD_PALE, 0.45 * smoothstep(0.0, 1.0, 1.0 - phi / (STEM_ANGLE * 1.6)))

## Adds a triangle facing `outward` (Godot's front faces are clockwise from outside).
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
	mat.roughness = 0.85  # Fuzzy skin: no sharp highlight...
	mat.rim_enabled = true  # ...but a soft glow where it curves away.
	mat.rim = 0.35
	mat.rim_tint = 0.6
	st.set_material(mat)
	st.commit(mesh)

## Height of the top of the skin at distance `r` from the axis, towards `theta`.
func _surface_y(r: float, theta: float) -> float:
	var lo := 0.0
	var hi := PI * 0.5
	for i in 24:
		var mid := (lo + hi) * 0.5
		var p := _body_point(mid, theta)
		if Vector2(p.x, p.z).length() < r:
			lo = mid
		else:
			hi = mid
	return _body_point(lo, theta).y

func _add_stem_and_leaf(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Short woody stem, rising out of the dip.
	st.set_color(STEM_COLOR)
	var base_y := _surface_y(0.0, 0.0) - 0.005
	var segs := 8
	var radius := 0.028
	var height := 0.07
	var lean := Vector3(-0.012, 0, 0.008)
	var hi := Vector3(0, base_y + height, 0) + lean
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var lo := Vector3(0, base_y, 0)
		var out := (p0 + p1).normalized()
		_tri(st, lo + p0, hi + p0 * 0.8, lo + p1, out)
		_tri(st, lo + p1, hi + p0 * 0.8, hi + p1 * 0.8, out)
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)  # Cut end.

	# One leaf from the stem, lying back along the top, away from the crease.
	st.set_color(LEAF_COLOR)
	var theta := 2.4
	var dir := Vector3(cos(theta), 0, sin(theta))
	var side := Vector3(-sin(theta), 0, cos(theta))
	var steps := 10
	var rows := []
	for s in steps + 1:
		var t := float(s) / steps
		var r := 0.03 + LEAF_LENGTH * t
		# Starts at the stem's top, settles onto the skin, and curls up at the tip.
		var skin := _surface_y(r, theta) + 0.015
		var y := lerpf(hi.y - 0.02, skin, smoothstep(0.0, 0.35, t)) + 0.03 * pow(t, 3.0)
		var center := dir * r + side * 0.03 * sin(PI * t) + Vector3(0, y, 0)
		var half_width := LEAF_WIDTH * sin(PI * pow(t, 0.7)) * (1.0 - 0.2 * t)
		# Folded slightly along the midrib.
		rows.append([center - side * half_width + Vector3(0, 0.012, 0), center,
			center + side * half_width + Vector3(0, 0.012, 0)])
	for s in steps:
		var a: Array = rows[s]
		var b: Array = rows[s + 1]
		for edge in [[0, 1], [1, 2]]:
			_tri(st, a[edge[0]], b[edge[0]], a[edge[1]], Vector3.UP)
			_tri(st, a[edge[1]], b[edge[0]], b[edge[1]], Vector3.UP)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin leaf: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)
