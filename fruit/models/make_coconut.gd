extends SceneTree
## Generates fruit/models/coconut.tres: a husked coconut, 1 unit tall and a
## little narrower, centered on the origin, its three eyes at the top (+y).
## Three soft ridges run from end to end; fibres streak the brown shell
## lengthways, and a rough bump map and a soft rim glow make it look hairy.
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_coconut.gd

const OUT := "res://fruit/models/coconut.tres"

const RINGS := 56
const SEGMENTS := 96          # Fine enough around to show thin fibres.
const HALF_WIDTH := 0.46
const HALF_HEIGHT := 0.5
const POINT := 0.06           # The eye end comes to a blunt point.
const RIDGES := 3
const RIDGE_HEIGHT := 0.025
const EYE_ANGLE := 0.2        # Angle from the top where the eyes sit.
const EYE_RADIUS := 0.045

const BROWN := Color(0.40, 0.25, 0.13)
const BROWN_DARK := Color(0.24, 0.14, 0.07)
const FIBRE := Color(0.62, 0.46, 0.30)
const EYE_COLOR := Color(0.08, 0.05, 0.03)
const EYE_RIM := Color(0.20, 0.12, 0.06)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 9
	_noise.frequency = 1.0
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_eyes(mesh)
	print("saved %s: %s" % [OUT, error_string(ResourceSaver.save(mesh, OUT))])
	quit()

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	# Blunt point at the eye end: narrower near the top.
	radius *= 1.0 - POINT * smoothstep(PI * 0.5, 0.0, phi)
	# Three soft ridges from end to end, sharper at their crests.
	var ridge := pow(0.5 + 0.5 * cos(RIDGES * theta), 3.0)
	radius *= 1.0 + RIDGE_HEIGHT / HALF_WIDTH * (ridge - 0.3)
	# Lumpy: coconuts are far from perfect.
	radius *= 1.0 + 0.02 * _noise.get_noise_3d(cos(theta) * 1.5, sin(theta) * 1.5, phi * 1.2)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	# Fibres: noise stretched along the length, fine around.
	var around := Vector3(cos(theta) * 28.0, sin(theta) * 28.0, phi * 1.5)
	var fibre := _noise.get_noise_3dv(around)
	var patch := _noise.get_noise_3d(cos(theta) * 2.0 + 30.0, sin(theta) * 2.0, phi * 2.0)
	var color := BROWN.lerp(BROWN_DARK, smoothstep(-0.3, 0.5, patch) * 0.7)
	color = color.lerp(FIBRE, smoothstep(0.1, 0.55, fibre) * 0.75)
	return color.lerp(BROWN_DARK, smoothstep(-0.2, -0.6, fibre) * 0.5)

## Adds a triangle facing `outward` (Godot's front faces are clockwise from outside).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _shell_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.frequency = 0.06
	noise.seed = 4
	var bumps := NoiseTexture2D.new()
	bumps.width = 256
	bumps.height = 256
	bumps.seamless = true
	bumps.as_normal_map = true
	bumps.bump_strength = 10.0
	bumps.noise = noise

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95  # Dry and fibrous: no shine.
	mat.normal_enabled = true
	mat.normal_texture = bumps
	mat.normal_scale = 0.8
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 2.0
	mat.rim_enabled = true  # Loose fibres catch the light at the edges.
	mat.rim = 0.4
	mat.rim_tint = 0.7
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
	st.set_material(_shell_material())
	st.commit(mesh)

## Outward surface normal of the body, from neighbouring points.
func _body_normal(phi: float, theta: float) -> Vector3:
	var e := 0.001
	var d_phi := _body_point(phi + e, theta) - _body_point(phi - e, theta)
	var d_theta := _body_point(phi, theta + e) - _body_point(phi, theta - e)
	var n := d_phi.cross(d_theta).normalized()
	var p := _body_point(phi, theta)
	if n.dot(p) < 0.0:
		n = -n
	return n

## The three eyes: dark, slightly sunken spots between the ridges at the top.
func _add_eyes(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	for k in RIDGES:
		# Between two ridges, where the shell is lowest.
		var theta := TAU * (k + 0.5) / RIDGES
		var normal := _body_normal(EYE_ANGLE, theta)
		var center := _body_point(EYE_ANGLE, theta) + normal * 0.002
		# Two directions across the surface, to lay the disc flat on it.
		var u := normal.cross(Vector3.UP).normalized()
		var v := normal.cross(u).normalized()
		var size := EYE_RADIUS * (1.0 if k > 0 else 1.15)  # One eye is a bit bigger.
		var sunk := center  # Lowest point, still just above the shell.
		# Every vertex of the eye uses the shell's normal, so the eye shades
		# evenly with the shell around it instead of catching its own highlights.
		st.set_normal(normal)
		for i in segs:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			# Slightly oval, and raised at the rim so the middle looks sunken.
			var p0 := center + (u * cos(a0) * 1.15 + v * sin(a0)) * size + normal * 0.005
			var p1 := center + (u * cos(a1) * 1.15 + v * sin(a1)) * size + normal * 0.005
			var q0 := center + (u * cos(a0) * 1.15 + v * sin(a0)) * size * 0.55 + normal * 0.002
			var q1 := center + (u * cos(a1) * 1.15 + v * sin(a1)) * size * 0.55 + normal * 0.002
			st.set_color(EYE_RIM)
			_tri(st, p0, p1, q0, normal)
			_tri(st, q0, p1, q1, normal)
			st.set_color(EYE_COLOR)
			_tri(st, q0, q1, sunk, normal)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	st.set_material(mat)
	st.commit(mesh)
