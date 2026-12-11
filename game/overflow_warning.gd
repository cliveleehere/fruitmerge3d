extends Node3D
## Warns while the overflow countdown runs: a red rim around the top of the
## box's walls (the line fruit must not stay above) that pulses, faster as the
## countdown runs out. Hidden when no fruit is above the walls, and once the
## game is over (the game-over screen takes over).

@export var detector: OverflowDetector
@export var color := Color(1.0, 0.2, 0.15)
## Thickness of the rim's bars, in world units.
@export_range(0.005, 0.2, 0.005) var thickness := 0.03
## Pulses per second at the start and at the end of the countdown.
@export var pulse_rate_start := 2.0
@export var pulse_rate_end := 8.0

var _field: PlayField
var _material: StandardMaterial3D
## Where the pulse is, in pulses (kept, rather than time * rate, so speeding
## up doesn't make it jump).
var _phase := 0.0

func _ready():
	_field = PlayField.find(get_tree())
	if _field == null or detector == null:
		push_warning("OverflowWarning: needs a PlayField in the scene and a detector.")
		set_process(false)
		return
	# Bars are placed relative to the box.
	top_level = true
	global_position = _field.global_position
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.no_depth_test = true  # Seen even behind fruit piled over the top.
	_build_rim()
	visible = false

## Four bars along the top edges of the walls.
func _build_rim():
	var w := _field.half_width
	var top := _field.floor_y + _field.height
	var length := 2.0 * w + thickness  # Overlap at the corners.
	for side in [-1.0, 1.0]:
		_add_bar(Vector3(length, thickness, thickness), Vector3(0, top, side * w))
		_add_bar(Vector3(thickness, thickness, length), Vector3(side * w, top, 0))

func _add_bar(size: Vector3, at: Vector3):
	var box := BoxMesh.new()
	box.size = size
	box.material = _material
	var bar := MeshInstance3D.new()
	bar.mesh = box
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position = at
	add_child(bar)

func _process(delta):
	var danger := detector.danger()
	visible = danger > 0.0 and not detector.has_overflowed()
	if not visible:
		_phase = 0.0
		return
	_phase += delta * lerpf(pulse_rate_start, pulse_rate_end, danger)
	# Pulses between faint and full, starting full the moment the countdown starts.
	var pulse := 0.5 + 0.5 * cos(_phase * TAU)
	var c := color
	c.a = lerpf(0.3, 1.0, pulse)
	_material.albedo_color = c
