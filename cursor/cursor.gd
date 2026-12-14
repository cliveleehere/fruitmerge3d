extends Node3D

## `advanced` is false when the queue was first filled rather than moved along.
signal upcoming_changed(fruits: Array, advanced: bool)
signal fruit_dropped(count: int)

const FRUIT_SCENE := preload("res://fruit/Fruit.tscn")
## Extra room between the line's fruit and the walls: the rim's round top dips a
## little inside the wall's top edge, and the physics reports a contact slightly
## before the shapes meet, so a fruit only just inside still grazed the rim.
const RIM_CLEARANCE := 0.03
## Same size as Fruit.tscn's sphere.
var _ghost_sphere := SphereMesh.new()

## Decides which fruit comes next.
@export var picker: FruitPicker = FruitPicker.new()
## Opacity of the ghost preview of the next fruit when it can be dropped.
@export_range(0.0, 1.0) var ghost_alpha := 0.8
## Opacity of the ghost during the cooldown after a drop: dimmed rather than
## hidden, so the next fruit is always on show.
@export_range(0.0, 1.0) var cooldown_ghost_alpha := 0.3
## Minimum seconds between two drops. Clicks during the cooldown are ignored,
## and the ghost is dimmed until the next drop is allowed.
@export_range(0.0, 5.0, 0.05) var spawn_cooldown := 0.5
## How far above the top of the walls the line starts and fruits are dropped
## from, in world units.
@export_range(0.0, 1.0, 0.01) var drop_height := 0.5
## How fast the WASD keys move the line across the floor, in world units per
## second.
@export_range(0.1, 5.0, 0.05) var key_move_speed := 2.0
## How many fruits are queued after the one on the line.
@export_range(1, 5) var upcoming_count := 3
const SHADOW_SHADER := preload("res://cursor/drop_shadow.gdshader")

@onready var camera: Camera3D = get_viewport().get_camera_3d()
@onready var _line: MeshInstance3D = $MeshInstance3D

## Chosen in advance so the line can be kept far enough from the walls for
## this fruit to fit exactly under it.
var next_fruit: FruitData

var upcoming: Array[FruitData] = []

var _field: PlayField

## Shows the fruit's own model and colours, so fruits are easy to tell apart.
var _ghost: MeshInstance3D
var _ghost_current: Array = []
var _ghost_sphere_material: StandardMaterial3D
var ghost_reveal := 1.0

var _shadow: MeshInstance3D
var _shadow_volume: CylinderMesh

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
	return _field.height + drop_height

func _fit_line_to_field():
	global_position.y = _field.world_floor_y()
	_update_line_length()

func _update_line_length():
	var top := global_position + Vector3.UP * _top_y()
	var bottom := global_position
	var query := PhysicsRayQueryParameters3D.create(top, bottom)
	query.hit_from_inside = true  # A fruit poking up through the top ends the line there.
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = hit.position if hit else bottom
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
		_place_shadow(_shadow, global_position, Fruit.drop_half_width_for(next_fruit), top.y)

func _place_shadow(shadow: MeshInstance3D, at: Vector3, radius: float, top_y: float):
	var bottom_y := _field.world_floor_y() - 0.05
	# Pad the cylinder a little so it always encloses the whole footprint.
	var pad := 0.02
	shadow.global_transform = Transform3D(
		Basis.from_scale(Vector3(radius * 2.0 + pad, top_y - bottom_y + pad, radius * 2.0 + pad)),
		Vector3(at.x, (top_y + bottom_y) * 0.5, at.z))
	var material: ShaderMaterial = shadow.material_override
	material.set_shader_parameter("center_xz", Vector2(at.x, at.z))
	material.set_shader_parameter("radius", radius)
	material.set_shader_parameter("top_y", top_y)
	material.set_shader_parameter("bottom_y", bottom_y)

func _create_shadow():
	_shadow_volume = CylinderMesh.new()
	_shadow_volume.top_radius = 0.5
	_shadow_volume.bottom_radius = 0.5
	_shadow_volume.height = 1.0
	_shadow_volume.radial_segments = 32
	_shadow_volume.rings = 1
	_shadow = _new_shadow()
	_shadow.name = "DropShadow"

func _new_shadow() -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = SHADOW_SHADER
	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_volume
	shadow.material_override = material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.top_level = true  # Doesn't move with the cursor.
	shadow.visible = false
	add_child(shadow)
	return shadow

## Each shadow ends just below its fruit, so the fruit itself isn't darkened.
func _update_falling_shadows():
	for fruit: Fruit in _falling:
		var bottom := fruit.global_position.y - Fruit.rest_height_for(fruit.data, fruit.global_basis.orthonormalized())
		var shadow: MeshInstance3D = _falling[fruit]
		_place_shadow(shadow, fruit.global_position, Fruit.drop_half_width_for(fruit.data), bottom)
		shadow.visible = true

func _end_falling_shadow(fruit: Fruit):
	if not _falling.has(fruit):
		return
	_falling[fruit].queue_free()
	_falling.erase(fruit)

func _create_ghost():
	_ghost_sphere_material = StandardMaterial3D.new()
	Fruit.make_see_through(_ghost_sphere_material)
	_ghost = MeshInstance3D.new()
	_ghost.name = "Ghost"
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)

