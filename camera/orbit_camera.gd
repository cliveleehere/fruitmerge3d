extends Camera3D

## Point the camera orbits around and looks at. Replaced by the center of the
## PlayField when there is one; the starting angle is measured from this point.
@export var target := Vector3(0, 2, 0)
## How much room to leave around the box: 1 = the box just fits the view.
## Only used when there is a PlayField.
@export_range(0.5, 3.0, 0.01) var fit_margin := 1.1
## How far above the walls to keep in view too, for the fruit waiting on the
## drop line (Cursor.drop_height plus a mid-sized fruit).
## Only used when there is a PlayField.
@export_range(0.0, 3.0, 0.05) var fit_above := 1.0
## Radians of rotation per pixel of mouse movement.
@export var sensitivity := 0.005
## Radians of rotation per pixel two fingers move together on a touch screen.
@export var touch_sensitivity := 0.005
## Pitch limits in degrees (angle above the horizontal).
@export_range(-89.0, 89.0) var min_pitch_deg := 10.0
@export_range(-89.0, 89.0) var max_pitch_deg := 85.0

@export_group("Zoom")
## Closest zoom, as a fraction of the starting distance. The camera never goes
## inside a sphere around the box, whatever this is set to.
@export_range(0.1, 1.0, 0.01) var min_zoom := 0.5
## Furthest zoom as a multiple of the fitted distance, from 9:16 to 16:9.
@export_range(1.0, 5.0, 0.01) var portrait_max_zoom := 1.06
@export_range(1.0, 5.0, 0.01) var square_max_zoom := 1.15
@export_range(1.0, 5.0, 0.01) var max_zoom := 1.25
## How much one wheel notch changes the distance: 0.1 = 10% per notch.
@export_range(0.01, 0.5, 0.01) var zoom_step := 0.1
## How quickly the camera catches up with the zoom; higher is snappier.
@export_range(1.0, 30.0, 0.5) var zoom_smoothing := 12.0
## Automatic framing takes about a second to cover 95% of the adjustment.
@export_range(1.0, 12.0, 0.5) var pile_zoom_smoothing := 4.5

@export_group("Keys")
## How fast the arrow keys orbit and tilt the camera, in degrees per second.
@export_range(10.0, 360.0, 5.0) var key_rotate_speed := 90.0
## How fast + and - zoom, in wheel notches per second.
@export_range(0.5, 20.0, 0.5) var key_zoom_speed := 6.0

var _yaw := 0.0
var _pitch := 0.0
var _distance := 1.0
var _target_distance := 1.0
var _fit_distance := 1.0
var _radius := 0.0
var _min_distance := 0.0
var _max_distance := INF
## Automatic framing is separate from the player's zoom, including on restart.
var _ghost_center := Vector3.ZERO
var _ghost_margin := 0.0
var _pile_height := 0.0
var _manual_pile_height := 0.0
var _target_extra := 0.0
var _eased_extra := 0.0
var _extra_distance := 0.0
## The view the last game ended with. Play again reloads the scene, and the
## player has usually turned and zoomed to a view they like by then; a new
## game carries on from it rather than snapping back to the start.
static var _kept_view := false
static var _kept_yaw := 0.0
static var _kept_pitch := 0.0
static var _kept_zoom := 0.0
## Set by lock_controls().
var _locked := false
## Touch: two fingers dragging turn the camera and pinching zooms (one finger
## aims the drop line: Cursor). Where each finger down on the game (not on the
## UI) is, by touch index.
var _touches := {}

func _ready():
	var offset := global_position - target
	_distance = offset.length()
	_yaw = atan2(offset.x, offset.z)
	_pitch = asin(offset.y / _distance)

	var field := PlayField.find(get_tree())
	if field:
		var tall := field.height + fit_above
		target = field.global_position + Vector3(0, field.floor_y + tall * 0.5, 0)
		# A sphere encloses the cart and drop line from every orbit angle.
		_radius = sqrt(2.0 * field.half_width ** 2 + (tall * 0.5) ** 2)
		get_viewport().size_changed.connect(_update_aspect)
	_fit_distance = _distance
	if _kept_view:
		_yaw = _kept_yaw
		_pitch = _kept_pitch
	var zoom := _kept_zoom if _kept_view else 0.0
	_apply_aspect(zoom, zoom)

