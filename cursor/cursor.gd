extends Node3D

signal upcoming_changed(fruits: Array, advanced: bool)
signal fruit_dropped(count: int)

const FRUIT_SCENE := preload("res://fruit/Fruit.tscn")
const GHOST_SPIN_SPEED := TAU / 12.0
## Extra room between the line's fruit and the walls: the rim's round top dips a
## little inside the wall's top edge, and the physics reports a contact slightly
## before the shapes meet, so a fruit only just inside still grazed the rim.
const RIM_CLEARANCE := 0.03
const HIGH_PILE_WIDTH_FACTOR := 0.5
const REACH_GRACE := 0.25
const REACH_TRANSITION := 0.18
## Same size as Fruit.tscn's sphere.
var _ghost_sphere: SphereMesh

var _picker := FruitPicker.new()
## Opacity from the moment the fruit leaves the queue until it drops.
@export_range(0.0, 1.0) var ghost_alpha := 0.8
## Minimum seconds between two drops. Clicks during the cooldown are ignored,
## and the ghost is dimmed until the next drop is allowed.
@export_range(0.0, 5.0, 0.05) var spawn_cooldown := 0.5
## Gap above the rim or the top of a settled pile, whichever is higher.
@export_range(0.0, 1.0, 0.01) var drop_height := 0.25
## Two easing stages reach about 95% of a height change in 0.45 seconds.
@export_range(1.0, 30.0, 0.5) var height_smoothing := 10.0
## How fast the WASD keys move the line across the floor, in world units per
## second.
@export_range(0.1, 5.0, 0.05) var key_move_speed := 2.0
## How many fruits are queued after the one on the line.
@export_range(1, 5) var upcoming_count := 3
enum ShadowShape { ROUND, LEMON, PEACH, DRAGONFRUIT }
const SHADOW_SHAPES := {
	"lemon": ShadowShape.LEMON,
	"peach": ShadowShape.PEACH,
	"dragonfruit": ShadowShape.DRAGONFRUIT,
}

@onready var camera: Camera3D = get_viewport().get_camera_3d()
@onready var _line: MeshInstance3D = $MeshInstance3D
@onready var _dashes := _line.get_active_material(0) as ShaderMaterial
var _dash_time := 0.0

## Chosen in advance so the line can be kept far enough from the walls for
## this fruit to fit exactly under it.
var next_fruit: FruitData

var upcoming: Array[FruitData] = []

var _field: PlayField

class HighFruit:
	var center: Vector2
	var radius: float
	var hold := 0.0
	var strength := 0.0

var _high_fruits: Dictionary[int, HighFruit] = {}
var _fruit_radii: Dictionary[FruitData, float] = {}
var _edge_target := Vector3.ZERO
var _aiming_at_edge := false

var _support: Fruit
var _support_pose: Transform3D
var _framed_fruit: FruitData
var _framed_position := Vector3.ZERO
var _ghost_radius := 0.0
var _lift := 0.0
var _eased_lift := 0.0
var _target_lift := 0.0

## Shows the fruit's own model and colours, so fruits are easy to tell apart.
var _ghost: MeshInstance3D
var _ghost_rest_position := Vector3.ZERO
var _preview_pose := Basis.IDENTITY
var _preview_yaw := 0.0
var _preview_elapsed := 0.0
const PREVIEW_SETTLE_TIME := 0.5
var _ghost_current: Array = []
var _ghost_sphere_material: StandardMaterial3D

var _shadow: MeshInstance3D
var _shadow_volume: Mesh
var _shadow_material: ShaderMaterial

var _falling := {}

var _cooldown_left := 0.0

## Set when the mouse moves. The line jumps to the mouse only then, so it
## stays where the keys put it while the mouse is still.
var _mouse_moved := false

