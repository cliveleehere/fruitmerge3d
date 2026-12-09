extends SceneTree
## Generates fruit/models/blueberry.tres: a blueberry mesh 1 unit across,
## centered on the origin (the same size as the default sphere, so Fruit's
## scaling and sphere collision still fit it). Crown points up (+y).
##
## Regenerate after editing:
##   Godot_console.exe --headless --path . -s res://fruit/models/make_blueberry.gd

const OUT := "res://fruit/models/blueberry.tres"

const RINGS := 28          # Divisions from top to bottom.
const SEGMENTS := 40       # Divisions around.
const HALF_HEIGHT := 0.45  # Slightly flattened: 0.9 tall, 1.0 wide.
const CRATER_ANGLE := 0.42 # Angle from the top (radians) where the dimple's rim is.
const CRATER_DEPTH := 0.08
const SEPALS := 5

const SKIN := Color(0.16, 0.20, 0.46)      # Deep blue.
const BLOOM := Color(0.36, 0.42, 0.62)     # Dusty, powdery coating.
const CRATER := Color(0.13, 0.10, 0.22)    # Dark purple inside the dimple.
const SEPAL_COLOR := Color(0.20, 0.14, 0.24)

func _init():
	var mesh := ArrayMesh.new()
	_add_body(mesh)
	_add_crown(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print("saved %s: %s" % [OUT, error_string(err)])
	quit()

## Height of the surface at angle `phi` from the top, before the dimple.
func _profile(phi: float) -> Vector2:
	return Vector2(0.5 * sin(phi), HALF_HEIGHT * cos(phi))

## Point on the body surface at angle `phi` from the top and `theta` around.
func _body_point(phi: float, theta: float) -> Vector3:
	var p := _profile(phi)
	var y := p.y
	if phi < CRATER_ANGLE:
		# Sink the top into a shallow dimple...
		var t := 1.0 - phi / CRATER_ANGLE
		y -= CRATER_DEPTH * smoothstep(0.0, 1.0, t)
	# ...with a slightly raised lip around it.
	y += 0.02 * exp(-pow((phi - CRATER_ANGLE) / 0.08, 2.0))
	# Small, smooth unevenness so it doesn't look machine-made.
	var wobble := 1.0 + 0.015 * sin(3.0 * theta + 2.0 * phi) + 0.01 * sin(5.0 * theta - phi)
	return Vector3(p.x * wobble * cos(theta), y, p.x * wobble * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var color := SKIN.lerp(BLOOM, 0.35 + 0.25 * sin(7.0 * theta + 4.0 * phi) * sin(phi))
	if phi < CRATER_ANGLE:
		color = CRATER.lerp(color, smoothstep(0.45, 1.0, phi / CRATER_ANGLE))
	return color

func _add_body(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# One vertex per pole and one ring per latitude, with no duplicated seam
	# column, so the smoothed normals have no visible seam or pinched poles.
	st.set_color(_body_color(0.0, 0.0))
	st.add_vertex(_body_point(0.0, 0.0))  # Top pole: index 0.
	for j in range(1, RINGS):
		var phi := PI * j / RINGS
		for i in SEGMENTS:
			var theta := TAU * i / SEGMENTS
			st.set_color(_body_color(phi, theta))
			st.add_vertex(_body_point(phi, theta))
	var bottom := 1 + (RINGS - 1) * SEGMENTS
	st.set_color(_body_color(PI, 0.0))
	st.add_vertex(_body_point(PI, 0.0))  # Bottom pole.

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
	mat.roughness = 0.5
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
	var half_width := 0.55  # Radians each side of a sepal's center: neighbours nearly touch.
	for k in SEPALS:
		var theta := TAU * k / SEPALS + 0.3
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var base_l := Vector3(rim_r * cos(theta - half_width), rim_y, rim_r * sin(theta - half_width))
		var base_r := Vector3(rim_r * cos(theta + half_width), rim_y, rim_r * sin(theta + half_width))
		# Raised midrib, and a tip that points up and slightly out, like a crown.
		var mid := dir * rim_r * 1.02 + Vector3(0, rim_y + 0.015, 0)
		var tip := dir * rim_r * 1.1 + side * 0.01 + Vector3(0, rim_y + 0.1, 0)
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
