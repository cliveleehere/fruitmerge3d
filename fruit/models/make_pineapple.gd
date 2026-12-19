extends SceneTree
## Run headless with -s res://fruit/models/make_pineapple.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/pineapple.tres"

const PRINT_ANCHOR := Vector2(1.3625, PI / 2)
const RINGS := 38
const SEGMENTS := 56
const HALF_WIDTH := 0.42
const HALF_LENGTH := 0.52
const FRUITLETS_AROUND := 14
const FRUITLET_HEIGHT := 0.17
const FRUITLET_BUMP := 0.028

const LEAVES := 22
const LEAF_LENGTH := 0.49
const LEAF_WIDTH := 0.072
const CROWN_REACH := 0.415

const GOLD := Color(1.0, 0.74, 0.16)
const BROWN := Color(0.30, 0.17, 0.035)
const GREEN_EDGE := Color(0.31, 0.34, 0.055)
const EYE := Color(0.25, 0.15, 0.06)
const LEAF_DARK := Color(0.16, 0.34, 0.18)
const LEAF_LIGHT := Color(0.44, 0.73, 0.17)

const LAY_DOWN := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))
const SHIFT := Vector3(0, -CROWN_REACH * 0.5, 0)

func _init():
	var image := Baker.texture("pineapple", _body_color, _sticker_point, PRINT_ANCHOR, 512)
	var normals := _bake_normals(image.get_size())
	if normals == null:
		quit(1)
		return
	var mesh := Baker.body("pineapple", image, _sticker_point, RINGS, SEGMENTS, 0.66, normals)
	if mesh == null:
		quit(1)
		return
	_add_crown(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

func _place(v: Vector3) -> Vector3:
	return LAY_DOWN * (v + SHIFT)

func _fruitlet(phi: float, theta: float) -> float:
	var s := theta * FRUITLETS_AROUND / TAU
	var t := HALF_LENGTH * cos(phi) / FRUITLET_HEIGHT
	# Two spirals crossing make diamonds: a cell in (p, q) is a diamond in (s, t).
	var p := s + t
	var q := s - t
	var fp := p - floorf(p)
	var fq := q - floorf(q)
	return maxf(absf(fp - 0.5), absf(fq - 0.5)) * 2.0

func _relief(phi: float, theta: float) -> float:
	var e := _fruitlet(phi, theta)
	return FRUITLET_BUMP * (0.78 * (1.0 - smoothstep(0.15, 1.0, e))
			- 0.16 * (1.0 - smoothstep(0.0, 0.24, e)))

func _bake_normals(size: Vector2i) -> Texture2D:
	var path := "res://fruit/skins/pineapple_normal.png"
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var du := TAU / size.x
	var dv := PI / size.y
	for y in size.y:
		var phi := (y + 0.5) * dv
		var fade := smoothstep(0.0, 0.55, sin(phi))
		var width := 2.0 * du * HALF_WIDTH * pow(sin(phi), 0.75)
		var length := _body_point(phi + dv, 0).distance_to(_body_point(phi - dv, 0))
		for x in size.x:
			var theta := (x + 0.5) * du
			var dx := _relief(phi, theta + du) - _relief(phi, theta - du)
			var dy := _relief(phi + dv, theta) - _relief(phi - dv, theta)
			# Green points up in tangent space, opposite increasing image rows.
			var n := Vector3(-dx * fade / width, dy * fade / length, 1.0).normalized()
			image.set_pixel(x, y, Color(0.5 + n.x * 0.5, 0.5 + n.y * 0.5, 0.5 + n.z * 0.5))
	if image.save_png(path) != OK:
		push_error("Could not bake " + path)
		return null
	var texture := ImageTexture.create_from_image(image)
	texture.take_over_path(path)
	return texture

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * pow(maxf(0.0, sin(phi)), 0.75)
	var y := HALF_LENGTH * cos(phi)
	radius += FRUITLET_BUMP * 0.55 * smoothstep(0.0, 0.35, sin(phi))
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var e := _fruitlet(phi, theta)
	var color := GOLD.lerp(BROWN, smoothstep(0.52, 0.91, e))
	color = color.lerp(GREEN_EDGE, smoothstep(0.7, 1.0, e) * (0.3 + 0.4 * smoothstep(0.0, 1.2, PI - phi - 1.2)))
	return color.lerp(EYE, 1.0 - smoothstep(0.1, 0.22, e))

## Godot's front faces are clockwise from outside.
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

func _add_crown(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_y := HALF_LENGTH - 0.02
	for i in LEAVES:
		var t := float(i) / (LEAVES - 1)
		var theta := i * 2.39996           # Golden angle: no two leaves line up.
		var tilt := lerpf(0.12, 1.0, t)
		var length := LEAF_LENGTH * lerpf(1.0, 0.6, t) * (0.9 + 0.1 * sin(i * 1.7))
		var out := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var root := out * lerpf(0.02, 0.09, t) + Vector3(0, top_y, 0)
		var steps := 9
		var rows := []
		for s in steps + 1:
			var u := float(s) / steps
			var a := tilt + 0.35 * u * u
			var dir := Vector3(0, cos(a), 0) + out * sin(a)
			var center := root + dir * length * u * 0.9
			var half := LEAF_WIDTH * pow(1.0 - u, 0.6) * (0.7 + 0.3 * (1.0 - t))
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

func _sticker_point(phi: float, theta: float) -> Vector3:
	return _place(_body_point(phi, theta))
