class_name Fruit extends RigidBody3D

## Diameter (in world units) of a fruit whose data.size is 1.
## Size is treated as volume, so diameter grows with the cube root of size.
const BASE_DIAMETER := 0.165
## The single ordered list of fruits, smallest to largest. Merges step up this list.
const CATALOG: FruitCatalog = preload("res://fruit/fruit_catalog.tres")
## Group every fruit joins, so others can find all fruits in play.
const GROUP := &"fruits"

@export var data: FruitData

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var area: Area3D = $Area3D

## Set once this fruit is used up by a merge, so it can't merge twice.
var merging := false

## The box this fruit is in; gives the floor height and wall positions.
var _field: PlayField

func _ready():
	add_to_group(GROUP)
	_field = PlayField.find(get_tree())
	if _field == null:
		push_warning("Fruit: no PlayField in the scene; floor and wall limits are off.")
	apply_fruit_data()
	# Report body contacts so we can detect touching fruits.
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(_on_body_entered)

## Catalog position of the largest fruit in play, or -1 if there is none.
## Fruits already used up by a merge don't count.
static func largest_index_in_play(tree: SceneTree) -> int:
	var largest := -1
	for node in tree.get_nodes_in_group(GROUP):
		var fruit := node as Fruit
		if fruit and not fruit.merging:
			largest = maxi(largest, CATALOG.index_of(fruit.data))
	return largest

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
	get_parent().add_child(merged)

	# Place the new fruit between the two, kept inside the walls and above the floor.
	var r := merged.get_radius()
	var mid := (global_position + other.global_position) * 0.5
	if _field:
		mid = _field.clamp_inside(mid, r)
		mid.y = maxf(mid.y, _field.world_floor_y() + r)
	merged.global_position = mid
	merged.linear_velocity = (linear_velocity + other.linear_velocity) * 0.5

	queue_free()
	other.queue_free()

func apply_fruit_data():
	if data == null:
		return

	# Scaling a RigidBody3D directly is unsupported by physics, so scale its children.
	mass = data.mass

	var s := Vector3.ONE * get_diameter()
	mesh.scale = s
	collision_shape.scale = s
	area.scale = s

	if data.mesh:
		# A model brings its own materials.
		mesh.mesh = data.mesh
		mesh.material_override = null
		# Start at a random turn around the vertical axis so models don't all
		# drop in facing the same way.
		mesh.rotation.y = randf() * TAU
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = data.color
		mesh.material_override = material

func _integrate_forces(state: PhysicsDirectBodyState3D):
	# Hard limit: push the fruit back up to the floor and remove downward velocity.
	# Resting fruits sit just above this limit because PlayField raises the floor's
	# collision (see PlayField.FLOOR_COLLISION_RAISE), so this never fights the solver.
	if _field == null:
		return
	var min_y: float = _field.world_floor_y() + get_radius()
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