## Touch: a finger aims the line and lifting it drops, so the player can see
## where the fruit will go first (a tap still drops where it lands). A second
## finger means a camera gesture (OrbitCamera), so it cancels the drop.
## Fingers down on the game (not on the UI), by touch index.
var _touches := {}
var _aim_touch := -1
## When a finger last touched or lifted, to ignore the mouse events browsers
## make from it.
var _last_touch_msec := -TOUCH_MOUSE_GUARD_MSEC
## Browsers send their own mouse events for a finger (device 32, not Godot's
## emulation id), some just after it lifts; aimed at the floor like the
## mouse, they pinned the line to the back wall.
const TOUCH_MOUSE_GUARD_MSEC := 700

var drop_count := 0

func _ready():
	_field = PlayField.find(get_tree())
	if _field == null:
		push_error("Cursor: no PlayField in the scene.")
		set_process(false)
		set_process_unhandled_input(false)
		return
	_create_shadow()
	_fit_line_to_field()
	_create_ghost()
	_advance_queue(false)

func _top_y() -> float:
	return _field.height + drop_height + _lift

func _settled(fruit: Fruit) -> bool:
	return not fruit.merging and not fruit.is_queued_for_deletion() and (
		fruit.sleeping or fruit.freeze or (fruit.landed
		and fruit.linear_velocity.length() <= 0.025 and fruit.angular_velocity.length() <= 0.1))

## Keep the same height across the curved surface of one stationary fruit.
func _track_support(fruit: Fruit, rim: float):
	var pose := fruit.global_transform if fruit else Transform3D.IDENTITY
	if _framed_fruit == next_fruit and _support == fruit and _support_pose == pose:
		if fruit and fruit.global_position.y > rim and global_position != _framed_position:
			_frame_drop(true)
		return
	_support = fruit
	_support_pose = pose
	_framed_fruit = next_fruit
	_target_lift = maxf(0.0, fruit.world_top_y() - rim) if fruit else 0.0
	_frame_drop(fruit != null and fruit.global_position.y > rim)

func _frame_drop(center_above_rim: bool):
	if camera and camera.has_method("frame_drop") and next_fruit:
		_framed_position = global_position
		var center := to_global(_ghost_rest_position) + Vector3.UP * (_target_lift - _lift)
		camera.frame_drop(_target_lift if center_above_rim else 0.0, center, _ghost_radius)

func _update_lift(delta: float, releasing: bool):
	if _lift == _target_lift and _eased_lift == _target_lift:
		return
	var previous := _lift
	var weight := 1.0 - exp(-height_smoothing * delta)
	_eased_lift = lerpf(_eased_lift, _target_lift, weight)
	_lift = lerpf(_lift, _eased_lift, weight)
	var settled := absf(_lift - _target_lift) < 0.001 and absf(_eased_lift - _target_lift) < 0.001
	if settled or (releasing and _lift < _target_lift):
		_lift = _target_lift
		_eased_lift = _target_lift
	_ghost_rest_position.y += _lift - previous
	_ghost.position.y += _lift - previous

func _fit_line_to_field():
	global_position.y = _field.world_floor_y()
	_update_line_length()

func _update_line_length(delta := 0.0, releasing := false):
	var bottom := global_position
	var rim := bottom.y + _field.height
	# Start above the pile even when the cursor is still at its lowest point.
	var query := PhysicsRayQueryParameters3D.create(bottom + Vector3.UP * (_field.height + 8.0), bottom)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	var end: Vector3 = hit.position if hit else bottom
	var support := hit.get("collider") as Fruit if end.y > rim else null
	# A falling fruit still stops the dashed line. Look past it for the pile.
	var excluded: Array[RID] = []
	while support and not _settled(support):
		excluded.append(support.get_rid())
		query.exclude = excluded
		hit = space.intersect_ray(query)
		support = hit.collider as Fruit if hit and hit.position.y > rim else null
	_track_support(support, rim)
	# A quick tap can release before the cursor has finished rising.
	_update_lift(delta, releasing)
	var top := bottom + Vector3.UP * _top_y()
	var length := top.y - end.y
	var visible_now := length > 0.001
	_line.visible = visible_now
	# Its dashes are spaced in world units, so stretching doesn't distort them.
	_line.scale.y = maxf(length, 0.001)
	_line.position.y = _top_y() - length * 0.5

	# Shown while a dropped fruit is still falling too, so it keeps following
	# the line as the player lines up the next drop.
	_shadow.visible = visible_now and next_fruit != null
	if _shadow.visible:
		_place_shadow(_shadow, global_position, next_fruit, _ghost.global_basis, top.y)

