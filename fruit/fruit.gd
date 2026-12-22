class_name Fruit extends RigidBody3D

const GhostMaterials = preload("res://fruit/ghost_materials.gd")

## Diameter of a blueberry (size 1.0) in world units.
const BASE_DIAMETER := 0.2298928297
const PREVIEW_CAMERA_POSITION := Vector3(0, 0.9, 2.4)
const ICON_TURN := 0.6
const CATALOG: FruitCatalog = preload("res://fruit/fruit_catalog.tres")
const GROUP := &"fruits"
## FruitBounceLight illuminates both layers. The replay camera skips the ghost.
const BOUNCE_LAYER := 2
const GHOST_LAYER := 3
## The floor clamp (see _integrate_forces) lets a fruit falling faster than
## this (m/s) dip up to MAX_IMPACT_DIP below the floor, so it can bounce.
const IMPACT_SPEED := 0.5
const MAX_IMPACT_DIP := 0.15
## Fruits this close (as a share of the diameter) count as touching for a
## merge. Both hulls can sit inside the visible surface, so their gaps
## add up when two fruits appear to touch. Checked when a fruit settles.
const NEAR_TOUCH := 0.035

@export var data: FruitData

@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

## Set once this fruit is used up by a merge, so it can't merge twice.
var merging := false
## After overflow, collisions only move fruit. A merge would put spilled
## fruit back inside the cart.
var can_merge := true

signal touched_down

signal merged(result: Fruit)
signal cleared(at: Vector3)

## Touching a wall doesn't count: a fruit dropped right by a wall can graze it,
## or its top edge, while still falling.
var landed := false

## A contact with the box this close above the floor (or below it: a fast fruit
## dips into the floor for a step) is with the floor rather than a wall.
const FLOOR_CONTACT_HEIGHT := 0.03

var _field: PlayField

var _hull_points := PackedVector3Array()

static var _hull_cache := {}
static var _see_through_cache := {}

func _ready():
	mesh.set_layer_mask_value(BOUNCE_LAYER, true)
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

func _on_body_entered(body: Node):
	_try_merge(body as Fruit)

func _check_landed(state: PhysicsDirectBodyState3D):
	for i in state.get_contact_count():
		var on_floor := _field != null \
				and state.get_contact_local_position(i).y < _field.world_floor_y() + FLOOR_CONTACT_HEIGHT
		if on_floor or state.get_contact_collider_object(i) is Fruit:
			landed = true
			touched_down.emit.call_deferred()
			return

func _try_merge(other: Fruit) -> bool:
	if not can_merge or other == null or other == self or merging or other.merging:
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
	if not can_merge or not sleeping or merging:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision_shape.shape
	query.transform = collision_shape.global_transform
	query.margin = get_diameter() * NEAR_TOUCH
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 16):
		if _try_merge(hit.collider as Fruit):
			return

func _merge_with(other: Fruit):
	if not can_merge:
		merging = false
		other.merging = false
		return
	_wake_neighbors()
	other._wake_neighbors()
	var next: FruitData = CATALOG.next_of(data)
	if next == null:
		queue_free()
		other.queue_free()
		merged.emit(null)
		cleared.emit((global_position + other.global_position) * 0.5)
		return

	var result: Fruit = load(scene_file_path).instantiate()
	result.data = next
	result.landed = true
	get_parent().add_child(result)
	result.global_basis = merge_basis(global_position, other.global_position)

	var mid := (global_position + other.global_position) * 0.5
	if _field:
		mid.y = maxf(mid.y, _field.world_floor_y() + rest_height_for(next, result.global_basis))
		mid = _field.clamp_inside(mid, result.get_radius())
	result.global_position = mid
	result.linear_velocity = (linear_velocity + other.linear_velocity) * 0.5
	# The larger hull can reach sleeping fruits that neither original touched.
	result._wake_neighbors()

	queue_free()
	other.queue_free()
	merged.emit(result)

## Align the model's long axis (+X) with the two sources, crown toward the top.
static func merge_basis(first: Vector3, second: Vector3) -> Basis:
	var direction := second - first
	if direction.is_zero_approx():
		return Basis(Vector3.UP, randf() * TAU)
	var x := direction.normalized()
	if x.y < 0.0:
		x = -x
	var z := x.cross(Vector3.UP)
	if z.is_zero_approx():
		z = x.cross(Vector3.BACK)
	z = z.normalized()
	return Basis(x, z.cross(x), z)

