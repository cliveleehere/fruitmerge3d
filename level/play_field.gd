@tool
class_name PlayField
extends StaticBody3D
## Single source of truth for the box's size. Assumes the node is not rotated
## or scaled.
##
## The box is a shopping cart: wire walls leaning in a little towards the
## bottom, on a frame with four casters, with a handle on one side. The cart's
## look is built in code, not saved in the scene, so it always matches the
## settings; the scene holds only the collision shapes.

const GROUP := &"play_field"
## How far the floor's collision sits above the floor surface. It must be a bit
## more than Jolt's penetration_slop (0.002, in Project Settings) so resting fruits
## sit just above the floor: then Fruit's hard floor clamp never fights the physics
## solver, which would otherwise stop resting fruits from ever falling asleep.
const FLOOR_COLLISION_RAISE := 0.0025
const WALL_THICKNESS := 0.2
const WIRE_SHADER := preload("res://level/cart_wire.gdshader")

## Half the inside width of the box at the top: walls stand at +-half_width on
## x and z there.
@export var half_width := 1.0:
	set(value):
		half_width = maxf(value, 0.01)
		_layout()
## Half the inside width at the floor: less than half_width tapers the box like
## a shopping cart. Twice this must still fit the largest fruit, or it can't
## reach the floor.
@export var bottom_half_width := 1.0:
	set(value):
		bottom_half_width = maxf(value, 0.01)
		_layout()
## Height of the walls. Fruits are dropped from this height above the floor.
@export var height := 4.0:
	set(value):
		height = maxf(value, 0.01)
		_layout()
## Height of the floor surface, relative to this node.
@export var floor_y := 0.0:
	set(value):
		floor_y = value
		_layout()
## How far the cart's floor is above the ground its wheels stand on.
@export var ground_clearance := 0.6:
	set(value):
		ground_clearance = maxf(value, 0.1)
		_layout()
## Which side the handle is on: the starting camera looks from +x and +z, so
## a handle there is in view as the game starts.
@export_enum("+x", "-x", "+z", "-z") var handle_side := 2:
	set(value):
		handle_side = value
		_layout()

static func find(tree: SceneTree) -> PlayField:
	return tree.get_first_node_in_group(GROUP) as PlayField

func _enter_tree():
	# Join the group before anyone's _ready runs, so they can find us.
	add_to_group(GROUP)

const _WARNING_CHECK_INTERVAL := 0.5
var _since_warning_check := 0.0
var _cart: Node3D

func _ready():
	_layout()
	# Re-check the configuration warning in the editor only; the game doesn't need it.
	set_process(Engine.is_editor_hint())

func _process(delta):
	_since_warning_check += delta
	if _since_warning_check >= _WARNING_CHECK_INTERVAL:
		_since_warning_check = 0.0
		update_configuration_warnings()

func _get_configuration_warnings() -> PackedStringArray:
	if not is_node_ready():
		return PackedStringArray()
	var problems := PackedStringArray()
	for entry in _expected_layout():
		var node := get_node_or_null(entry[0])
		if node == null:
			var missing := "- %s is missing" % entry[0]
			if not missing in problems:  # Each node has several entries; report it once.
				problems.append(missing)
			continue
		var actual = node.get_indexed(entry[1])
		if actual == null or not actual.is_equal_approx(entry[2]):
			problems.append("- %s %s is %s, expected %s" % [entry[0], entry[1], actual, entry[2]])
	if problems.is_empty():
		return PackedStringArray()
	return PackedStringArray([
		"The box's collision doesn't match this node's settings. " +
		"Resize the box with its settings instead: the shapes are " +
		"reset to match them whenever the scene loads or a setting changes.\n" +
		"\n".join(problems)])

func world_floor_y() -> float:
	return global_position.y + floor_y

func world_ground_y() -> float:
	return world_floor_y() - ground_clearance

