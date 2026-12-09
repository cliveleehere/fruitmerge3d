extends SceneTree
## Generates fruit/models/lemon.tres: a lemon lying on its side, its long axis
## along x, centered on the origin. It is 0.92 across and about 1.37 long from
## tip to tip: about the volume of a 1-unit sphere, so it looks the same size
## as the round fruits. The stem end points to +x, the pointed tip to -x.
##
## The peel's pores come from a tiling noise normal map projected onto the
## surface from three sides (triplanar), as on the orange.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_lemon.gd

const OUT := "res://fruit/models/lemon.tres"

const RINGS := 48
const SEGMENTS := 48
## The shape is built with its long axis along y, then laid on its side.
const HALF_WIDTH := 0.46       # Radius at the middle.
const HALF_LENGTH := 0.6       # Half the length of the body, without the tips.
const STEM_TIP := 0.07         # How far the stem end's nub sticks out.
const BLOSSOM_TIP := 0.1       # The other end comes to a sharper point.
const TIP_SPREAD := 0.28       # Angle over which a nub blends into the body.

const PORE_SCALE := 3.2
const PORE_DEPTH := 0.5

const PEEL := Color(0.98, 0.84, 0.10)
const PEEL_DEEP := Color(0.95, 0.76, 0.06)
const PEEL_GREEN := Color(0.80, 0.80, 0.16)   # Greenish towards the tips.
const BUTTON_COLOR := Color(0.42, 0.48, 0.16)
const STEM_COLOR := Color(0.48, 0.42, 0.20)

## Lays the shape on its side: the +y (stem) end ends up at +x.
const LAY_DOWN := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))

func _init():
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_button(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

## Point on the peel, upright (long axis along y), at angle `phi` from the
## stem end and `theta` around.
func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * sin(phi)
	var y := HALF_LENGTH * cos(phi)
	# A nub at each end: pull the surface near the poles outward along the axis.
	y += STEM_TIP * exp(-pow(phi / TIP_SPREAD, 2.0))
	y -= BLOSSOM_TIP * exp(-pow((PI - phi) / TIP_SPREAD, 2.0))
	# Lemons are a little lumpy and never quite symmetric.
	radius *= 1.0 + 0.015 * sin(3.0 * theta + 2.0 * phi) + 0.01 * sin(5.0 * theta - 3.0 * phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var blotch := 0.5 + 0.5 * sin(2.0 * theta + 3.0 * phi) * sin(3.0 * theta - phi + 1.0)
	var color := PEEL.lerp(PEEL_DEEP, 0.5 * blotch)
	var ends := maxf(1.0 - phi / 0.5, 1.0 - (PI - phi) / 0.45)
	return color.lerp(PEEL_GREEN, 0.7 * smoothstep(0.0, 1.0, ends))

## Adds a triangle facing `outward` (Godot's front faces are clockwise from
## outside). Takes upright points and lays them down.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(LAY_DOWN * a)
	st.add_vertex(LAY_DOWN * b)
	st.add_vertex(LAY_DOWN * c)

func _peel_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.frequency = 0.1
	noise.seed = 11
	var pores := NoiseTexture2D.new()
	pores.width = 256
	pores.height = 256
	pores.seamless = true
	pores.as_normal_map = true
	pores.bump_strength = 5.0
	pores.noise = noise

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.38  # Waxy shine.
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
	st.set_material(_peel_material())
	st.commit(mesh)

## The small star-shaped button on the stem end's nub, with a short stub.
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
	# Stub of stem.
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
		_tri(st, hi, hi + p0 * 0.85, hi + p1 * 0.85, Vector3.UP)  # Cut end.
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.commit(mesh)

## Height of the stem end of the peel (upright) at distance `r` from the axis.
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
