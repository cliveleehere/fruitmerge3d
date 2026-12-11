extends Node3D
## The drop line: follows the mouse over the play field (or moves with WASD),
## shows a ghost of the next fruit at its top, and drops that fruit on left
## click or Space (the drop_fruit action). Keeps the queue of fruits after it.

## The queue after next_fruit changed (see `upcoming`). `advanced` is true when
## it moved along after a drop (its first fruit became next_fruit and a new one
## joined the end), false when it was first filled.
signal upcoming_changed(fruits: Array, advanced: bool)
## A fruit was dropped; `count` is how many have been dropped this game.
signal fruit_dropped(count: int)

const FRUIT_SCENE := preload("res://fruit/Fruit.tscn")
## Ghost shape for fruits without a model; same size as Fruit.tscn's sphere.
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
@export_range(0.0, 1.0, 0.01) var drop_height := 0.15
## How fast the WASD keys move the line across the floor, in world units per
## second.
@export_range(0.1, 5.0, 0.05) var key_move_speed := 2.0
## How many fruits are queued after the one on the line.
@export_range(1, 5) var upcoming_count := 3
const SHADOW_SHADER := preload("res://cursor/drop_shadow.gdshader")

@onready var camera: Camera3D = get_viewport().get_camera_3d()
@onready var _line: MeshInstance3D = $MeshInstance3D

## The fruit the next click will drop. Chosen in advance so the line can be
## kept far enough from the walls for this fruit to fit exactly under it.
var next_fruit: FruitData

## The fruits queued after next_fruit, upcoming_count of them, in order. Each is
## picked when it joins the end of the queue.
var upcoming: Array[FruitData] = []

## The box being dropped into; the line hangs from drop_height above its walls
## down to the first fruit below, or the floor.
var _field: PlayField

## See-through preview of next_fruit, sitting where it will be dropped. It
## shows the fruit's own model and colours, so fruits are easy to tell apart.
var _ghost: MeshInstance3D
## The materials the ghost is drawn with now, whose opacity changes with the
## cooldown.
var _ghost_current: Array = []
## For fruits without a model, shown as a plain sphere in the fruit's colour.
var _ghost_sphere_material: StandardMaterial3D
## How much of the ghost shows, from 0 to 1, on top of its usual opacity. The
## queue panel lowers it while the new next fruit flies in from the queue, and
## raises it as the fruit arrives.
var ghost_reveal := 1.0

## Fake drop shadow of next_fruit, cast straight down onto the fruits and floor
## under the line. An invisible cylinder whose shader darkens what's inside it.
var _shadow: MeshInstance3D
## Shape shared by all shadow volumes: a cylinder 1 across and 1 tall.
var _shadow_volume: CylinderMesh

## Dropped fruits still falling, each keeping its own shadow until it first
## lands on a fruit or the floor (see Fruit.landed; sliding down a wall doesn't
## count): Fruit -> its shadow (MeshInstance3D).
var _falling := {}

## Seconds left before the next drop is allowed.
var _cooldown_left := 0.0

## Set when the mouse moves. The line jumps to the mouse only then, so it
## stays where the keys put it while the mouse is still.
var _mouse_moved := false

## How many fruits have been dropped this game: the score.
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

## Height of the top of the line (where fruits are dropped from) above the floor,
## which is where the cursor stands.
func _top_y() -> float:
	return _field.height + drop_height

## Stand the cursor on the field's floor; the line hangs from above the walls.
func _fit_line_to_field():
	global_position.y = _field.world_floor_y()
	_update_line_length()

## Run the line from drop_height above the walls down to the first thing under
## it: a fruit or the floor, and cast the next fruit's shadow there. Both are
## hidden when something is right at the top.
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
	# The mesh is 1 unit tall: stretch it to length, hanging from the top.
	# Its dashes are spaced in world units, so stretching doesn't distort them.
	_line.scale.y = maxf(length, 0.001)
	_line.position.y = _top_y() - length * 0.5

	# While a dropped fruit is still falling, its shadow stays as it was and
	# the next fruit's shadow waits, so the two don't overlap.
	_shadow.visible = visible_now and next_fruit != null and _falling.is_empty()
	if _shadow.visible:
		_place_shadow(_shadow, global_position, Fruit.diameter_for(next_fruit) * 0.5, top.y)

## Fit a shadow volume around a vertical line through `at` (x and z): `radius`
## wide, from `top_y` down to just under the floor. Everything below `top_y`
## inside that footprint is darkened.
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

## A hidden shadow volume with its own material, placed in world space.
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

## Keep each falling fruit's shadow under it, ending just below the fruit so
## the fruit itself isn't darkened.
func _update_falling_shadows():
	for fruit: Fruit in _falling:
		var bottom := fruit.global_position.y - Fruit.rest_height_for(fruit.data)
		var shadow: MeshInstance3D = _falling[fruit]
		_place_shadow(shadow, fruit.global_position, fruit.get_diameter() * 0.5, bottom)
		shadow.visible = true