func _advance_queue(advanced: bool):
	next_fruit = upcoming.pop_front() if not upcoming.is_empty() else _pick()
	while upcoming.size() < upcoming_count:
		upcoming.append(_pick())
	_update_ghost()
	upcoming_changed.emit(upcoming.duplicate(), advanced)

func _pick() -> FruitData:
	return picker.pick(Fruit.largest_index_in_play(get_tree()))

func ghost_screen_rect() -> Rect2:
	var center := _ghost.global_position
	var depth := -(camera.global_transform.affine_inverse() * center).z
	var world_per_pixel := 2.0 * depth * tan(deg_to_rad(camera.fov) * 0.5) \
			/ get_viewport().get_visible_rect().size.y
	var width := Fruit.diameter_for(next_fruit) / world_per_pixel
	var at := camera.unproject_position(center)
	return Rect2(at - Vector2.ONE * width * 0.5, Vector2.ONE * width)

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
		_ghost.mesh = _ghost_sphere
		_ghost_sphere_material.albedo_color = next_fruit.color
		_ghost.material_override = _ghost_sphere_material
		_ghost_current = [_ghost_sphere_material]
	_update_ghost_opacity()
	_ghost.rotation = Vector3(0, 0, Fruit.drop_tilt_for(next_fruit))
	_ghost.scale = Vector3.ONE * Fruit.diameter_for(next_fruit)
	# Exactly where spawn_fruit() will put the fruit: bottom at the top of the line.
	_ghost.position = Vector3(0, _top_y() + Fruit.rest_height_for(next_fruit, Fruit.drop_basis_for(next_fruit)), 0)

func _update_ghost_opacity():
	var alpha := ghost_alpha if can_spawn() else cooldown_ghost_alpha
	alpha *= ghost_reveal
	for material: BaseMaterial3D in _ghost_current:
		material.albedo_color.a = alpha

## Kept far enough in that the next fruit clears the walls at their top (the
## widest part) and falls past the rim and frame without touching them, rather
## than landing on the rim and bouncing off.
func _move_line_to(pos: Vector3):
	# Sideways reach, not the overall size: a long fruit dropped on end needs
	# less room across than its length.
	var radius := Fruit.drop_half_width_for(next_fruit) + RIM_CLEARANCE
	var at_top := Vector3(pos.x, _field.world_floor_y() + _field.height + radius, pos.z)
	var clamped: Vector3 = _field.clamp_inside(at_top, radius)
	global_position.x = clamped.x
	global_position.z = clamped.z

func _process(delta):
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_update_ghost_opacity()

	if _mouse_moved:
		_mouse_moved = false
		_follow_mouse()
	_move_with_keys(delta)
	# Every frame: fruits move under the line even when the line doesn't.
	_update_falling_shadows()
	_update_line_length()

func _follow_mouse():
	_aim_at(get_viewport().get_mouse_position(), _field.world_floor_y())

## The mouse aims at the cart's floor, where the drop shadow shows it.
func _aim_at(screen_pos: Vector2, plane_y: float):
	var point: Variant = _point_on_plane(screen_pos, plane_y)
	if point != null:
		_move_line_to(point)

## A finger doesn't aim: it slides the line by as much as it moves, so it can
## stay clear of the fruit instead of covering it, and touching down never
## jumps the line. The movement is measured on screen at the waiting fruit, so
## the fruit moves as far as the finger; measured under the finger (lower on
## the screen, so nearer), the fruit lagged it by a third.
func _slide_by_touch(event: InputEventScreenDrag):
	var plane_y := _touch_plane_y()
	var fruit_at := camera.unproject_position(Vector3(global_position.x, plane_y, global_position.z))
	var from: Variant = _point_on_plane(fruit_at, plane_y)
	var to: Variant = _point_on_plane(fruit_at + event.relative, plane_y)
	if from != null and to != null:
		_move_line_to(global_position + (to - from))

## The point at height `plane_y` under `screen_pos`, or null if the view
## doesn't reach that height there.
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
			_slide_by_touch(event)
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
		_touches[event.index] = true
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

## Where the waiting fruit's middle is: Fruit.rest_height_for() above the top
## of the line, as drop() places it.
func _touch_plane_y() -> float:
	var height := _top_y()
	if next_fruit:
		height += Fruit.rest_height_for(next_fruit, Fruit.drop_basis_for(next_fruit))
	return _field.world_floor_y() + height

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
	drop(next_fruit)
	_cooldown_left = spawn_cooldown
	_advance_queue(true)
	# The new next fruit may be bigger: pull the line in so it still fits.
	_move_line_to(global_position)

## Drops `fruit_data` from the line, counted like any drop, but leaves the queue
## and the cooldown alone: debug tools use it to drop a chosen fruit.
func drop(fruit_data: FruitData):
	var fruit: Fruit = FRUIT_SCENE.instantiate()
	fruit.data = fruit_data
	get_tree().current_scene.add_child(fruit)
	var turn := Fruit.drop_basis_for(fruit.data)
	fruit.global_transform = Transform3D(turn, global_position + Vector3.UP * (_top_y() + Fruit.rest_height_for(fruit.data, turn)))
	_falling[fruit] = _new_shadow()
	fruit.touched_down.connect(_end_falling_shadow.bind(fruit), CONNECT_ONE_SHOT)
	fruit.tree_exiting.connect(_end_falling_shadow.bind(fruit), CONNECT_ONE_SHOT)
	_update_falling_shadows()

	drop_count += 1
	fruit_dropped.emit(drop_count)
