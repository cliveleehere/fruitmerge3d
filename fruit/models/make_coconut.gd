extends SceneTree
## Run headless with -s res://fruit/models/make_coconut.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/coconut.tres"

const PRINT_ANCHOR := Vector2(1.10, 1.82)
const RINGS := 28
const SEGMENTS := 30
const HALF_WIDTH := 0.46
const HALF_HEIGHT := 0.5
const POINT := 0.06
const RIDGES := 3
const RIDGE_HEIGHT := 0.025
const EYE_ANGLE := 0.31
const EYE_RADIUS := 0.077

const BROWN := Color(0.40, 0.25, 0.13)
const BROWN_DARK := Color(0.24, 0.14, 0.07)
const FIBRE := Color(0.78, 0.57, 0.33)
const EYE_COLOR := Color(0.08, 0.05, 0.03)
const EYE_RIM := Color(0.20, 0.12, 0.06)

var _noise := FastNoiseLite.new()

func _init():
	_noise.seed = 9
	_noise.frequency = 1.0
	var image := Baker.texture("coconut", _body_color, _body_point, PRINT_ANCHOR, 512)
	var mesh := Baker.body("coconut", image, _body_point, RINGS, SEGMENTS, 0.95)
	if mesh == null:
		quit(1)
		return
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := HALF_WIDTH * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	radius *= 1.0 - POINT * smoothstep(PI * 0.5, 0.0, phi)
	var ridge := pow(0.5 + 0.5 * cos(RIDGES * theta), 3.0)
	radius *= 1.0 + RIDGE_HEIGHT / HALF_WIDTH * (ridge - 0.3)
	# Lumpy: coconuts are far from perfect.
	radius *= 1.0 + 0.02 * _noise.get_noise_3d(cos(theta) * 1.5, sin(theta) * 1.5, phi * 1.2)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	if phi < EYE_ANGLE + 0.25:
		var p := _body_point(phi, theta)
		for k in RIDGES:
			var eye := _body_point(EYE_ANGLE, TAU * (k + 0.5) / RIDGES)
			var d := p.distance_to(eye) / (EYE_RADIUS * (1.15 if k == 0 else 1.0))
			if d < 1.0:
				return EYE_COLOR.lerp(EYE_RIM, smoothstep(0.45, 0.65, d))
	var around := Vector3(cos(theta) * 28.0, sin(theta) * 28.0, phi * 1.5)
	var grain := _noise.get_noise_3d(cos(theta) * 4.5, sin(theta) * 4.5, phi * 0.65)
	var fibre := 0.72 * grain + 0.28 * _noise.get_noise_3dv(around)
	var patch := _noise.get_noise_3d(cos(theta) * 2.0 + 30.0, sin(theta) * 2.0, phi * 2.0)
	var color := BROWN.lerp(BROWN_DARK, smoothstep(-0.3, 0.5, patch) * 0.7)
	color = color.lerp(FIBRE, smoothstep(0.02, 0.4, fibre) * 0.92 * sin(phi))
	return color.lerp(BROWN_DARK, smoothstep(-0.2, -0.6, fibre) * 0.5)
