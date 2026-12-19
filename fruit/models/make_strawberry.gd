extends SceneTree
## Run headless with -s res://fruit/models/make_strawberry.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/strawberry.tres"

const RINGS := 24
const SEGMENTS := 30
const SEPALS := 7
const LEAF_LENGTH := 0.395
const LEAF_WIDTH := 0.084
const STEM_HEIGHT := 0.132
const STEM_RADIUS := 0.025
const RED := Color(0.95, 0.065, 0.085)
const RED_TIP := Color(0.78, 0.025, 0.055)
const RED_SHOULDER := Color(1.0, 0.47, 0.21)
const SEED_COLOR := Color(1.0, 0.81, 0.27)
const LEAF_COLOR := Color(0.26, 0.55, 0.055)
const STEM_COLOR := Color(0.30, 0.48, 0.16)

var seed_angles: Array[Vector2] = []

func _init():
	_place_seeds()
	var image := _bake_seeds()
	var mesh := Baker.body("strawberry", image, _body_point, RINGS, SEGMENTS, 0.415)
	if mesh == null:
		quit(1)
		return
	_add_calyx(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

func _profile(phi: float) -> Vector2:
	var t := phi / PI
	if t < 0.39:
		return Vector2(0, 0.397).bezier_interpolate(Vector2(0.21, 0.505), Vector2(0.46, 0.447), Vector2(0.46, 0.19), t / 0.39)
	return Vector2(0.46, 0.19).bezier_interpolate(Vector2(0.46, -0.085), Vector2(0.17, -0.548), Vector2(0.0, -0.548), (t - 0.39) / 0.61)

func _body_point(phi: float, theta: float) -> Vector3:
	var p := _profile(phi)
	var radius := p.x * (1.0 + 0.03 * sin(3.0 * theta + phi) + 0.012 * sin(5.0 * theta - phi))
	var lean := 0.054 * smoothstep(1.0, PI, phi)
	var y := p.y + 0.05 * p.x * sin(2.0 * theta + 0.7) * smoothstep(1.9, 0.55, phi)
	return Vector3(radius * cos(theta) + lean, y, 0.91 * radius * sin(theta))

func _place_seeds():
	var rng := RandomNumberGenerator.new()
	rng.seed = 755
	var row := 0
	var phi := 0.74
	while phi < 3.04:
		var count := maxi(4, roundi(TAU * _profile(phi).x / 0.135))
		for i in count:
			var angle := TAU * (i + 0.47 * row + rng.randf_range(-0.11, 0.11)) / count
			var latitude := phi + rng.randf_range(-0.038, 0.038)
			seed_angles.append(Vector2(latitude, angle))
		var last := _profile(phi)
		var arc := 0.0
		while phi < PI and arc < 0.113:
			phi += 0.005
			var p := _profile(phi)
			arc += last.distance_to(p)
			last = p
		row += 1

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
	return RED_SHOULDER.lerp(color, smoothstep(0.0, 0.31, t))

## Godot's front faces are clockwise from outside.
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

func _top_y(r: float, theta: float) -> float:
	var lo := 0.0
	var hi := PI * 0.39
	for i in 12:
		var mid := (lo + hi) * 0.5
		var p := _body_point(mid, theta)
		if Vector2(p.x, p.z).length() < r:
			lo = mid
		else:
			hi = mid
	return _body_point(lo, theta).y

func _add_calyx(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(LEAF_COLOR)
	var steps := 7
	for k in SEPALS:
		var theta := TAU * k / SEPALS + 0.2 * sin(k * 2.3)
		var length := LEAF_LENGTH * (0.8 + 0.18 * sin(k * 1.7))
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var rows := []
		for s in steps + 1:
			var t := float(s) / steps
			var r := 0.012 + length * t
			var y := _top_y(r, theta) + 0.014 + 0.036 * sin(PI * t) + (0.05 + 0.05 * cos(4.0 * k)) * pow(t, 4.0)
			var center := dir * r + Vector3(0, y, 0) + side * 0.03 * sin(k) * t * t
			var half_width := LEAF_WIDTH * sin(PI * pow(t, 0.65)) * (1.0 - 0.15 * t) * (1.0 + 0.12 * sin(t * 10 * PI))
			# Raised midrib, so the leaf has a crease rather than being flat.
			rows.append([center - side * half_width, center + Vector3(0, 0.017 * sin(PI * t), 0), center + side * half_width])
		for s in steps:
			st.set_color(LEAF_COLOR.lightened(0.13 * s / steps).darkened(0.17 * (0.5 + 0.5 * cos(k))))
			var a: Array = rows[s]
			var b: Array = rows[s + 1]
			for edge in [[0, 1], [1, 2]]:
				_tri(st, a[edge[0]], b[edge[0]], a[edge[1]], Vector3.UP)
				_tri(st, a[edge[1]], b[edge[0]], b[edge[1]], Vector3.UP)
	st.set_color(STEM_COLOR)
	var base_y := _top_y(0.0, 0.0)
	var segs := 8
	var lean := Vector3(0.078, 0, 0.014)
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
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)
	st.generate_normals()
	st.set_material(_material(0.7, true))  # Thin leaves: visible from both sides.
	st.commit(mesh)

func _bake_seeds() -> Image:
	var img := Image.create(512,512,false,Image.FORMAT_RGB8)
	for y in 512:
		var phi := PI*(y+0.5)/512
		for x in 512:
			var theta := TAU*(x+0.5)/512
			var color := _body_color(phi).lightened(0.028*(1+sin(7*theta+5*phi)))
			img.set_pixel(x,y,color)
	for a in seed_angles:
		var p := _body_point(a.x,a.y)
		var n := _body_normal(a.x,a.y)
		var down := (_body_point(a.x+.001,a.y)-p).normalized().rotated(n,.23*sin(a.y*3+a.x*6))
		var side := n.cross(down)
		var cx := roundi(512*a.y/TAU)
		var cy := roundi(512*a.x/PI)
		var w := mini(255,ceili(7.0/maxf(.02,_profile(a.x).x)))
		for y in range(maxi(0,cy-36),mini(512,cy+37)):
			for x in range(cx-w,cx+w+1):
				var delta := _body_point(PI*(y+.5)/512,TAU*(x+.5)/512)-p
				if delta.length_squared()>.005: continue
				var u := delta.dot(side)
				var v := delta.dot(down)
				var r := Vector2(u/(.0135*(1+.22*clampf(v/.023,-1,1))),v/.024).length()
				var pit := exp(-(u*u+.61*v*v)/.00087)
				var c := img.get_pixel(posmod(x,512),y).darkened(.27*pit)
				c = c.lightened(.12*pit*smoothstep(.01,.035,v))
				var seed := SEED_COLOR.darkened(.12*r*r).lightened(.32*exp(-pow((u+.003)/.006,2)-pow((v+.009)/.011,2)))
				img.set_pixel(posmod(x,512),y,c.lerp(seed,1-smoothstep(.92,1.08,r)))
	img.resize(256,256,Image.INTERPOLATE_LANCZOS)
	return img
