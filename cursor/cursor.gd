extends Node3D

const FRUIT_SCENE := preload("res://fruit/Fruit.tscn")

@export var plane_y := 0.0
## Height of the cursor line; fruit spawns at the top of it.
@export var spawn_height := 4.0
## Fruit types that can be spawned; one is picked at random on each click.
@export var spawnable_fruits: Array[FruitData] = []

@onready var camera: Camera3D = get_viewport().get_camera_3d()

func _process(_delta):
	var mouse_pos := get_viewport().get_mouse_position()

	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_direction := camera.project_ray_normal(mouse_pos)

	if abs(ray_direction.y) > 0.001:
		var distance := (plane_y - ray_origin.y) / ray_direction.y
		var hit_point := ray_origin + ray_direction * distance

		hit_point.x = clampf(hit_point.x, -1, 1)
		hit_point.z = clampf(hit_point.z, -1, 1)

		global_position.x = hit_point.x
		global_position.z = hit_point.z

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		spawn_fruit()

func spawn_fruit():
	if spawnable_fruits.is_empty():
		push_warning("Cursor has no spawnable_fruits set.")
		return

	var fruit: Fruit = FRUIT_SCENE.instantiate()
	fruit.data = spawnable_fruits.pick_random()
	get_tree().current_scene.add_child(fruit)
	# Sit the fruit's bottom at the top of the cursor line, kept clear of the walls.
	var r := fruit.get_radius()
	var limit := maxf(1.0 - r, 0.0)
	fruit.global_position = Vector3(
		clampf(global_position.x, -limit, limit),
		global_position.y + spawn_height + r,
		clampf(global_position.z, -limit, limit))