## Inside half-width at world height `y`, along the leaning walls; the top
## width above the walls.
func half_width_at(y: float) -> float:
	var t := clampf((y - world_floor_y()) / height, 0.0, 1.0)
	return lerpf(bottom_half_width, half_width, t)

## Checked at the sphere's lowest point, where the leaning walls are closest,
## and with the clearance a sphere needs against a leaning wall.
func clamp_inside(pos: Vector3, radius: float) -> Vector3:
	var lean := atan((half_width - bottom_half_width) / height)
	var limit := maxf(half_width_at(pos.y - radius) - radius / cos(lean), 0.0)
	var c := global_position
	return Vector3(
		clampf(pos.x, c.x - limit, c.x + limit),
		pos.y,
		clampf(pos.z, c.z - limit, c.z + limit))

## Used both to lay the box out and to check it for the editor warning, so the
## two can never disagree.
func _expected_layout() -> Array:
	var t := WALL_THICKNESS
	var outer := 2.0 * (half_width + t)  # Collision slabs overlap at the corners.
	var spread := half_width - bottom_half_width
	var lean := atan(spread / height)
	# A little longer than the wall, reaching down past the floor, so no gap
	# opens at the bottom corner as the slab leans.
	var length := sqrt(height * height + spread * spread) + t
	var center_height := floor_y + height * 0.5 - t * 0.5 * (sin(lean) + cos(lean))
	var center_out := (half_width + bottom_half_width) * 0.5 - t * 0.5 * sin(lean) + t * 0.5 * cos(lean)
	var layout := [
		["FloorCollision", "shape:size", Vector3(outer, t, outer)],
		["FloorCollision", "position", Vector3(0, floor_y - t * 0.5 + FLOOR_COLLISION_RAISE, 0)],
	]
	for side in [["PosX", Vector3.RIGHT], ["NegX", Vector3.LEFT], ["PosZ", Vector3.BACK], ["NegZ", Vector3.FORWARD]]:
		var outward: Vector3 = side[1]
		var along_x := absf(outward.x) > 0.5
		# Tilted so its top leans outward, over the wider top of the box.
		var axis := outward.cross(Vector3.UP).normalized()
		var tilt := Basis(axis, -lean)
		var size := Vector3(t, length, outer) if along_x else Vector3(outer, length, t)
		layout.append(["WallCollision" + side[0], "shape:size", size])
		layout.append(["WallCollision" + side[0], "transform", Transform3D(tilt, outward * center_out + Vector3.UP * center_height)])
	return layout

func _layout():
	if not is_node_ready():
		return
	for entry in _expected_layout():
		var node := get_node_or_null(entry[0])
		if node:
			node.set_indexed(entry[1], entry[2])
	_build_cart()
	update_configuration_warnings()

