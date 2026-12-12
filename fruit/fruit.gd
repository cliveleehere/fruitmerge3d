class_name Fruit extends RigidBody3D

## Diameter (in world units) of a fruit whose data.size is 1.
## Size is treated as volume, so diameter grows with the cube root of size.
## Each fruit is 1.175x wider than the one before (size x1.622), which puts the
## watermelon at about 1.35 across, as big as the 1.5-wide play field holds.
const BASE_DIAMETER := 0.2686
## The single ordered list of fruits, smallest to largest. Merges step up this list.
const CATALOG: FruitCatalog = preload("res://fruit/fruit_catalog.tres")
## Group every fruit joins, so others can find all fruits in play.
const GROUP := &"fruits"
## The floor clamp (see _integrate_forces) lets a fruit falling faster than
## this (m/s) dip up to MAX_IMPACT_DIP below the floor, so it can bounce.
const IMPACT_SPEED := 0.5
const MAX_IMPACT_DIP := 0.15
## Fruits this close (as a share of the diameter) count as touching for a
## merge. The collision hull sits a little inside the visible model (by about
## 1.7% of the diameter), so two fruits can look like they touch while their
## hulls are up to about this far apart. Checked when a fruit settles.
const NEAR_TOUCH := 0.035

@export var data: FruitData

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

## Set once this fruit is used up by a merge, so it can't merge twice.
var merging := false

## Emitted once, when the fruit lands (see landed).
signal touched_down

## Emitted when this fruit merges with another, by whichever of the two
## performs the merge: `result` is the new fruit, or null when two of the
## largest fruit disappear.
signal merged(result: Fruit)

## Set once this fruit has touched another fruit or the floor (or was made by a
## merge, so is already in the pile). Touching a wall doesn't count: a fruit
## dropped right by a wall can graze it, or its top edge, while still falling.
## A dropped fruit starts above the walls, so it only counts towards
## overflowing the box once it has landed.
var landed := false

## A contact with the box this close above the floor (or below it: a fast fruit
## dips into the floor for a step) is with the floor rather than a wall.
const FLOOR_CONTACT_HEIGHT := 0.03

## The box this fruit is in; gives the floor height and wall positions.
var _field: PlayField

## Collision hull points of a fruit with a model, scaled and turned like the
## collision shape, relative to the body. Empty for sphere fruits.
var _hull_points := PackedVector3Array()

## Collision hulls built from fruit models, 1 unit across like the models:
## Mesh -> ConvexPolygonShape3D. Built once per model, shared by all its fruits.
static var _hull_cache := {}
## See-through copies of model materials: Mesh -> Array (see see_through_materials).
static var _see_through_cache := {}

func _ready():
	add_to_group(GROUP)
	_field = PlayField.find(get_tree())
	if _field == null:
		push_warning("Fruit: no PlayField in the scene; floor and wall limits are off.")
	apply_fruit_data()
	# Report body contacts so we can detect touching fruits. The limit counts
	# contact points, not bodies (resting on the floor alone can take 4), and a
	# fruit whose list is full doesn't hear of new touches: keep it roomy.
	contact_monitor = true
	max_contacts_reported = 32
	body_entered.connect(_on_body_entered)
	# Fruits that look like they touch but rest just apart: check on settling.
	sleeping_state_changed.connect(_on_sleeping_state_changed)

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
	_try_merge(body as Fruit)

## Mark the fruit as landed if any current contact is with another fruit or the
## floor. Contact positions are in world space.
func _check_landed(state: PhysicsDirectBodyState3D):
	for i in state.get_contact_count():
		var on_floor := _field != null \
				and state.get_contact_local_position(i).y < _field.world_floor_y() + FLOOR_CONTACT_HEIGHT
		if on_floor or state.get_contact_collider_object(i) is Fruit:
			landed = true
			touched_down.emit.call_deferred()
			return

## Start merging with `other` if it is the same fruit and neither is already
## merging. Returns whether a merge started.
func _try_merge(other: Fruit) -> bool:
	if other == null or other == self or merging or other.merging:
		return false
	if data == null or other.data != data:
		return false
	# Both fruits may notice the touch: whichever does first performs the merge,
	# and marking both as merging makes the other one ignore it.
	merging = true
	other.merging = true
	_merge_with.call_deferred(other)
	return true

## When this fruit comes to rest, merge with a same fruit it is resting just
## apart from: close enough that the models look like they touch, but the
## collision shapes never did, so no contact was ever reported.
func _on_sleeping_state_changed():
	if not sleeping or merging:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision_shape.shape
	query.transform = collision_shape.global_transform
	query.margin = get_diameter() * NEAR_TOUCH  # Grows the shape by this much.
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 16):
		if _try_merge(hit.collider as Fruit):
			return

func _merge_with(other: Fruit):
	var next: FruitData = CATALOG.next_of(data)
	# The biggest fruit has no next step: two of them simply disappear.
	if next == null:
		queue_free()
		other.queue_free()
		merged.emit(null)
		return

	var result: Fruit = load(scene_file_path).instantiate()
	result.data = next
	result.landed = true
	get_parent().add_child(result)

	# Place the new fruit between the two, kept inside the walls and above the floor.
	var mid := (global_position + other.global_position) * 0.5
	if _field:
		mid = _field.clamp_inside(mid, result.get_radius())
		mid.y = maxf(mid.y, _field.world_floor_y() + rest_height_for(next))
	result.global_position = mid
	result.linear_velocity = (linear_velocity + other.linear_velocity) * 0.5

	queue_free()
	other.queue_free()
	merged.emit(result)

