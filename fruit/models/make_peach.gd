extends SceneTree
## Run headless with -s res://fruit/models/make_peach.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/peach.tres"

const PRINT_ANCHOR := Vector2(1.20, 0.92)
const RINGS := 25
const SEGMENTS := 40
const HALF_HEIGHT := 0.47
const CREASE_DEPTH := 0.105
const CREASE_WIDTH := 0.39
const CHEEK := 0.025
const STEM_ANGLE := 0.3
const STEM_DEPTH := 0.06
const TIP := 0.075
const LEAF_LENGTH := 0.44
const LEAF_WIDTH := 0.115

const GOLD := Color(0.98, 0.72, 0.34)
const GOLD_PALE := Color(0.99, 0.82, 0.50)
const BLUSH := Color(0.88, 0.30, 0.22)
const BLUSH_DEEP := Color(0.68, 0.13, 0.16)
const STEM_COLOR := Color(0.40, 0.28, 0.16)
const LEAF_COLOR := Color(0.105, 0.60, 0.035)

const BLUSH_DIR := Vector3(0.6, 0.35, 0.72)

# One 512x256 atlas. Wrap the body into 16px gutters on either side.
const BODY_RECT := Rect2i(16, 0, 432, 256)
const LEAF_RECT := Rect2i(464, 0, 48, 256)
const STEM_UV := Vector2(488.0 / 512.0, 0.95)

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _leaf_uv := {}

