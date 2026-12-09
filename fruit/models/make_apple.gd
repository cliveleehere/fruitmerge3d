extends SceneTree
## Generates fruit/models/apple.tres: an apple 1 unit across, centered on the
## origin, stem up (+y). Broad shoulders taper to five soft lobes at the
## bottom; a deep hollow on top holds a thin stem, and a small dried star sits
## in the dimple underneath. Glossy red skin with vertical streaks, turning
## yellow-green on the shaded side and in the hollow.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_apple.gd

const OUT := "res://fruit/models/apple.tres"

const RINGS := 44
const SEGMENTS := 60
const HALF_HEIGHT := 0.46
const TAPER := 0.12          # How much narrower the bottom is than the shoulders.
const LOBES := 5
const LOBE_DEPTH := 0.025
const HOLLOW_ANGLE := 0.5    # Size of the hollow around the stem.
const HOLLOW_DEPTH := 0.13
const DIMPLE_ANGLE := 0.4    # Size of the dimple at the bottom.
const DIMPLE_DEPTH := 0.05
const STEM_LENGTH := 0.17
const STEM_RADIUS := 0.017

const RED := Color(0.78, 0.08, 0.09)
const RED_DEEP := Color(0.55, 0.03, 0.07)
const STREAK := Color(0.90, 0.28, 0.18)
const GREEN := Color(0.86, 0.82, 0.32)       # Shaded side and the hollow.
const CALYX_COLOR := Color(0.30, 0.20, 0.12)
const STEM_COLOR := Color(0.36, 0.24, 0.13)

## Direction the red faces: the side that got the most sun.
const SUN_DIR := Vector3(-0.5, 0.3, 0.8)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 5
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_stem_and_calyx(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	# Narrower towards the bottom, with soft lobes there.
	var lower := smoothstep(PI * 0.45, PI, phi)
	radius *= 1.0 - TAPER * lower
	radius *= 1.0 + LOBE_DEPTH / 0.5 * cos(LOBES * theta) * smoothstep(1.5, 2.6, phi)
	# Deep hollow around the stem.
	if phi < HOLLOW_ANGLE:
		y -= HOLLOW_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / HOLLOW_ANGLE)
	# Shallower dimple underneath.
	if PI - phi < DIMPLE_ANGLE:
		y += DIMPLE_DEPTH * smoothstep(0.0, 1.0, 1.0 - (PI - phi) / DIMPLE_ANGLE)
	# Gentle, uneven lumps.
	radius *= 1.0 + 0.01 * sin(3.0 * theta + 2.0 * phi + 0.5) + 0.006 * sin(7.0 * theta - phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var sun := dir.dot(SUN_DIR.normalized())
	var patch := 0.3 * _noise.get_noise_3dv(dir * 2.0)
	# Red where the sun reached, fading to yellow-green on the far side.
	var color := GREEN.lerp(RED, smoothstep(-0.75, -0.1, sun + patch))
	color = color.lerp(RED_DEEP, smoothstep(0.1, 0.9, sun + patch) * 0.7)
	# Vertical streaks: noise stretched from stem to bottom.
	var around := Vector3(cos(theta) * 6.0, sin(theta) * 6.0, phi * 0.7)
	var streak := _noise.get_noise_3dv(around + Vector3(0, 0, 20))
	var red_amount := smoothstep(-0.6, -0.1, sun + patch)
	color = color.lerp(STREAK, smoothstep(0.1, 0.5, streak) * 0.45 * red_amount)
	# Yellow-green inside the hollow and the dimple, where the sun never got.
	var hidden := maxf(1.0 - phi / (HOLLOW_ANGLE * 1.1), 1.0 - (PI - phi) / (DIMPLE_ANGLE * 0.9))
	return color.lerp(GREEN, 0.8 * smoothstep(0.0, 1.0, hidden))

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
	mat.roughness = 0.25  # Polished, waxy skin.
	st.set_material(mat)
	st.commit(mesh)

func _add_stem_and_calyx(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Thin stem curving gently out of the hollow.
	st.set_color(STEM_COLOR)
	var base := Vector3(0, _body_point(0.0, 0.0).y - 0.01, 0)
	var steps := 6
	var segs := 8
	var rings := []
	for s in steps + 1:
		var t := float(s) / steps
		var center := base + Vector3(0.035 * t * t, STEM_LENGTH * t, 0.012 * t * t)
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
		_tri(st, top, top_ring[i], top_ring[(i + 1) % segs], Vector3.UP)  # Cut end.

	# Dried star in the dimple underneath: five small sepals curling inward.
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
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.commit(mesh)