func _exit_tree():
	_kept_view = true
	_kept_yaw = _yaw
	_kept_pitch = _pitch
	_kept_zoom = _relative_zoom(_target_distance)

## Keep the fitted view at zero and the two zoom limits at -1 and +1.
func _relative_zoom(distance: float) -> float:
	var span := _max_distance - _fit_distance
	if distance < _fit_distance:
		span = _fit_distance - _min_distance
	return (distance - _fit_distance) / span if span > 0.0 else 0.0

func _distance_for_zoom(zoom: float) -> float:
	var limit := _min_distance if zoom < 0.0 else _max_distance
	return clampf(lerpf(_fit_distance, limit, absf(zoom)), _min_distance, _max_distance)

func _update_aspect():
	_apply_aspect(_relative_zoom(_distance), _relative_zoom(_target_distance))

func _apply_aspect(zoom: float, target_zoom: float):
	var limit := max_zoom
	if _radius > 0.0:
		var size := get_viewport().get_visible_rect().size
		var portrait := size.x < size.y
		keep_aspect = KEEP_WIDTH if portrait else KEEP_HEIGHT
		var aspect := maxf(size.x, size.y) / maxf(1.0, minf(size.x, size.y))
		var blend := smoothstep(1.0, 16.0 / 9.0, aspect)
		fov = lerpf(67.5, 60.0 if portrait else 75.0, blend)
		limit = lerpf(square_max_zoom, portrait_max_zoom if portrait else max_zoom, blend)
		_fit_distance = _radius / sin(deg_to_rad(fov) * 0.5) * fit_margin
	_min_distance = maxf(_fit_distance * min_zoom, _radius + near)
	_max_distance = maxf(_fit_distance * limit, _min_distance)
	_distance = _distance_for_zoom(zoom)
	_target_distance = _distance_for_zoom(target_zoom)
	_update_transform()

func _unhandled_input(event: InputEvent):
	if _locked:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		return
	if event is InputEventScreenDrag:
		if _touches.has(event.index):
			_on_touch_drag(event)
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_yaw -= event.relative.x * sensitivity
		_pitch += event.relative.y * sensitivity
		_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_update_transform()
	elif event is InputEventMouseButton and event.pressed:
		# Some mice and touchpads report a fractional factor per event.
		var notches: float = event.factor if event.factor > 0.0 else 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-notches)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(notches)

