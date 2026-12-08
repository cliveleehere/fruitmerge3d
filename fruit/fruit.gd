class_name Fruit extends RigidBody3D

## Diameter (in world units) of a fruit whose data.size is 1.
## Size is treated as volume, so diameter grows with the cube root of size.
const BASE_DIAMETER := 0.165
## The single ordered list of fruits, smallest to largest. Merges step up this list.
const CATALOG: FruitCatalog = preload("res://fruit/fruit_catalog.tres")

@export var data: FruitData
## World-space height of the floor surface. The fruit's bottom is never allowed below it.
@export var floor_y := 0.0
## Half the inside width of the box (walls at +-this on x and z). Used to place merged fruit.
@export var field_half_width := 1.0

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var area: Area3D = $Area3D

## Set once this fruit is used up by a merge, so it can't merge twice.
var merging := false

## Group every fruit joins, so others can find all fruits in play.
const GROUP := &"fruits"

func _ready():
	add_to_group(GROUP)
	apply_fruit_data()
	# Report body contacts so we can detect touching fruits.
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node):
	var other := body as Fruit
	if other == null or merging or other.merging:
		return
	if data == null or other.data != data:
		return
	# Both fruits get this signal; let only one of them perform the merge.
	if get_instance_id() > other.get_instance_id():
		return
	merging = true
	other.merging = true
	_merge_with.call_deferred(other)

func _merge_with(other: Fruit):
	var next: FruitData = CATALOG.next_of(data)
	# The biggest fruit has no next step: two of them simply disappear.
	if next == null:
		queue_free()
		other.queue_free()
		return

	var merged: Fruit = load(scene_file_path).instantiate()
	merged.data = next
	merged.floor_y = floor_y
	merged.field_half_width = field_half_width
	get_parent().add_child(merged)

	# Place the new fruit between the two, kept inside the walls and above the floor.
	var r := merged.get_radius()
	var limit := maxf(field_half_width - r, 0.0)
	var mid := (global_position + other.global_position) * 0.5
	mid.x = clampf(mid.x, -limit, limit)
	mid.z = clampf(mid.z, -limit, limit)
	mid.y = maxf(mid.y, floor_y + r)
	merged.global_position = mid
	merged.linear_velocity = (linear_velocity + other.linear_velocity) * 0.5

	queue_free()
	other.queue_free()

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

func _integrate_forces(state: PhysicsDirectBodyState3D):
	# Hard limit: push the fruit back up to the floor and remove downward velocity.
	# level.tscn raises FloorCollision 0.0025 above floor_y (Jolt penetration_slop 0.002 + margin)
	# so fruits at rest sit just above this limit; otherwise the clamp and the solver
	# fight every frame and resting fruits never fall asleep. Keep them in step.
	var min_y := floor_y + get_radius()
	var t := state.transform
	if t.origin.y < min_y:
		t.origin.y = min_y
		state.transform = t
		var v := state.linear_velocity
		if v.y < 0.0:
			v.y = 0.0
			state.linear_velocity = v

func get_diameter() -> float:
	return diameter_for(data)

## Diameter a fruit with the given data will have, without needing an instance.
static func diameter_for(fruit_data: FruitData) -> float:
	if fruit_data == null:
		return 1.0
	return BASE_DIAMETER * pow(fruit_data.size, 1.0 / 3.0)

func get_radius() -> float:
	return get_diameter() * 0.5
