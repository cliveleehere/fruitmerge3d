extends SceneTree
## Generates fruit/models/watermelon.tres: a round watermelon 1 unit across,
## slightly squashed, centered on the origin, stem up (+y). Dark green stripes
## with jagged, wandering edges run from stem to bottom over light green; a
## creamy yellow field spot marks the side it lay on. Round rather than long,
## as it is the biggest fruit and has to fit the play field.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_watermelon.gd

const OUT := "res://fruit/models/watermelon.tres"

const RINGS := 64
const SEGMENTS := 160          # Fine enough around for jagged stripe edges.
const HALF_HEIGHT := 0.48
const STRIPES := 14
const STRIPE_WIDTH := 0.5      # Share of each stripe's period that is dark.
const SCAR_ANGLE := 0.1        # Small dip around the stem.
const SPOT_ANGLE := 0.08       # Small spot underneath.

const LIGHT := Color(0.56, 0.72, 0.34)
const DARK := Color(0.10, 0.30, 0.12)
const DARK_INNER := Color(0.08, 0.24, 0.10)
const FIELD_SPOT := Color(0.86, 0.80, 0.46)
const END_SPOT := Color(0.40, 0.42, 0.22)
const STEM_COLOR := Color(0.38, 0.40, 0.18)

## Direction of the field spot, where the melon rested on the ground.
const FIELD_DIR := Vector3(0.75, -0.25, -0.6)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 17
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_stem(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _dir(phi: float, theta: float) -> Vector3:
	return Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	if phi < SCAR_ANGLE:
		y -= 0.012 * smoothstep(0.0, 1.0, 1.0 - phi / SCAR_ANGLE)
	# Gentle unevenness: a melon this size is never quite round.
	radius *= 1.0 + 0.012 * _noise.get_noise_3dv(_dir(phi, theta) * 1.3)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

## 1 inside a dark stripe, 0 in the light gaps between them.
func _stripe(phi: float, theta: float) -> float:
	var dir := _dir(phi, theta)
	# Stripes wander slowly as they run down the melon...
	var s := theta * STRIPES / TAU + 0.35 * _noise.get_noise_3dv(dir * 1.5 + Vector3(0, 0, 30))
	# ...and their edges are ragged, with small teeth reaching into the gaps.
	var ragged := 0.12 * _noise.get_noise_3dv(dir * 9.0) + 0.06 * _noise.get_noise_3dv(dir * 22.0 + Vector3(5, 0, 0))
	var across := absf(s - floorf(s) - 0.5) * 2.0  # 0 in the middle of a stripe, 1 between.
	# Stripes narrow towards the ends, where they all meet.
	var width := STRIPE_WIDTH * (0.75 + 0.25 * sin(phi))
	return 1.0 - smoothstep(width - 0.04, width + 0.04, across + ragged)

func _body_color(phi: float, theta: float) -> Color:
	var dir := _dir(phi, theta)
	var dark := DARK.lerp(DARK_INNER, 0.5 + 0.5 * _noise.get_noise_3dv(dir * 6.0 + Vector3(0, 40, 0)))
	var light := LIGHT.lerp(LIGHT.darkened(0.12), 0.5 + 0.5 * _noise.get_noise_3dv(dir * 5.0 + Vector3(60, 0, 0)))
	var color := light.lerp(dark, _stripe(phi, theta))
	# Field spot: a soft, blotchy patch where the melon lay on the ground.
	var spot := dir.dot(FIELD_DIR.normalized()) + 0.08 * _noise.get_noise_3dv(dir * 4.0 + Vector3(0, 0, 80))
	color = color.lerp(FIELD_SPOT, smoothstep(0.82, 0.93, spot) * 0.9)
	# Small spots at the stem and the bottom.
	color = color.lerp(END_SPOT, 1.0 - smoothstep(SCAR_ANGLE * 0.4, SCAR_ANGLE, phi))
	return color.lerp(END_SPOT, 1.0 - smoothstep(SPOT_ANGLE * 0.5, SPOT_ANGLE, PI - phi))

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
	mat.roughness = 0.35  # Smooth, slightly glossy rind.
	st.set_material(mat)
	st.commit(mesh)

## Short, slightly bent stem, cut off at the end.
func _add_stem(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(STEM_COLOR)
	var base := Vector3(0, _body_point(0.0, 0.0).y - 0.005, 0)
	var segs := 8
	var steps := 4
	var rings := []
	for s in steps + 1:
		var t := float(s) / steps
		var center := base + Vector3(0.03 * t * t, 0.05 * t, 0.01 * t)
		var r := 0.018 * (1.0 + 0.6 * (1.0 - smoothstep(0.0, 0.3, t)))  # Flares at the base.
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
		_tri(st, top, top_ring[i], top_ring[(i + 1) % segs], Vector3.UP)  # Cut end.
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	st.set_material(mat)
	st.commit(mesh)
