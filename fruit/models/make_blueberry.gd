extends SceneTree
## Run headless with -s res://fruit/models/make_blueberry.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/blueberry.tres"

const RINGS := 19
const SEGMENTS := 26
const HALF_HEIGHT := 0.45
const CRATER_ANGLE := 0.49
const CRATER_DEPTH := 0.08
const SEPALS := 5

const SKIN := Color(0.10, 0.15, 0.44)
const BLOOM := Color(0.54, 0.68, 0.95)
const CRATER := Color(0.13, 0.10, 0.22)
const SEPAL_COLOR := Color(0.40, 0.43, 0.78)

func _init():
	var image := Baker.texture("blueberry", _body_color, _body_point, Vector2.ZERO, 256)
	var mesh := Baker.body("blueberry", image, _body_point, RINGS, SEGMENTS, 0.6)
	if mesh == null:
		quit(1)
		return
	_add_crown(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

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