## The fruit has landed (or merged away): remove its shadow.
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

## Make the first queued fruit the next one, top the queue up to
## upcoming_count, and show the changes. `advanced`: see upcoming_changed.
func _advance_queue(advanced: bool):
	next_fruit = upcoming.pop_front() if not upcoming.is_empty() else _pick()
	while upcoming.size() < upcoming_count:
		upcoming.append(_pick())
	_update_ghost()
	upcoming_changed.emit(upcoming.duplicate(), advanced)

func _pick() -> FruitData:
	return picker.pick(Fruit.largest_index_in_play(get_tree()))

## Where the ghost is drawn on screen: a square around its center, as wide as
## the fruit looks from the camera, in pixels.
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
	# The fruit's model (with see-through copies of its own materials) if it has
	# one, else a sphere in the fruit's colour; both are 1 unit across, so the
	# same scale applies.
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
	_ghost.scale = Vector3.ONE * Fruit.diameter_for(next_fruit)
	# Exactly where spawn_fruit() will put the fruit: bottom at the top of the line.
	_ghost.position = Vector3(0, _top_y() + Fruit.rest_height_for(next_fruit), 0)

## Full ghost when the next drop is allowed, dimmed during the cooldown, and
## scaled by ghost_reveal.
func _update_ghost_opacity():
	var alpha := ghost_alpha if can_spawn() else cooldown_ghost_alpha
	alpha *= ghost_reveal
	for material: BaseMaterial3D in _ghost_current:
		material.albedo_color.a = alpha

## Move the line to `pos` (x and z only), kept far enough inside the walls for
## the next fruit to fit exactly under it.
func _move_line_to(pos: Vector3):
	var clamped: Vector3 = _field.clamp_inside(pos, Fruit.radius_for(next_fruit))
	global_position.x = clamped.x
	global_position.z = clamped.z

func _process(delta):
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_update_ghost_opacity()  # Follows the cooldown and ghost_reveal.

	if _mouse_moved:
		_mouse_moved = false
		_follow_mouse()
	_move_with_keys(delta)
	# Every frame: fruits move under the line even when the line doesn't.
	_update_falling_shadows()
	_update_line_length()

## Move the line to the point where the mouse ray meets the floor plane.
func _follow_mouse():
	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_direction := camera.project_ray_normal(mouse_pos)
	if abs(ray_direction.y) > 0.001:
		var distance: float = (_field.world_floor_y() - ray_origin.y) / ray_direction.y
		_move_line_to(ray_origin + ray_direction * distance)

## Move the line with the cursor_* actions (WASD), relative to the camera:
## forward is away from the camera and right is the camera's right, both kept
## level with the floor.
func _move_with_keys(delta: float):
	var input := Input.get_vector(&"cursor_left", &"cursor_right", &"cursor_forward", &"cursor_back")
	if input == Vector2.ZERO:
		return
	var view := camera.global_basis
	var right := Vector3(view.x.x, 0.0, view.x.z).normalized()
	var forward := Vector3(-view.z.x, 0.0, -view.z.z).normalized()
	var step := (right * input.x - forward * input.y) * key_move_speed * delta
	_move_line_to(global_position + step)

## Stop moving and dropping fruit, and hide (at game over).
func stop():
	set_process(false)
	set_process_unhandled_input(false)
	visible = false

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseMotion:
		_mouse_moved = true
	elif event.is_action_pressed(&"drop_fruit"):
		spawn_fruit()
	elif event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		spawn_fruit()

func spawn_fruit():
	if next_fruit == null:
		push_warning("No fruit to drop: check the picker and fruit_catalog.tres.")
		return
	if _cooldown_left > 0.0:
		return

	var fruit: Fruit = FRUIT_SCENE.instantiate()
	fruit.data = next_fruit
	get_tree().current_scene.add_child(fruit)
	# Drop the fruit exactly on the line, its bottom at the top of the line.
	fruit.global_position = global_position + Vector3.UP * (_top_y() + Fruit.rest_height_for(fruit.data))
	# Its shadow stays the same until it first touches something.
	_falling[fruit] = _new_shadow()
	fruit.touched_down.connect(_end_falling_shadow.bind(fruit), CONNECT_ONE_SHOT)
	fruit.tree_exiting.connect(_end_falling_shadow.bind(fruit), CONNECT_ONE_SHOT)
	_update_falling_shadows()

	drop_count += 1
	fruit_dropped.emit(drop_count)

	_cooldown_left = spawn_cooldown
	_advance_queue(true)  # Also dims the ghost while the cooldown runs.
	# The new next fruit may be bigger: pull the line in so it still fits.
	_move_line_to(global_position)