## Fruits asleep on this one would stay put once it is gone, hanging in the
## air (seen with coconuts left on two watermelons that merged away): the
## physics doesn't wake bodies when what they rest on is freed.
func _wake_neighbors():
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = collision_shape.shape
	query.transform = collision_shape.global_transform
	query.margin = get_diameter() * 0.1
	query.exclude = [get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var body := hit.collider as RigidBody3D
		if body:
			body.sleeping = false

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
		mesh.mesh = data.mesh
		mesh.material_override = null
		var hull := hull_for(data)
		collision_shape.shape = hull
		# The cursor and merge logic set the body's orientation.
		var to_body := Basis.IDENTITY.scaled(s)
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
	# Resting fruits sit just above this limit because PlayField raises the
	# floor's collision (see PlayField.FLOOR_COLLISION_RAISE), so this never
	# fights the solver.
	if _field == null:
		return
	var t := state.transform
	# A fruit that spilled over the side drops to the store floor instead of
	# hovering beside the cart at its floor's height. No fruit inside the cart
	# can have its centre past the walls' widest point.
	var offset := t.origin - _field.global_position
	var outside := maxf(absf(offset.x), absf(offset.z)) > _field.half_width \
			or t.origin.y < _field.world_floor_y() - MAX_IMPACT_DIP
	var floor_y := _field.world_ground_y() if outside else _field.world_floor_y()
	var min_y: float = floor_y + _extent_along(-t.basis.transposed().y)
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

static func diameter_for(fruit_data: FruitData) -> float:
	if fruit_data == null:
		return 1.0
	return BASE_DIAMETER * pow(fruit_data.size, 1.0 / 3.0)

func get_radius() -> float:
	return radius_for(data)

## Use the rotated hull so a pineapple lying sideways raises the line less
## than an upright one. The hull points already include scale and facing.
func world_top_y() -> float:
	return global_position.y + _extent_along(global_basis.transposed().y)

func _extent_along(local_direction: Vector3) -> float:
	if _hull_points.is_empty():
		return get_diameter() * 0.5  # Sphere: the same whichever way it is turned.
	var depth := -INF
	for p in _hull_points:
		depth = maxf(depth, local_direction.dot(p))
	return depth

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

const HULL_POINT_LIMIT := 64
const HULL_SAMPLES := 1024

## Sample the outer surface in nearly uniform directions, then fill the
## largest remaining gap between the mesh and the hull at each step.
static func make_hull(model: Mesh) -> ConvexPolygonShape3D:
	# Decorative surfaces (e.g. peach leaves) must not support other fruit.
	if model.get_meta(&"body_only_hull", false):
		var body := ArrayMesh.new()
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model.surface_get_arrays(0))
		model = body
	var hull := model.create_convex_shape(true, false)
	var vertices := hull.points
	if vertices.size() <= HULL_POINT_LIMIT:
		return hull
	var directions := PackedVector3Array()
	var supports := PackedVector3Array()
	var gaps := PackedFloat32Array()
	for i in HULL_SAMPLES:
		var y := 1.0 - 2.0 * (i + 0.5) / HULL_SAMPLES
		var radius := sqrt(1.0 - y * y)
		var angle := i * PI * (3.0 - sqrt(5.0))
		var dir := Vector3(radius * cos(angle), y, radius * sin(angle))
		var best := vertices[0]
		for v in vertices:
			if dir.dot(v) > dir.dot(best):
				best = v
		directions.append(dir)
		supports.append(best)
		gaps.append(INF)
	var points := PackedVector3Array()
	var next := 0
	while points.size() < HULL_POINT_LIMIT:
		var point := supports[next]
		points.append(point)
		var largest := 0.000001
		next = -1
		for i in HULL_SAMPLES:
			gaps[i] = minf(gaps[i], directions[i].dot(supports[i] - point))
			if gaps[i] > largest:
				largest = gaps[i]
				next = i
		if next == -1:
			break
	hull.points = points
	return hull

## The renderer can't fade a whole object, so a see-through fruit needs its own
## materials.
static func see_through_materials(model: Mesh) -> Array:
	if model.has_meta(&"ghost_materials"):
		return model.get_meta(&"ghost_materials")
	if not _see_through_cache.has(model):
		_see_through_cache[model] = GhostMaterials.build(model)
	return _see_through_cache[model]

static func radius_for(fruit_data: FruitData) -> float:
	var d := diameter_for(fruit_data)
	var hull := hull_for(fruit_data)
	if hull == null:
		return d * 0.5
	var furthest := 0.0
	for p in hull.points:
		furthest = maxf(furthest, p.length())
	return d * furthest

## The models lie on their side, long way along +X; a quarter turn about Z
## stands an upright fruit on end, crown up.
static func drop_tilt_for(fruit_data: FruitData) -> float:
	return PI / 2 if fruit_data and fruit_data.drop_upright else 0.0

static func drop_basis_for(fruit_data: FruitData) -> Basis:
	return Basis(Vector3.BACK, drop_tilt_for(fruit_data))

## Shared by the icon renderer and the flight out of the queue so the fruit
## starts at its pictured size, including room for tips and leaves.
static func icon_scale_for(fruit_data: FruitData) -> float:
	if fruit_data.drop_upright:
		return 0.72
	match fruit_data.fruit_name:
		"lemon":
			return 0.78
		"strawberry":
			return 0.93
	return 1.0

static func icon_basis_for(fruit_data: FruitData) -> Basis:
	var pose := Basis(Vector3.UP, ICON_TURN) * drop_basis_for(fruit_data)
	if fruit_data.fruit_name == "coconut" and not fruit_data.drop_upright:
		pose = Basis(Vector3.RIGHT, 0.75) * pose
	return pose

## The sideways reach determines how much clearance the fruit needs from the walls.
static func drop_half_width_for(fruit_data: FruitData) -> float:
	var d := diameter_for(fruit_data)
	var hull := hull_for(fruit_data)
	if hull == null:
		return d * 0.5
	var turn := drop_basis_for(fruit_data)
	var furthest := 0.0
	for p in hull.points:
		var q := turn * p
		furthest = maxf(furthest, Vector2(q.x, q.z).length())
	return d * furthest

static func rest_height_for(fruit_data: FruitData, turn := Basis.IDENTITY) -> float:
	var d := diameter_for(fruit_data)
	var hull := hull_for(fruit_data)
	if hull == null:
		return d * 0.5
	var lowest := INF
	for p in hull.points:
		lowest = minf(lowest, (turn * p).y)
	return d * -lowest
