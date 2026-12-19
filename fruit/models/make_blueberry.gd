extends SceneTree
## 1 unit across and centered on the origin, the same size as the default
## sphere, so Fruit's scaling and sphere collision still fit it.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_blueberry.gd

const OUT := "res://fruit/models/blueberry.tres"

const RINGS := 28
const SEGMENTS := 40
const HALF_HEIGHT := 0.45
const CRATER_ANGLE := 0.49
const CRATER_DEPTH := 0.08
const SEPALS := 5

const SKIN := Color(0.10, 0.15, 0.44)
const BLOOM := Color(0.54, 0.68, 0.95)
const CRATER := Color(0.13, 0.10, 0.22)
const SEPAL_COLOR := Color(0.40, 0.43, 0.78)

func _init():
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_crown(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print("saved %s: %s" % [OUT, error_string(err)])
	quit()

func _profile(phi: float) -> Vector2:
	return Vector2(0.5 * sin(phi), HALF_HEIGHT * cos(phi))

func _body_point(phi: float, theta: float) -> Vector3:
	var p := _profile(phi)
	var y := p.y
	if phi < CRATER_ANGLE:
		var t := 1.0 - phi / CRATER_ANGLE
		y -= CRATER_DEPTH * smoothstep(0.0, 1.0, t)
	y += 0.02 * exp(-pow((phi - CRATER_ANGLE) / 0.08, 2.0))
	# Small, smooth unevenness so it doesn't look machine-made.
	var wobble := 1.0 + 0.015 * sin(3.0 * theta + 2.0 * phi) + 0.01 * sin(5.0 * theta - phi)
	return Vector3(p.x * wobble * cos(theta), y, p.x * wobble * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var dust := sin(7.0 * theta + 4.0 * phi) * sin(phi)
	var patch := dir.dot(Vector3(-0.8, 0.4, 0.45).normalized()) + 0.09 * dust
	var color := SKIN.lerp(BLOOM, 0.18 + 0.09 * dust + 0.7 * smoothstep(0.55, 1.0, patch))
	if phi < CRATER_ANGLE:
		color = CRATER.lerp(color, smoothstep(0.45, 1.0, phi / CRATER_ANGLE))
	return color

func _add_body(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One vertex per pole and one ring per latitude, with no duplicated seam
	# column, so the smoothed normals have no visible seam or pinched poles.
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

	# Godot treats clockwise triangles (seen from outside) as front faces.
	for i in SEGMENTS:
		var n := (i + 1) % SEGMENTS
		st.add_index(0); st.add_index(1 + i); st.add_index(1 + n)
	for j in range(1, RINGS - 1):
		var row := 1 + (j - 1) * SEGMENTS
		for i in SEGMENTS:
			var n := (i + 1) % SEGMENTS
			var a := row + i
			var b := row + SEGMENTS + i
			var a1 := row + n
			var b1 := row + SEGMENTS + n
			st.add_index(a); st.add_index(b); st.add_index(a1)
			st.add_index(a1); st.add_index(b); st.add_index(b1)
	var last := 1 + (RINGS - 2) * SEGMENTS
	for i in SEGMENTS:
		var n := (i + 1) % SEGMENTS
		st.add_index(last + i); st.add_index(bottom); st.add_index(last + n)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	# A soft glow at grazing angles reads as the berry's powdery bloom.
	mat.rim_enabled = true
	mat.rim = 0.35
	mat.rim_tint = 0.4
	st.set_material(mat)
	st.commit(mesh)

func _add_crown(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := _profile(CRATER_ANGLE)
	var rim_r := rim.x * 0.92
	var rim_y := rim.y + 0.005
	var half_width := 0.55  # Neighbours nearly touch.
	for k in SEPALS:
		var theta := TAU * k / SEPALS + 0.3
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var base_l := Vector3(rim_r * cos(theta - half_width), rim_y, rim_r * sin(theta - half_width))
		var base_r := Vector3(rim_r * cos(theta + half_width), rim_y, rim_r * sin(theta + half_width))
		var mid := dir * rim_r * 1.02 + Vector3(0, rim_y + 0.015, 0)
		var tip := dir * rim_r * 1.36 + side * 0.015 + Vector3(0, rim_y + 0.09, 0)
		st.set_color(SEPAL_COLOR)
		for tri in [[base_l, mid, tip], [mid, base_r, tip]]:
			for v in tri:
				st.add_vertex(v)
	st.generate_normals()  # No shared vertices: flat-shaded facets.
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin leaves: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)
