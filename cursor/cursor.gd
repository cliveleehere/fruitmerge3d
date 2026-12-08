extends Node3D

const FRUIT_SCENE := preload("res://fruit/Fruit.tscn")

@export var plane_y := 0.0
## Height of the cursor line; fruit spawns at the top of it.
@export var spawn_height := 4.0
## How many of the smallest fruits in Fruit.CATALOG the player can always drop.
## Bigger fruits unlock as they appear: the player can drop any fruit up to and
## including the largest one in the play area. One is picked at random per drop,
## weighted by pick_spread.
@export var spawnable_count := 5
## Width of the bell curve used to pick the next fruit, as a fraction of the
## number of choices (it is the curve's standard deviation). Fruits in the
## middle of the range are picked most often. Smaller = more concentrated in
## the middle; very large = close to every fruit being equally likely.
@export_range(0.05, 2.0, 0.01) var pick_spread := 0.25
## Half the inside width of the box (walls at +-this on x and z).
@export var field_half_width := 1.0
## Opacity of the ghost preview of the next fruit.
@export_range(0.0, 1.0) var ghost_alpha := 0.35
## Minimum seconds between two drops. Clicks during the cooldown are ignored,
## and the ghost is hidden until the next drop is allowed.
@export_range(0.0, 5.0, 0.05) var spawn_cooldown := 0.5

@onready var camera: Camera3D = get_viewport().get_camera_3d()

## The fruit the next click will drop. Chosen in advance so the line can be
## kept far enough from the walls for this fruit to fit exactly under it.
var next_fruit: FruitData

## See-through preview of next_fruit, sitting where it will be dropped.
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D

## Seconds left before the next drop is allowed.
var _cooldown_left := 0.0

var _rng := RandomNumberGenerator.new()

func _ready():
	_create_ghost()
	_pick_next_fruit()

func _create_ghost():
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost = MeshInstance3D.new()
	_ghost.name = "Ghost"
	_ghost.mesh = SphereMesh.new()  # Same mesh size as Fruit.tscn's, so the same scale applies.
	_ghost.material_override = _ghost_material
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)

func _pick_next_fruit():
	var count := maxi(spawnable_count, _largest_index_in_play() + 1)
	var choices: Array[FruitData] = Fruit.CATALOG.smallest(count)
	if choices.is_empty():
		next_fruit = null
	else:
		next_fruit = choices[_rng.rand_weighted(pick_weights(choices.size()))]
	_update_ghost()

## Bell-curve (normal distribution) weights for `count` choices: highest in the
## middle of the range, falling off towards both ends.
func pick_weights(count: int) -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	var mean := (count - 1) * 0.5
	var sigma := maxf(count * pick_spread, 0.001)
	for i in count:
		var z := (i - mean) / sigma
		weights.append(exp(-0.5 * z * z))
	return weights

## Catalog position of the largest fruit in the play area, or -1 if there is none.
## Fruits already used up by a merge don't count.
func _largest_index_in_play() -> int:
	var largest := -1
	for node in get_tree().get_nodes_in_group(Fruit.GROUP):
		var fruit := node as Fruit
		if fruit and not fruit.merging:
			largest = maxi(largest, Fruit.CATALOG.index_of(fruit.data))
	return largest

func can_spawn() -> bool:
	return next_fruit != null and _cooldown_left <= 0.0

func _update_ghost():
	_ghost.visible = can_spawn()
	if next_fruit == null:
		return
	var d := Fruit.diameter_for(next_fruit)
	_ghost.scale = Vector3.ONE * d
	# Exactly where spawn_fruit() will put the fruit: bottom at the top of the line.
	_ghost.position = Vector3(0, spawn_height + d * 0.5, 0)
	var c := next_fruit.color
	c.a = ghost_alpha
	_ghost_material.albedo_color = c

## How far from the center the line (and so the fruit) may go on x and z.
func _limit() -> float:
	return maxf(field_half_width - Fruit.diameter_for(next_fruit) * 0.5, 0.0)

func _process(delta):
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
		_ghost.visible = can_spawn()

	var mouse_pos := get_viewport().get_mouse_position()

	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_direction := camera.project_ray_normal(mouse_pos)

	if abs(ray_direction.y) > 0.001:
		var distance := (plane_y - ray_origin.y) / ray_direction.y
		var hit_point := ray_origin + ray_direction * distance

		var limit := _limit()
		hit_point.x = clampf(hit_point.x, -limit, limit)
		hit_point.z = clampf(hit_point.z, -limit, limit)

		global_position.x = hit_point.x
		global_position.z = hit_point.z

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		spawn_fruit()

func spawn_fruit():
	if next_fruit == null:
		push_warning("No fruit to drop: check spawnable_count and fruit_catalog.tres.")
		return
	if _cooldown_left > 0.0:
		return

	var fruit: Fruit = FRUIT_SCENE.instantiate()
	fruit.data = next_fruit
	get_tree().current_scene.add_child(fruit)
	# Drop the fruit exactly on the line, its bottom at the top of the line.
	# The clamp only matters if the line was moved without _process (e.g. in tests).
	var limit := _limit()
	fruit.global_position = Vector3(
		clampf(global_position.x, -limit, limit),
		global_position.y + spawn_height + fruit.get_radius(),
		clampf(global_position.z, -limit, limit))

	_cooldown_left = spawn_cooldown
	_pick_next_fruit()  # Also hides the ghost while the cooldown runs.
	# Re-clamp the line now so it never shows outside where the new next fruit fits.
	var new_limit := _limit()
	global_position.x = clampf(global_position.x, -new_limit, new_limit)
	global_position.z = clampf(global_position.z, -new_limit, new_limit)
