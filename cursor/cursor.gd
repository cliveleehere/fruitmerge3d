extends Node3D
## The drop line: follows the mouse over the play field, shows a ghost of the
## next fruit at its top, and drops that fruit on left click.

const FRUIT_SCENE := preload("res://fruit/Fruit.tscn")
## Ghost shape for fruits without a model; same size as Fruit.tscn's sphere.
var _ghost_sphere := SphereMesh.new()

## Decides which fruit comes next.
@export var picker: FruitPicker = FruitPicker.new()
## Opacity of the ghost preview of the next fruit.
@export_range(0.0, 1.0) var ghost_alpha := 0.35
## Minimum seconds between two drops. Clicks during the cooldown are ignored,
## and the ghost is hidden until the next drop is allowed.
@export_range(0.0, 5.0, 0.05) var spawn_cooldown := 0.5

@onready var camera: Camera3D = get_viewport().get_camera_3d()
@onready var _line: MeshInstance3D = $MeshInstance3D

## The fruit the next click will drop. Chosen in advance so the line can be
## kept far enough from the walls for this fruit to fit exactly under it.
var next_fruit: FruitData

## The box being dropped into; the line hangs from the top of its walls down to
## the first fruit below, or the floor.
var _field: PlayField

## See-through preview of next_fruit, sitting where it will be dropped.
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D

## Seconds left before the next drop is allowed.
var _cooldown_left := 0.0

func _ready():
	_field = PlayField.find(get_tree())
	if _field == null:
		push_error("Cursor: no PlayField in the scene.")
		set_process(false)
		set_process_unhandled_input(false)
		return
	_fit_line_to_field()
	_create_ghost()
	_pick_next_fruit()

## Stand the cursor on the field's floor; the line hangs from the top of the walls.
func _fit_line_to_field():
	global_position.y = _field.world_floor_y()
	_update_line_length()

## Run the line from the top of the walls down to the first thing under it:
## a fruit or the floor. Hidden when something is right at the top.
func _update_line_length():
	var top := global_position + Vector3.UP * _field.height
	var bottom := global_position
	var query := PhysicsRayQueryParameters3D.create(top, bottom)
	query.hit_from_inside = true  # A fruit poking up through the top ends the line there.
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end_y: float = hit.position.y if hit else bottom.y
	var length := top.y - end_y
	_line.visible = length > 0.001
	# The mesh is 1 unit tall: stretch it to length, hanging from the top.
	# Its dashes are spaced in world units, so stretching doesn't distort them.
	_line.scale.y = maxf(length, 0.001)
	_line.position.y = _field.height - length * 0.5

func _create_ghost():
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost = MeshInstance3D.new()
	_ghost.name = "Ghost"
	_ghost.material_override = _ghost_material
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)

func _pick_next_fruit():
	next_fruit = picker.pick(Fruit.largest_index_in_play(get_tree()))
	_update_ghost()

func can_spawn() -> bool:
	return next_fruit != null and _cooldown_left <= 0.0

func _update_ghost():
	_ghost.visible = can_spawn()
	if next_fruit == null:
		return
	# The fruit's model if it has one, else a sphere; both are 1 unit across,
	# so the same scale applies.
	_ghost.mesh = next_fruit.mesh if next_fruit.mesh else _ghost_sphere
	var d := Fruit.diameter_for(next_fruit)
	_ghost.scale = Vector3.ONE * d
	# Exactly where spawn_fruit() will put the fruit: bottom at the top of the line.
	_ghost.position = Vector3(0, _field.height + Fruit.rest_height_for(next_fruit), 0)
	var c := next_fruit.color
	c.a = ghost_alpha
	_ghost_material.albedo_color = c

## Move the line to `pos` (x and z only), kept far enough inside the walls for
## the next fruit to fit exactly under it.
func _move_line_to(pos: Vector3):
	var clamped: Vector3 = _field.clamp_inside(pos, Fruit.radius_for(next_fruit))
	global_position.x = clamped.x
	global_position.z = clamped.z

func _process(delta):
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
		_ghost.visible = can_spawn()

	# Follow the point where the mouse ray meets the floor plane.
	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_direction := camera.project_ray_normal(mouse_pos)
	if abs(ray_direction.y) > 0.001:
		var distance: float = (_field.world_floor_y() - ray_origin.y) / ray_direction.y
		_move_line_to(ray_origin + ray_direction * distance)
	# Every frame: fruits move under the line even when the line doesn't.
	_update_line_length()

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseButton \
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
	fruit.global_position = global_position + Vector3.UP * (_field.height + Fruit.rest_height_for(fruit.data))

	_cooldown_left = spawn_cooldown
	_pick_next_fruit()  # Also hides the ghost while the cooldown runs.
	# The new next fruit may be bigger: pull the line in so it still fits.
	_move_line_to(global_position)
