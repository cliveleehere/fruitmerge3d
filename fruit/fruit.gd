class_name Fruit extends RigidBody3D

## Diameter of a blueberry (size 1.0) in world units.
const BASE_DIAMETER := 0.2298928297
const PREVIEW_CAMERA_POSITION := Vector3(0, 0.9, 2.4)
const ICON_TURN := 0.6
const CATALOG: FruitCatalog = preload("res://fruit/fruit_catalog.tres")
const GROUP := &"fruits"
## Render layer 2 receives the upward FruitBounceLight.
const BOUNCE_LAYER := 2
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
## After overflow, collisions only move fruit. A merge would put spilled
## fruit back inside the cart.
var can_merge := true

signal touched_down

signal merged(result: Fruit)
## Two of the largest fruit merged and vanished (merged's result is then null),
## where they met.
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

	var mid := (global_position + other.global_position) * 0.5
	if _field:
		mid = _field.clamp_inside(mid, result.get_radius())
		mid.y = maxf(mid.y, _field.world_floor_y() + rest_height_for(next))
	result.global_position = mid
	result.linear_velocity = (linear_velocity + other.linear_velocity) * 0.5
	# The larger hull can reach sleeping fruits that neither original touched.
	result._wake_neighbors()

	queue_free()
	other.queue_free()
	merged.emit(result)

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
		# The cursor sets the body's rotation to match the preview.
		# Only merge results start landed and get a random facing.
		var turn := randf() * TAU if landed else 0.0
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
	var min_y: float = floor_y + _bottom_depth(t.basis)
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

func _bottom_depth(basis: Basis) -> float:
	if _hull_points.is_empty():
		return get_diameter() * 0.5  # Sphere: the same whichever way it is turned.
	var depth := -INF
	for p in _hull_points:
		depth = maxf(depth, -(basis * p).y)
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

## Simplified to far fewer points: visually the same at fruit size.
static func make_hull(model: Mesh) -> ConvexPolygonShape3D:
	return model.create_convex_shape(true, true)

## The renderer can't fade a whole object, so a see-through fruit needs its own
## materials.
static func see_through_materials(model: Mesh) -> Array:
	if not _see_through_cache.has(model):
		var copies := []
		for i in model.get_surface_count():
			if OS.has_feature("web") and model.surface_get_material(i) is ShaderMaterial:
				# The Web exporter already replaced the lit surface and baked its gloss.
				var ghost := model.surface_get_material(i).duplicate() as ShaderMaterial
				ghost.shader = load("res://web/render/ghost.gdshader")
				ghost.render_priority = PlayField.WEB_OUTLINE_PRIORITY + 1 + i
				copies.append(ghost)
				continue
			var original := model.surface_get_material(i) as BaseMaterial3D
			var copy: BaseMaterial3D = original.duplicate() if original else StandardMaterial3D.new()
			make_see_through(copy)
			# StandardMaterial3D emission ignores vertex colors. Sample each
			# surface separately so leaves and seeds keep their own tint.
			if copy.vertex_color_use_as_albedo:
				var colors = model.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
				if colors != null and not colors.is_empty():
					var tint := Color(0, 0, 0, 0)
					var samples := mini(64, colors.size())
					for j in samples:
						tint += colors[floori(j * float(colors.size()) / samples)]
					copy.emission = copy.albedo_color * (tint / float(samples))
			# Draw the surfaces in order, body (surface 0) first, so details lying
			# on it (seeds, leaves) are drawn over it rather than under it.
			copy.render_priority = i
			copies.append(copy)
		_see_through_cache[model] = copies
	return _see_through_cache[model]

static func make_see_through(material: BaseMaterial3D):
	# The depth pre-pass hides the fruit's own back and inner parts, so it fades
	# as one solid shape.
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.1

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

static func icon_basis_for(fruit_data: FruitData) -> Basis:
	var pose := Basis(Vector3.UP, ICON_TURN) * drop_basis_for(fruit_data)
	if fruit_data.fruit_name == "coconut" and not fruit_data.drop_upright:
		# Tip the three eyes toward the camera.
		pose = Basis(Vector3.RIGHT, 0.75) * pose
	return pose

## How far the fruit reaches sideways from its centre as it drops, turned
## as it is dropped: the room it needs to clear the walls.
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

## How far the fruit reaches below its centre, turned by `turn`.
static func rest_height_for(fruit_data: FruitData, turn := Basis.IDENTITY) -> float:
	var d := diameter_for(fruit_data)
	var hull := hull_for(fruit_data)
	if hull == null:
		return d * 0.5
	var lowest := INF
	for p in hull.points:
		lowest = minf(lowest, (turn * p).y)
	return d * -lowest