func _shadow_heading(data: FruitData, orientation: Basis) -> Vector2:
	var along := -orientation.y if data.drop_upright else orientation.x
	var axis := Vector2(along.x, along.z)
	return Vector2.RIGHT if axis.is_zero_approx() else axis.normalized()

func _place_shadow(shadow: MeshInstance3D, at: Vector3, data: FruitData, orientation: Basis, top_y: float):
	var radius := Fruit.drop_half_width_for(data)
	var shape: int = SHADOW_SHAPES.get(data.fruit_name, ShadowShape.ROUND)
	var axis := Vector2.RIGHT
	if shape != ShadowShape.ROUND:
		axis = _shadow_heading(data, orientation)
	var bottom_y := _field.world_floor_y() - 0.05
	# Pad the cylinder a little so it always encloses the whole footprint.
	var pad := 0.02
	shadow.global_transform = Transform3D(
		Basis.from_scale(Vector3(radius * 2.0 + pad, top_y - bottom_y + pad, radius * 2.0 + pad)),
		Vector3(at.x, (top_y + bottom_y) * 0.5, at.z))
	var material: ShaderMaterial = shadow.material_override
	material.set_shader_parameter("center_xz", Vector2(at.x, at.z))
	material.set_shader_parameter("scale", radius if shape == ShadowShape.ROUND else Fruit.diameter_for(data))
	material.set_shader_parameter("heading", axis)
	material.set_shader_parameter("shape", shape)
	material.set_shader_parameter("top_y", top_y)
	material.set_shader_parameter("bottom_y", bottom_y)

static func shadow_volume() -> CylinderMesh:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 32
	cylinder.rings = 1
	return cylinder

func _create_shadow():
	if OS.has_feature("web"):
		_shadow_volume = get_meta(&"shadow_volume")
		_shadow_material = get_meta(&"shadow_material")
	else:
		_shadow_volume = shadow_volume()
		_shadow_material = ShaderMaterial.new()
		_shadow_material.shader = load("res://cursor/drop_shadow.gdshader")
	_shadow_material.set_shader_parameter("profiles", preload("res://cursor/shadow_profiles.tres"))
	_shadow = _new_shadow()
	_shadow.name = "DropShadow"

func _new_shadow() -> MeshInstance3D:
	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_volume
	shadow.material_override = _shadow_material.duplicate() if _shadow else _shadow_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.top_level = true
	shadow.visible = false
	add_child(shadow)
	return shadow

## Each shadow ends just below its fruit, so the fruit itself isn't darkened.
func _update_falling_shadows():
	for fruit: Fruit in _falling:
		var bottom := fruit.global_position.y - Fruit.rest_height_for(fruit.data, fruit.global_basis.orthonormalized())
		var shadow: MeshInstance3D = _falling[fruit]
		_place_shadow(shadow, fruit.global_position, fruit.data, fruit.global_basis, bottom)
		shadow.visible = true

func _end_falling_shadow(fruit: Fruit):
	if not _falling.has(fruit):
		return
	_falling[fruit].queue_free()
	_falling.erase(fruit)

func _create_ghost():
	_ghost = MeshInstance3D.new()
	_ghost.name = "Ghost"
	_ghost.layers = 1 << (Fruit.GHOST_LAYER - 1)
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)

func _advance_queue(advanced: bool):
	next_fruit = upcoming.pop_front() if not upcoming.is_empty() else _picker.pick()
	while upcoming.size() < upcoming_count:
		upcoming.append(_picker.pick())
	_update_ghost()
	if advanced:
		_move_line_to(global_position)
	upcoming_changed.emit(upcoming.duplicate(), advanced)