func apply_fruit_data():
	if data == null:
		return

	# Scaling a RigidBody3D directly is unsupported by physics, so scale its children.
	mass = data.mass

	var d := get_diameter()
	var s := Vector3.ONE * d
	mesh.scale = s
	collision_shape.scale = s

	if data.mesh:
		# A model brings its own materials.
		mesh.mesh = data.mesh
		mesh.material_override = null
		# Collide with the model's own shape (its convex hull) instead of a sphere.
		var hull := hull_for(data)
		collision_shape.shape = hull
		# Start at a random turn around the vertical axis so models don't all
		# drop in facing the same way. Model and collision turn together.
		var turn := randf() * TAU
		mesh.rotation.y = turn
		collision_shape.rotation.y = turn
		var to_body := Basis(Vector3.UP, turn).scaled(s)
		_hull_points.clear()
		for p in hull.points:
			_hull_points.append(to_body * p)
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = data.color
		mesh.material_override = material

func _integrate_forces(state: PhysicsDirectBodyState3D):
	if not landed:
		_check_landed(state)
	# Hard limit: push the fruit back up to the floor and remove downward velocity.
	# Resting fruits sit just above this limit because PlayField raises the floor's
	# collision (see PlayField.FLOOR_COLLISION_RAISE), so this never fights the solver.
	if _field == null:
		return
	var t := state.transform
	var min_y: float = _field.world_floor_y() + _bottom_depth(t.basis)
	# A fruit hitting the floor fast dips into it for one step; the solver then
	# pushes it out and bounces it. Clamping that would cancel the bounce, so
	# leave shallow fast impacts to the solver.
	var impact := state.linear_velocity.y < -IMPACT_SPEED and t.origin.y > min_y - MAX_IMPACT_DIP
	if t.origin.y < min_y and not impact:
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

## How far the fruit reaches from its center in any direction: the radius of a
## sphere that always contains it, whichever way it is turned. Used to keep it
## inside the walls.
func get_radius() -> float:
	return radius_for(data)

## World height of the fruit's highest point.
func top_y() -> float:
	if _hull_points.is_empty():
		return global_position.y + get_diameter() * 0.5  # Sphere.
	var b := global_basis
	var top := -INF
	for p in _hull_points:
		top = maxf(top, (b * p).y)
	return global_position.y + top

## How far below its center the fruit's lowest point is, when turned by `basis`.
func _bottom_depth(basis: Basis) -> float:
	if _hull_points.is_empty():
		return get_diameter() * 0.5  # Sphere: the same whichever way it is turned.
	var depth := -INF
	for p in _hull_points:
		depth = maxf(depth, -(basis * p).y)
	return depth

## Collision hull of a fruit's model, 1 unit across like the model, or null if
## the fruit has no model.
static func hull_for(fruit_data: FruitData) -> ConvexPolygonShape3D:
	if fruit_data == null or fruit_data.mesh == null:
		return null
	if fruit_data.hull:
		return fruit_data.hull  # Baked ahead of time: no work during play.
	if not _hull_cache.has(fruit_data.mesh):
		# Not baked: work it out now. This takes 0.1-0.4 s for a detailed model,
		# so the game stalls the first time this fruit appears.
		_hull_cache[fruit_data.mesh] = make_hull(fruit_data.mesh)
	return _hull_cache[fruit_data.mesh]

## Works out the collision hull for a model: its convex hull, simplified to
## far fewer points (visually the same at fruit size). Slow; see hull_for.
static func make_hull(model: Mesh) -> ConvexPolygonShape3D:
	return model.create_convex_shape(true, true)

## See-through copies of `model`'s materials, one per surface, made once and
## shared: for showing a fruit faded (the next-fruit ghost). The renderer can't
## fade a whole object, so it needs its own materials.
static func see_through_materials(model: Mesh) -> Array:
	if not _see_through_cache.has(model):
		var copies := []
		for i in model.get_surface_count():
			var original := model.surface_get_material(i) as BaseMaterial3D
			var copy: BaseMaterial3D = original.duplicate() if original else StandardMaterial3D.new()
			make_see_through(copy)
			# Draw the surfaces in order, body (surface 0) first, so details lying
			# on it (seeds, leaves) are drawn over it rather than under it.
			copy.render_priority = i
			copies.append(copy)
		_see_through_cache[model] = copies
	return _see_through_cache[model]

## Lets `material` fade with its albedo colour's alpha.
static func make_see_through(material: BaseMaterial3D):
	# The depth pre-pass hides the fruit's own back and inner parts, so it fades
	# as one solid shape.
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS

## Radius of a sphere that contains the fruit however it is turned (see get_radius).
static func radius_for(fruit_data: FruitData) -> float:
	var d := diameter_for(fruit_data)
	var hull := hull_for(fruit_data)
	if hull == null:
		return d * 0.5
	var furthest := 0.0
	for p in hull.points:
		furthest = maxf(furthest, p.length())
	return d * furthest

## Height of the fruit's center above the surface it stands on, when upright
## (as it is dropped): how far below the center its lowest point is.
static func rest_height_for(fruit_data: FruitData) -> float:
	var d := diameter_for(fruit_data)
	var hull := hull_for(fruit_data)
	if hull == null:
		return d * 0.5
	var lowest := INF
	for p in hull.points:
		lowest = minf(lowest, p.y)
	return d * -lowest
