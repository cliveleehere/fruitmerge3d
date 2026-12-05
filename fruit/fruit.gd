class_name Fruit extends RigidBody3D

## Diameter (in world units) of a fruit whose data.size is 1.
## Size is treated as volume, so diameter grows with the cube root of size.
const BASE_DIAMETER := 0.15

@export var data: FruitData

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var area: Area3D = $Area3D

func _ready():
	apply_fruit_data()

func apply_fruit_data():
	if data == null:
		return

	# Scaling a RigidBody3D directly is unsupported by physics, so scale its children.
	var s := Vector3.ONE * get_diameter()
	mesh.scale = s
	collision_shape.scale = s
	area.scale = s

	var material := StandardMaterial3D.new()
	material.albedo_color = data.color
	mesh.material_override = material

func get_diameter() -> float:
	if data == null:
		return 1.0
	return BASE_DIAMETER * pow(data.size, 1.0 / 3.0)

func get_radius() -> float:
	return get_diameter() * 0.5