func _init():
	_noise.seed = 3
	_noise.frequency = 1.0
	_detail.seed = 137
	_detail.frequency = 1.0
	_detail.fractal_octaves = 2
	var image := Baker.texture("peach", _body_color, _body_point, PRINT_ANCHOR, 512)
	image.resize(BODY_RECT.size.x, BODY_RECT.size.y, Image.INTERPOLATE_LANCZOS)
	var atlas := Image.create(512, 256, false, Image.FORMAT_RGB8)
	atlas.blit_rect(image, Rect2i(Vector2i.ZERO, BODY_RECT.size), BODY_RECT.position)
	atlas.blit_rect(image, Rect2i(416, 0, 16, 256), Vector2i.ZERO)
	atlas.blit_rect(image, Rect2i(0, 0, 16, 256), Vector2i(448, 0))
	_paint_leaves(atlas)
	var region := Rect2(Vector2(BODY_RECT.position) / Vector2(atlas.get_size()), Vector2(BODY_RECT.size) / Vector2(atlas.get_size()))
	var mesh := Baker.body("peach", atlas, _body_point, RINGS, SEGMENTS, 0.85, null, region)
	if mesh == null:
		quit(1)
		return
	mesh.set_meta(&"body_only_hull", true)
	_add_stem_and_leaves(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

func _from_crease(theta: float) -> float:
	return wrapf(theta, -PI, PI)

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	var d := _from_crease(theta)
	var along := sin(phi)
	radius *= 1.0 - CREASE_DEPTH / 0.5 * exp(-pow(d / (CREASE_WIDTH * 0.5), 2.0)) * along
	# Cheeks: each half bulges at its own center, so the groove sits between them.
	radius *= 1.0 + CHEEK / 0.5 * pow(sin(d), 2.0) * along
	if phi < STEM_ANGLE:
		y -= STEM_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / STEM_ANGLE)
	y -= TIP * exp(-pow((PI - phi) / 0.38, 1.42))
	radius *= 1.0 + 0.012 * sin(3.0 * theta + 2.0 * phi + 1.0) + 0.008 * sin(5.0 * theta - phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var sun := dir.dot(BLUSH_DIR.normalized())
	# Sampled in 3D so the blush's edge has no seam or pattern around the stem.
	var mottle := 0.35 * _noise.get_noise_3dv(dir * 2.5) + 0.12 * _noise.get_noise_3dv(dir * 7.0 + Vector3(9, 0, 0))
	var blush := smoothstep(-0.05, 0.6, sun + mottle)
	var color := GOLD.lerp(BLUSH, blush)
	color = color.lerp(BLUSH_DEEP, smoothstep(0.6, 1.05, sun + mottle * 0.7) * 0.7)
	color = color.lerp(GOLD_PALE, 0.45 * smoothstep(0.0, 1.0, 1.0 - phi / (STEM_ANGLE * 1.6)))

	# Broad pink mottling, then the small red cheek and tinted fuzz.
	var wash := _detail.get_noise_3dv(dir * 3.7)
	var patches := _detail.get_noise_3dv(dir * 12.0) + 0.52 * _detail.get_noise_3dv(dir * 28.0)
	var coverage := smoothstep(-1.08, 0.04, sun + 0.48 * wash + 0.21 * patches)
	var depth := clampf(0.19 + 0.37 * sun + 0.35 * wash + 0.42 * patches, 0.0, 0.94)
	color = color.lerp(Color("ff8699").lerp(Color("db365c"), depth), 0.24 + 0.65 * coverage)
	var distance := dir.distance_to(Vector3(0.83, 0.31, -0.46).normalized()) + 0.065 * patches + 0.08 * wash
	var strength := (1.0 - smoothstep(0.10, 0.59, distance)) * clampf(0.84 + 0.16 * patches, 0.0, 1.0)
	color = color.lerp(Color("cc1937"), strength)
	color = Color.from_hsv(color.h, minf(0.93, color.s * 1.15 + 0.055), minf(1.0, color.v * 1.07))
	var spot := (1.0 - smoothstep(0.04, 0.56, distance + 0.04 * patches)) * clampf(0.88 + 0.21 * patches, 0.0, 1.0)
	color = color.lerp(Color("c70710"), spot)
	var fiber := _detail.get_noise_3dv(dir * Vector3(72, 36, 72))
	var fleck := _detail.get_noise_3dv(dir * 115.0)
	return color.lerp(Color.from_hsv(color.h, color.s * 0.36, 1.0), clampf(0.045 + 0.23 * fiber + 0.16 * fleck, -0.125, 0.295))

func _paint_leaves(atlas: Image):
	var noise := FastNoiseLite.new()
	noise.frequency = 0.12
	var tile := Image.create(128, 512, false, Image.FORMAT_RGB8)
	tile.fill(STEM_COLOR)
	for y in 460:
		var small := y >= 230
		var t := clampf(((y + 0.5) / 512.0 - 0.025 - (0.45 if small else 0.0)) / 0.4, 0, 1)
		for x in 128:
			var u := absf(x - 63.5) / 59.0
			var vein := 1.0 - smoothstep(0.012, 0.066 - 0.03 * t, u)
			# Three pairs of branches on the large leaf, two on the small one.
			var spacing := 0.34 if small else 0.245
			var branch := (t - u * (0.21 + 0.08 * u) + (0.025 if x < 64 else 0.0) - 0.18) / spacing
			var d := absf(branch - clampf(roundf(branch), 0, 1 if small else 2)) * spacing
			var ribs := (1.0 - smoothstep(0.004, 0.029, d)) * (1 - u) * smoothstep(0.03, 0.1, u)
			var c := Color(0.23, 0.69, 0.04) if small else LEAF_COLOR
			c = c.lerp(Color("91ce26"), 1.4 * (0.36 * t + 0.10 * noise.get_noise_2d(x, y)))
			c = c.darkened(1.4 * (0.21 * u + 0.045 * sin(TAU * branch)))
			tile.set_pixel(x, y, c.lerp(Color("d5ea62"), 1.4 * (0.65 * vein + 0.41 * ribs) * (1.0 - t * 0.4)))
	tile.resize(LEAF_RECT.size.x, LEAF_RECT.size.y, Image.INTERPOLATE_LANCZOS)
	atlas.blit_rect(tile, Rect2i(Vector2i.ZERO, LEAF_RECT.size), LEAF_RECT.position)

## Godot's front faces are clockwise from outside.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	for point in [a, b, c]:
		st.set_uv(_leaf_uv.get(point, STEM_UV))
		st.add_vertex(point)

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

func _add_stem_and_leaves(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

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
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)

	for small in [false, true]:
		var theta := 4.48 if small else 2.4
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var steps := 5 if small else 7
		var rows := []
		for s in steps + 1:
			var t := float(s) / steps
			var r := 0.03 + (0.255 if small else LEAF_LENGTH) * t
			var skin := _surface_y(r, theta) + 0.015
			var y := lerpf(hi.y - 0.02, skin, smoothstep(0.0, 0.35, t)) + (0.042 if small else 0.135) * pow(t, 3.0) + (0.038 if small else 0.028) * sin(PI * t)
			var center := dir * r + side * 0.03 * sin(PI * t) + Vector3(0, y, 0)
			var half_width := (0.077 if small else LEAF_WIDTH) * sin(PI * pow(t, 0.7)) * (1.0 - 0.2 * t)
			if s == 0 or s == steps:
				rows.append([center, center, center])
				continue
			rows.append([center - side * half_width + Vector3(0, 0.012, 0), center,
				center + side * half_width + Vector3(0, 0.012, 0)])
		for j in steps + 1:
			var t := float(j) / steps
			var w := sin(PI * pow(t, 0.7)) * (1.0 - 0.2 * t)
			for k in 3:
				var u := 0.5 + 0.46 * (k - 1) * w
				_leaf_uv[rows[j][k]] = Vector2((464 + 48 * u) / 512.0, 0.025 + 0.4 * t + (0.45 if small else 0.0))
		for s in steps:
			var a: Array = rows[s]
			var b: Array = rows[s + 1]
			for edge in [[0, 1], [1, 2]]:
				if s > 0:
					_tri(st, a[edge[0]], b[edge[0]], a[edge[1]], Vector3.UP)
				if s < steps - 1:
					_tri(st, a[edge[1]], b[edge[0]], b[edge[1]], Vector3.UP)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = mesh.surface_get_material(0).albedo_texture
	mat.roughness = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin leaf: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)