## Projecting both ends at drop depth keeps the flight path and size consistent as the camera moves.
func place_flying_ghost(start: Vector2, pixels: float, progress: float):
	if progress >= 1.0:
		snap_ghost_to_cursor()
		return
	var diameter := Fruit.diameter_for(next_fruit)
	var target := to_global(_ghost_rest_position)
	var depth := -camera.to_local(target).z
	var origin := camera.project_position(start, depth)
	var edge := camera.project_position(start + Vector2.RIGHT * pixels, depth)
	_ghost.global_position = origin.lerp(target, progress)
	_ghost.scale = Vector3.ONE * lerpf(origin.distance_to(edge), diameter, progress)

func snap_ghost_to_cursor():
	_ghost.position = _ghost_rest_position
	_ghost.scale = Vector3.ONE * Fruit.diameter_for(next_fruit)
	# Aim can change during the flight. Refresh the target at arrival
	# without advancing the height animation twice in this frame.
	if is_processing():
		_framed_fruit = null
		_update_line_length()

func can_spawn() -> bool:
	return next_fruit != null and _cooldown_left <= 0.0

func _update_ghost():
	_ghost.visible = next_fruit != null
	if next_fruit == null:
		return
	# Model and sphere are both 1 unit across, so the same scale applies.
	if next_fruit.mesh:
		_ghost.mesh = next_fruit.mesh
		_ghost.material_override = null
		_ghost_current = Fruit.see_through_materials(next_fruit.mesh)
		for i in _ghost_current.size():
			_ghost.set_surface_override_material(i, _ghost_current[i])
	else:
		if not _ghost_sphere:
			_ghost_sphere = SphereMesh.new()
		_ghost.mesh = _ghost_sphere
		if not _ghost_sphere_material:
			_ghost_sphere_material = StandardMaterial3D.new()
			Fruit.GhostMaterials.make_see_through(_ghost_sphere_material)
		_ghost_sphere_material.albedo_color = next_fruit.color
		_ghost_sphere_material.emission = next_fruit.color
		_ghost.material_override = _ghost_sphere_material
		_ghost_current = [_ghost_sphere_material]
	for material in _ghost_current:
		if material is ShaderMaterial:
			material.set_shader_parameter("opacity", ghost_alpha)
		else:
			material.albedo_color.a = ghost_alpha
	_ghost.rotation = Vector3(0, 0, Fruit.drop_tilt_for(next_fruit))
	_preview_elapsed = PREVIEW_SETTLE_TIME
	_ghost.scale = Vector3.ONE * Fruit.diameter_for(next_fruit)
	_ghost_radius = Fruit.radius_for(next_fruit)
	_ghost_rest_position = Vector3(0, _top_y() + Fruit.rest_height_for(next_fruit, Fruit.drop_basis_for(next_fruit)), 0)
	_ghost.position = _ghost_rest_position

func match_preview(pose: Basis, yaw: float):
	# Keep the same orientation on screen even after the player orbits the cart.
	var preview_camera := Basis.looking_at(-Fruit.PREVIEW_CAMERA_POSITION)
	_preview_pose = camera.global_basis * preview_camera.inverse() * pose
	_preview_yaw = camera.global_rotation.y + yaw
	_preview_elapsed = 0.0
	_ghost.basis = _preview_pose.scaled(Vector3.ONE * Fruit.diameter_for(next_fruit))

func _spin_ghost(delta: float):
	if _preview_elapsed >= PREVIEW_SETTLE_TIME:
		_ghost.rotation.y += GHOST_SPIN_SPEED * delta
		return
	_preview_elapsed += delta
	var target := Basis(Vector3.UP, _preview_yaw) * Fruit.drop_basis_for(next_fruit)
	var pose := _preview_pose.slerp(target, smoothstep(0.0, PREVIEW_SETTLE_TIME, _preview_elapsed))
	pose = pose.rotated(Vector3.UP, GHOST_SPIN_SPEED * _preview_elapsed)
	_ghost.basis = pose.scaled(_ghost.scale)