## The two fingers' midpoint moving turns the camera like a right-drag; the
## change in the gap between them zooms. Further fingers are ignored.
func _on_touch_drag(event: InputEventScreenDrag):
	var fingers := _touches.keys()
	if _touches.size() < 2 or event.index not in fingers.slice(0, 2):
		_touches[event.index] = event.position
		return
	var a: Vector2 = _touches[fingers[0]]
	var b: Vector2 = _touches[fingers[1]]
	var mid_before := (a + b) * 0.5
	var gap_before := a.distance_to(b)
	_touches[event.index] = event.position
	a = _touches[fingers[0]]
	b = _touches[fingers[1]]
	var moved := (a + b) * 0.5 - mid_before
	_yaw -= moved.x * touch_sensitivity
	_pitch = clampf(_pitch + moved.y * touch_sensitivity,
		deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	var gap := a.distance_to(b)
	if gap_before > 1.0 and gap > 1.0 and not is_equal_approx(gap, gap_before):
		_take_manual_zoom()
		# Fingers apart zooms in, as on a photo; straight to the new distance,
		# so it stays under the fingers.
		_target_distance = clampf(_distance * gap_before / gap, _min_distance, _max_distance)
		_distance = _target_distance
	_update_transform()

func _notification(what: int):
	# Fingers lifted while the game was paused (the help screen) were never
	# seen lifting.
	if what == NOTIFICATION_UNPAUSED:
		_touches.clear()

## Holds the view where it is, for good: no more turning or zooming. The
## game-over screen sits over the game, and a drag or a wheel turned while
## reading it shouldn't move the view behind.
func lock_controls():
	_locked = true
	_target_distance = _distance

func _zoom(notches: float):
	_take_manual_zoom()
	# A direction change cancels any remaining wheel or key travel.
	if (_target_distance - _distance) * notches < 0.0:
		_target_distance = _distance
	_target_distance = clampf(_target_distance * pow(1.0 + zoom_step, notches),
		_min_distance, _max_distance)

## Start a deliberate zoom from the view the player actually sees.
func _take_manual_zoom():
	# Repeated samples of the same pile must not restart the interrupted zoom.
	_manual_pile_height = _pile_height
	if _extra_distance > 0.0 or _target_extra > 0.0:
		_distance = minf(_max_distance, _distance + _extra_distance)
		_target_distance = _distance
		_extra_distance = 0.0
		_eased_extra = 0.0
		_target_extra = 0.0

func frame_drop(lift: float, center: Vector3, radius: float):
	_pile_height = lift
	_ghost_center = center
	# Allow the outer edge to clip while keeping most of the ghost on screen.
	_ghost_margin = radius * 0.55
	_fit_pile()

func _fit_pile():
	if _manual_pile_height > 0.0 and _pile_height > 0.0 and _pile_height <= _manual_pile_height + 0.005:
		return
	_manual_pile_height = 0.0
	if _pile_height == 0.0 or _radius == 0.0:
		return
	# Measure the distance required by the ghost at this aim and orbit angle.
	# The projection diagonal converts camera-space offsets to screen extents.
	var projection := get_camera_projection()
	var offset := global_basis.transposed() * (_ghost_center - target)
	# On phones the queue and score occupy the top of the portrait view.
	var vertical := projection.y.y
	var upper := vertical / 0.68 if keep_aspect == KEEP_WIDTH else vertical
	var side := absf(offset.x) * projection.x.x + offset.z
	var top := offset.y * upper + offset.z
	side += _ghost_margin * sqrt(1.0 + projection.x.x ** 2)
	top += _ghost_margin * sqrt(1.0 + upper ** 2)
	# At steep angles a ghost near the front rim can reach the lower edge.
	var bottom := offset.z - offset.y * vertical + _ghost_margin * sqrt(1.0 + vertical ** 2)
	# Keep the orbit center fixed even when the ghost exceeds the zoom limit.
	var fitted := minf(_max_distance, maxf(side, maxf(top, bottom)))
	# Hold the widest requested framing until the player zooms manually.
	_target_extra = maxf(_target_extra, fitted - _target_distance)

func _process(delta: float):
	if _locked:
		return
	_handle_keys(delta)
	if _distance == _target_distance and _extra_distance == _target_extra:
		return
	_distance = _smooth(_distance, _target_distance, 1.0 - exp(-zoom_smoothing * delta))
	var weight := 1.0 - exp(-pile_zoom_smoothing * delta)
	_eased_extra = _smooth(_eased_extra, _target_extra, weight)
	_extra_distance = _smooth(_extra_distance, _eased_extra, weight)
	_update_transform()

func _smooth(value: float, goal: float, weight: float) -> float:
	var next := lerpf(value, goal, weight)
	return goal if absf(next - goal) < 0.0005 else next

func _handle_keys(delta: float):
	var turn := Input.get_axis(&"camera_rotate_left", &"camera_rotate_right")
	if turn != 0.0:
		# The same way round as dragging the mouse left or right.
		_yaw -= turn * deg_to_rad(key_rotate_speed) * delta
		_update_transform()
	var tilt := Input.get_axis(&"camera_rotate_down", &"camera_rotate_up")
	if tilt != 0.0:
		# Up raises the camera towards looking straight down, like dragging the
		# mouse down.
		_pitch = clampf(_pitch + tilt * deg_to_rad(key_rotate_speed) * delta,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_update_transform()
	var zoom := Input.get_axis(&"camera_zoom_in", &"camera_zoom_out")
	if zoom != 0.0:
		_zoom(zoom * key_zoom_speed * delta)

func _update_transform():
	var distance := minf(_max_distance, _distance + _extra_distance)
	var offset := Vector3(
		cos(_pitch) * sin(_yaw),
		sin(_pitch),
		cos(_pitch) * cos(_yaw)) * distance
	global_position = target + offset
	look_at(target)
	if _pile_height > 0.0:
		_fit_pile()