## Rebuilt from scratch on every change. Not given an owner, so it is never
## saved into the scene.
func _build_cart():
	if _cart:
		_cart.free()
	_cart = Node3D.new()
	_cart.name = "Cart"
	add_child(_cart)
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.82, 0.84, 0.88)
	chrome.roughness = 0.25
	chrome.metallic_specular = 0.8
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.13, 0.13, 0.15)
	rubber.roughness = 0.9
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color(0.85, 0.16, 0.14)
	grip.roughness = 0.45

	var top := floor_y + height
	var b := bottom_half_width
	var w := half_width
	var corners_bottom: Array[Vector3] = []
	var corners_top: Array[Vector3] = []
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners_bottom.append(Vector3(corner.x * b, floor_y, corner.y * b))
		corners_top.append(Vector3(corner.x * w, top, corner.y * w))

	# One mesh per panel, so the see-through panels are sorted back to front.
	var wire := ShaderMaterial.new()
	wire.shader = WIRE_SHADER
	wire.set_shader_parameter("cart_center", global_transform * Vector3(0, floor_y + height * 0.5, 0))
	wire.set_shader_parameter("fade_range", Vector2(w, height * 0.5).length())
	wire.set_shader_parameter("floor_y", world_floor_y())
	wire.set_shader_parameter("wall_height", height)
	for i in 4:
		var j := (i + 1) % 4
		_add_wall([corners_bottom[i], corners_bottom[j], corners_top[j], corners_top[i]], wire)
	_add_wall(corners_bottom, wire)

	const TUBE := 0.025
	for i in 4:
		var j := (i + 1) % 4
		_tube(corners_top[i], corners_top[j], TUBE * 1.3, chrome)
		_tube(corners_bottom[i], corners_bottom[j], TUBE, chrome)
		_tube(corners_bottom[i], corners_top[i], TUBE, chrome)

	# The frame: a leg down from each bottom corner to a rail along each side,
	# and a caster under each end of the rails.
	const WHEEL_RADIUS := 0.14
	const WHEEL_HALF_WIDTH := 0.06
	var ground := floor_y - ground_clearance
	var rail_y := ground + WHEEL_RADIUS * 2.0 + 0.1
	# Right under the basket's corners: tucked in under the floor, the camera,
	# looking down, couldn't see them.
	for x in [-b, b]:
		_tube(Vector3(x, rail_y, -b), Vector3(x, rail_y, b), TUBE * 1.2, chrome)
		for z in [-b, b]:
			_tube(Vector3(x, rail_y, z), Vector3(signf(x) * b, floor_y, signf(z) * b), TUBE, chrome)
			var hub := Vector3(x, ground + WHEEL_RADIUS, z)
			_tube(hub + Vector3.UP * WHEEL_RADIUS * 0.6, Vector3(x, rail_y, z), TUBE * 1.3, chrome)
			_tube(hub - Vector3.RIGHT * WHEEL_HALF_WIDTH, hub + Vector3.RIGHT * WHEEL_HALF_WIDTH, WHEEL_RADIUS, rubber)
			_tube(hub - Vector3.RIGHT * WHEEL_HALF_WIDTH * 1.15, hub + Vector3.RIGHT * WHEEL_HALF_WIDTH * 1.15, WHEEL_RADIUS * 0.4, chrome)

	# The handle: two arms leaning out and up from the top corners of one side,
	# and a bar between them with a coloured grip.
	var outward: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][handle_side]
	var across := outward.cross(Vector3.UP)
	var reach := outward * 0.28 + Vector3.UP * 0.12
	var ends: Array[Vector3] = []
	for s in [-1.0, 1.0]:
		var root: Vector3 = outward * w + across * s * w * 0.9 + Vector3.UP * top
		ends.append(root + reach)
		_tube(root, root + reach, TUBE * 1.2, chrome)
	_tube(ends[0], ends[1], TUBE * 1.3, chrome)
	_tube(ends[0].lerp(ends[1], 0.12), ends[0].lerp(ends[1], 0.88), TUBE * 2.0, grip)

## A panel through the four `corners`, going round its edge. Faces the inside
## of the cart, so back-face culling hides it whenever it is between the
## camera and the fruit.
func _add_wall(corners: Array, material: Material):
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0, floor_y + height * 0.5, 0)
	var middle: Vector3 = (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
	var inward := center - middle
	for tri in [[0, 1, 2], [0, 2, 3]]:
		var a: Vector3 = corners[tri[0]]
		var b: Vector3 = corners[tri[1]]
		var c: Vector3 = corners[tri[2]]
		# Front faces wind clockwise.
		if (c - a).cross(b - a).dot(inward) < 0.0:
			var swap := b
			b = c
			c = swap
		tool.add_vertex(a)
		tool.add_vertex(b)
		tool.add_vertex(c)
	tool.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cart.add_child(instance)

func _tube(from: Vector3, to: Vector3, radius: float, material: Material):
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 12
	mesh.rings = 0
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var up := (to - from).normalized()
	var side := (Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).cross(up).normalized()
	instance.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
	_cart.add_child(instance)