func _clamp_aim(pos: Vector3, radius: float) -> Vector3:
	pos.y = _field.world_floor_y() + _field.height + radius
	var clamped := _field.clamp_inside(pos, radius)
	clamped.y = global_position.y
	return clamped

func _move_line_to(pos: Vector3):
	var width := Fruit.drop_half_width_for(next_fruit)
	var normal := _clamp_aim(pos, width + RIM_CLEARANCE)
	_aiming_at_edge = normal.x != pos.x or normal.z != pos.z
	_edge_target = pos
	if not _aiming_at_edge or _high_fruits.is_empty():
		global_position = normal
		return

	# Aim beyond a wall should behave like aiming at the furthest legal drop.
	var far := _clamp_aim(pos, width * HIGH_PILE_WIDTH_FACTOR + RIM_CLEARANCE)
	var target := Vector2(far.x, far.z)
	var reach := 0.0
	for high: HighFruit in _high_fruits.values():
		var distance := target.distance_to(high.center)
		var span := width + high.radius
		var proximity := 1.0 - smoothstep(0.5 * span, span, distance)
		reach = maxf(reach, high.strength * proximity)
	global_position = normal.lerp(far, reach)

## Smooth each fruit independently so a wobble doesn't move the cursor,
## and a quick change of aim never carries extra reach to an empty corner.
func _update_reach(delta: float):
	if not _aiming_at_edge:
		_high_fruits.clear()
		return
	var rim := _field.world_floor_y() + _field.height
	for fruit: Fruit in get_tree().get_nodes_in_group(Fruit.GROUP):
		# Only inspect the rotated hull if the bounding sphere reaches the rim.
		if not _fruit_radii.has(fruit.data):
			_fruit_radii[fruit.data] = fruit.get_radius()
		var radius := _fruit_radii[fruit.data]
		if fruit.global_position.y + radius <= rim:
			continue
		if not _settled(fruit) or fruit.world_top_y() <= rim:
			continue
		var id := fruit.get_instance_id()
		var high: HighFruit = _high_fruits.get(id)
		if high == null:
			high = HighFruit.new()
			high.radius = radius
			_high_fruits[id] = high
		high.center = Vector2(fruit.global_position.x, fruit.global_position.z)
		high.hold = REACH_GRACE
		high.strength = move_toward(high.strength, 1.0, delta / REACH_TRANSITION)
	for id in _high_fruits.keys():
		var high := _high_fruits[id]
		high.hold -= delta
		if high.hold <= 0.0:
			high.strength = move_toward(high.strength, 0.0, delta / REACH_TRANSITION)
			if high.strength == 0.0:
				_high_fruits.erase(id)
	_move_line_to(_edge_target)
	if _high_fruits.is_empty():
		_aiming_at_edge = false

func _process(delta):
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	# A camera gesture cancels aim until the last finger lifts.
	if _touches.is_empty() or _aim_touch != -1:
		_dash_time += delta
		_dashes.set_shader_parameter("dash_time", _dash_time)
		if _ghost.visible:
			_spin_ghost(delta)

	if _mouse_moved:
		_mouse_moved = false
		_follow_mouse()
	_move_with_keys(delta)
	_update_reach(delta)
	# Every frame: fruits move under the line even when the line doesn't.
	_update_falling_shadows()
	_update_line_length(delta)

func _follow_mouse():
	_aim_at(get_viewport().get_mouse_position(), _field.world_floor_y())

func _aim_at(screen_pos: Vector2, plane_y: float):
	var point: Variant = _point_on_plane(screen_pos, plane_y)
	if point != null:
		_move_line_to(point)

## Using only camera heading keeps swipe speed independent of zoom and tilt.
const TOUCH_CART_SPAN := 0.4

func _slide_by_touch(drag: Vector2):
	var size := get_viewport().get_visible_rect().size
	var units_per_pixel := 2.0 * _field.half_width / (maxf(1.0, minf(size.x, size.y)) * TOUCH_CART_SPAN)
	var right := camera.global_basis.x
	var toward := right.cross(Vector3.UP)
	var step := (right * drag.x + toward * drag.y) * units_per_pixel
	_move_line_to(global_position + step)

