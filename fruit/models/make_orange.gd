extends SceneTree
## Generates fruit/models/orange.tres: an orange 1 unit across, slightly
## squashed, centered on the origin. The stem end points up (+y).
##
## The peel's pores come from a tiling noise normal map projected onto the
## surface from three sides (triplanar), so there is no UV seam and no
## pinching at the poles. The noise is stored as settings and generated when
## the mesh loads, so the file stays small.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_orange.gd

const OUT := "res://fruit/models/orange.tres"

const RINGS := 40
const SEGMENTS := 56
const HALF_HEIGHT := 0.475   # Slightly squashed: 0.95 tall, 1.0 wide.
const STEM_ANGLE := 0.22     # Size of the shallow dip around the stem.
const STEM_DEPTH := 0.025
const NAVEL_ANGLE := 0.16    # Small dip at the bottom.
const NAVEL_DEPTH := 0.015

const PORE_SCALE := 2.5      # How often the pore texture repeats across the fruit.
const PORE_DEPTH := 0.6      # Strength of the pores' shading.

const PEEL := Color(0.98, 0.50, 0.04)
const PEEL_DEEP := Color(0.93, 0.40, 0.02)   # Slightly redder patches.
const PEEL_LIGHT := Color(0.99, 0.62, 0.12)  # Paler near the stem and navel.
const NAVEL_COLOR := Color(0.72, 0.45, 0.12)
const BUTTON_COLOR := Color(0.38, 0.50, 0.16)
const STEM_COLOR := Color(0.45, 0.42, 0.20)

func _init():
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_button(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	if phi < STEM_ANGLE:
		y -= STEM_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / STEM_ANGLE)
	var from_bottom := PI - phi
	if from_bottom < NAVEL_ANGLE:
		y += NAVEL_DEPTH * smoothstep(0.0, 1.0, 1.0 - from_bottom / NAVEL_ANGLE)
	# Very gentle lumps: oranges are rounder than most fruit, but not perfect.
	radius *= 1.0 + 0.012 * sin(3.0 * theta + 2.0 * phi) + 0.008 * sin(5.0 * theta - 3.0 * phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	# Soft blotches of deeper orange, as on a real peel.
	var blotch := 0.5 + 0.5 * sin(2.0 * theta + 3.0 * phi) * sin(3.0 * theta - phi + 1.0)
	var color := PEEL.lerp(PEEL_DEEP, 0.6 * blotch)
	# Paler around both ends.
	var ends := maxf(1.0 - phi / 0.6, 1.0 - (PI - phi) / 0.5)
	color = color.lerp(PEEL_LIGHT, 0.6 * smoothstep(0.0, 1.0, ends))
	if PI - phi < NAVEL_ANGLE * 0.6:
		color = NAVEL_COLOR
	return color

## Adds a triangle facing `outward` (Godot's front faces are clockwise from outside).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _peel_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.frequency = 0.09
	noise.seed = 7
	var pores := NoiseTexture2D.new()
	pores.width = 256
	pores.height = 256
	pores.seamless = true
	pores.as_normal_map = true
	pores.bump_strength = 6.0
	pores.noise = noise

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.42  # The oily peel has a soft shine.
	mat.normal_enabled = true
	mat.normal_texture = pores
	mat.normal_scale = PORE_DEPTH
	mat.uv1_triplanar = true
	mat.uv1_triplanar_sharpness = 2.0
	mat.uv1_scale = Vector3.ONE * PORE_SCALE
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
	st.set_material(_peel_material())
	st.commit(mesh)

## The small star-shaped button where the stem was, with a short cut stub.
func _add_button(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_y := _body_point(0.0, 0.0).y
	var points := 5
	var outer := 0.075
	var inner := 0.04
	var center := Vector3(0, top_y + 0.012, 0)
	st.set_color(BUTTON_COLOR)
	for k in points * 2:
		var a0 := TAU * k / (points * 2)
		var a1 := TAU * (k + 1) / (points * 2)
		var r0 := outer if k % 2 == 0 else inner
		var r1 := outer if (k + 1) % 2 == 0 else inner
		# Rim sits just above the peel's dip so it hugs the surface.
		var p0 := Vector3(r0 * cos(a0), 0, r0 * sin(a0))
		var p1 := Vector3(r1 * cos(a1), 0, r1 * sin(a1))
		p0.y = _surface_y(r0) + 0.004
		p1.y = _surface_y(r1) + 0.004
		_tri(st, center, p0, p1, Vector3.UP)
	# Stub of stem.
	st.set_color(STEM_COLOR)
	var segs := 8
	var radius := 0.022
	var height := 0.035
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var lo := center - Vector3(0, 0.005, 0)
		var hi := center + Vector3(0.004, height, 0)
		var out := (p0 + p1).normalized()
		_tri(st, lo + p0, hi + p0 * 0.85, lo + p1, out)
		_tri(st, lo + p1, hi + p0 * 0.85, hi + p1 * 0.85, out)
		_tri(st, hi, hi + p0 * 0.85, hi + p1 * 0.85, Vector3.UP)  # Cut end.
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.commit(mesh)

## Height of the top of the peel at distance `r` from the axis.
func _surface_y(r: float) -> float:
	# Search the profile for the angle at that radius (the top is monotonic).
	var lo := 0.0
	var hi := PI * 0.5
	for i in 24:
		var mid := (lo + hi) * 0.5
		if 0.5 * sin(mid) < r:
			lo = mid
		else:
			hi = mid
	return _body_point(lo, 0.0).y