func _point_on_plane(screen_pos: Vector2, plane_y: float) -> Variant:
	var ray_origin := camera.project_ray_origin(screen_pos)
	var ray_direction := camera.project_ray_normal(screen_pos)
	if abs(ray_direction.y) <= 0.001:
		return null
	var distance: float = (plane_y - ray_origin.y) / ray_direction.y
	if distance < 0.0:
		return null
	return ray_origin + ray_direction * distance

func _move_with_keys(delta: float):
	var input := Input.get_vector(&"cursor_left", &"cursor_right", &"cursor_forward", &"cursor_back")
	if input == Vector2.ZERO:
		return
	var view := camera.global_basis
	var right := Vector3(view.x.x, 0.0, view.x.z).normalized()
	var forward := Vector3(-view.z.x, 0.0, -view.z.z).normalized()
	var step := (right * input.x - forward * input.y) * key_move_speed * delta
	_move_line_to(global_position + step)

func stop():
	set_process(false)
	set_process_unhandled_input(false)
	visible = false

func _unhandled_input(event: InputEvent):
	# Godot and browsers also turn fingers into mouse events; touches are handled
	# as touches, so ignore those.
	if event is InputEventMouse and (event.device == InputEvent.DEVICE_ID_EMULATION \
			or not _touches.is_empty() \
			or Time.get_ticks_msec() - _last_touch_msec < TOUCH_MOUSE_GUARD_MSEC):
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		if event.index == _aim_touch:
			_slide_by_touch(event.position - _touches[event.index])
			_touches[event.index] = event.position
	elif event is InputEventMouseMotion:
		_mouse_moved = true
	elif event.is_action_pressed(&"drop_fruit"):
		spawn_fruit()
	elif event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		spawn_fruit()

func _on_touch(event: InputEventScreenTouch):
	_last_touch_msec = Time.get_ticks_msec()
	if event.pressed:
		_mouse_moved = false
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_aim_touch = event.index
		else:
			_aim_touch = -1
		return
	_touches.erase(event.index)
	if event.index == _aim_touch:
		_aim_touch = -1
		if not event.canceled:
			spawn_fruit()

func _notification(what: int):
	# Fingers lifted while the game was paused (the help screen) were never
	# seen lifting.
	if what == NOTIFICATION_UNPAUSED:
		_touches.clear()
		_aim_touch = -1

## `ignore_cooldown` is for debug tools that drop several fruits at once.
func spawn_fruit(ignore_cooldown := false):
	if next_fruit == null:
		push_warning("No fruit to drop: check the picker and fruit_catalog.tres.")
		return
	if _cooldown_left > 0.0 and not ignore_cooldown:
		return
	_update_line_length(0.0, true)
	# Keep markings and the shadow aligned at release without the preview tilt.
	var yaw := -_shadow_heading(next_fruit, _ghost.global_basis).angle()
	drop(next_fruit, yaw)
	_cooldown_left = spawn_cooldown
	_advance_queue(true)

## Debug drops need to leave the player's queue and cooldown intact.
func drop(fruit_data: FruitData, yaw := 0.0):
	var fruit: Fruit = FRUIT_SCENE.instantiate()
	fruit.data = fruit_data
	get_tree().current_scene.add_child(fruit)
	var turn := Basis(Vector3.UP, yaw) * Fruit.drop_basis_for(fruit.data)
	fruit.global_transform = Transform3D(turn, global_position + Vector3.UP * (_top_y() + Fruit.rest_height_for(fruit.data, turn)))
	_falling[fruit] = _new_shadow()
	fruit.touched_down.connect(_end_falling_shadow.bind(fruit), CONNECT_ONE_SHOT)
	fruit.tree_exiting.connect(_end_falling_shadow.bind(fruit), CONNECT_ONE_SHOT)
	_update_falling_shadows()

	drop_count += 1
	fruit_dropped.emit(drop_count)
