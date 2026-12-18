@tool
class_name PlayField
extends StaticBody3D
## Single source of truth for the box's size. Assumes the node is not rotated
## or scaled.
##
## The box is a folding shopping cart: an opaque fabric bag leaning in a little
## towards the bottom, in a wire-grid frame on four twin casters, with a
## U-shaped handle on one side. Desktop and Web exports save the generated
## cart and collision shapes. The editable scene rebuilds them from settings.
##
## Opaque walls would hide the fruit, so a side fades out while it stands
## between the camera and the fruit (see cart_fade.gdshaderinc); its top rim and
## corner posts only turn see-through.

const GROUP := &"play_field"
## How far the floor's collision sits above the floor surface. It must be a bit
## more than Jolt's penetration_slop (0.002, in Project Settings) so resting fruits
## sit just above the floor: then Fruit's hard floor clamp never fights the physics
## solver, which would otherwise stop resting fruits from ever falling asleep.
const FLOOR_COLLISION_RAISE := 0.0025
const WALL_THICKNESS := 0.2
## The walls' collision ends in a round, frictionless rim instead of the slabs'
## flat tops, which fruit could rest on (out past the thin visible rim, so it
## looked like it floated) and hold the pile up with. On a round top there is no
## resting place: a fruit always slides off one side or the other.
const RIM_RADIUS := WALL_THICKNESS * 0.5
var _side_shader: Shader
var _frame_shader: Shader
## How see-through the top rim, corner posts and handle get while in the way: not
## fully, so the cart keeps its outline.
const FRAME_HIDDEN_ALPHA := 0.2
const WEB_OUTLINE_PRIORITY := 10
const FABRIC_COLOR := Color(0.74, 0.75, 0.77)
const FRAME_COLOR := Color(0.09, 0.09, 0.1)
## How far past a side's plane the camera must go before the side starts to
## fade, or back before it returns, so it doesn't flicker when seen edge-on.
const FADE_HYSTERESIS := 0.05
var _floor_shader: Shader
var _wire_mask: Texture2D
const TUBE := 0.022
const WIRE := 0.012
## Out from the fabric, so the frame doesn't cut into it.
const FRAME_OUT := 0.03
const GRID_COLUMNS := 4
const GRID_ROWS := 5
## How dark the fake wire shadows on the fabric are. Strong enough to read as
## a scale against the fruit, faint enough not to look like more wires.
const WIRE_SHADOW_STRENGTH := 0.3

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
## a handle on -x or -z rises behind the cart as the game starts, in view
## without crossing the fruit.
@export_enum("+x", "-x", "+z", "-z") var handle_side := 3:
	set(value):
		handle_side = value
		_layout()
## Seconds a side takes to fade out when it gets between the camera and the
## fruit. The fabric fades in the first half and the wires in the second, so
## the wires stay in view for a moment as the camera turns.
@export var side_fade_time := 1.2
## Seconds a side takes to come back once it is out of the way: wires first,
## then fabric. Quicker than fading out, so the cart is whole again soon.
@export var side_fade_in_time := 0.4
## Seconds the whole cart stays solid as a game starts before the sides in the
## way fade out, so the player sees that it is a cart.
@export var start_hold_time := 0.6

static func find(tree: SceneTree) -> PlayField:
	return tree.get_first_node_in_group(GROUP) as PlayField

func _enter_tree():
	# Join the group before anyone's _ready runs, so they can find us.
	add_to_group(GROUP)

const _WARNING_CHECK_INTERVAL := 0.5
var _since_warning_check := 0.0
var _cart: Node3D
## Only populated in baked exports. Keep the same material references
## as the packed meshes so the camera can still fade each side independently.
@export_storage var baked_fades: Dictionary = {}
## Per side: its plane, its fabric and wire materials, how far it has faded in,
## and whether it is fading out.
var _sides: Array[Dictionary] = []
## Per corner post: its material and the indices of the two sides beside it.
var _posts: Array[Dictionary] = []
var _handle_materials: Array[ShaderMaterial] = []
var _handle_side_index := 0
## The handle's collision, added to Rim by _handle_tube().
var _handle_shapes: Array[CollisionShape3D] = []
var _start_hold_left := 0.0
var _last_eye := Vector3.INF
var _fading := false

func _ready():
	if baked_fades.is_empty():
		_layout()
	else:
		_cart = $Cart
		_sides.assign(baked_fades.sides.duplicate(true))
		_posts.assign(baked_fades.posts)
		_handle_materials.assign(baked_fades.handle_materials)
		_handle_side_index = baked_fades.handle_side
		_start_hold_left = start_hold_time
	# After the cameras have moved this frame: the side shader recognises the
	# game's camera by the position passed to it.
	process_priority = 100

func _process(delta):
	if Engine.is_editor_hint():
		# The configuration warning is for the editor only; the game doesn't need it.
		_since_warning_check += delta
		if _since_warning_check >= _WARNING_CHECK_INTERVAL:
			_since_warning_check = 0.0
			update_configuration_warnings()
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var moved := eye != _last_eye
	var holding := _start_hold_left > 0.0
	_start_hold_left = maxf(0.0, _start_hold_left - delta)
	var hold_ended := holding and _start_hold_left == 0.0
	if not moved and not _fading and not hold_ended:
		return
	# Scene reloads can reuse the previous game's baked materials.
	var first_frame := _last_eye == Vector3.INF
	_last_eye = eye
	_fading = false
	var alpha_changed := false
	for side in _sides:
		var outside: float = (eye - side.point).dot(side.normal)
		if side.hiding:
			side.hiding = outside > -FADE_HYSTERESIS
		else:
			side.hiding = outside > FADE_HYSTERESIS
		var target := 0.0 if side.hiding and _start_hold_left <= 0.0 else 1.0
		var fade_time := side_fade_time if target < side.alpha else side_fade_in_time
		var previous: float = side.alpha
		side.alpha = move_toward(previous, target, delta / maxf(fade_time, 0.001))
		if side.alpha != target:
			_fading = true
		var fabric: ShaderMaterial = side.fabric
		var wires: ShaderMaterial = side.wires
		var rim: ShaderMaterial = side.rim
		if moved:
			fabric.set_shader_parameter("main_camera_position", eye)
			wires.set_shader_parameter("main_camera_position", eye)
			rim.set_shader_parameter("main_camera_position", eye)
		if previous == side.alpha and not first_frame:
			continue
		alpha_changed = true
		fabric.set_shader_parameter("main_alpha", clampf(side.alpha * 2.0 - 1.0, 0.0, 1.0))
		wires.set_shader_parameter("main_alpha", clampf(side.alpha * 2.0, 0.0, 1.0))
		# Over the whole fade time, so the frame changes slowly.
		rim.set_shader_parameter("main_alpha", lerpf(FRAME_HIDDEN_ALPHA, 1.0, side.alpha))
	for post in _posts:
		var material: ShaderMaterial = post.material
		if moved:
			material.set_shader_parameter("main_camera_position", eye)
		if alpha_changed:
			var shown := maxf(_sides[post.sides[0]].alpha, _sides[post.sides[1]].alpha)
			material.set_shader_parameter("main_alpha", lerpf(FRAME_HIDDEN_ALPHA, 1.0, shown))
	if not _handle_materials.is_empty():
		var handle_alpha := lerpf(FRAME_HIDDEN_ALPHA, 1.0, _sides[_handle_side_index].alpha)
		for material in _handle_materials:
			if moved:
				material.set_shader_parameter("main_camera_position", eye)
			if alpha_changed:
				material.set_shader_parameter("main_alpha", handle_alpha)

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
		var matches: bool = actual != null and (is_equal_approx(actual, entry[2]) if actual is float \
				else actual.is_equal_approx(entry[2]))
		if not matches:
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
		var center := outward * center_out + Vector3.UP * center_height
		# The slab stops a rim's radius short of the top, where the rim
		# (in its own frictionless body, Rim) takes over.
		var up := tilt * Vector3.UP
		var slab_length := length - RIM_RADIUS
		var size := Vector3(t, slab_length, outer) if along_x else Vector3(outer, slab_length, t)
		layout.append(["WallCollision" + side[0], "shape:size", size])
		layout.append(["WallCollision" + side[0], "transform", Transform3D(tilt, center - up * RIM_RADIUS * 0.5)])
		var across := tilt * outward
		var rim_basis := Basis(across, axis, across.cross(axis))
		layout.append(["Rim/RimCollision" + side[0], "transform", Transform3D(rim_basis, center + up * (length * 0.5 - RIM_RADIUS))])
	layout.append(["Rim/RimCollisionPosX", "shape:radius", RIM_RADIUS])
	layout.append(["Rim/RimCollisionPosX", "shape:height", outer])
	return layout

func _layout():
	if not is_node_ready() or not baked_fades.is_empty():
		return
	_load_desktop_shaders()
	_apply_layout()
	update_configuration_warnings()

func _load_desktop_shaders():
	_side_shader = load("res://level/cart_side.gdshader")
	_frame_shader = load("res://level/cart_frame.gdshader")
	_floor_shader = load("res://level/cart_floor.gdshader")

## Called on the detached level before packing. Only Web uses a wire mask.
func bake_cart(mask: Texture2D):
	_wire_mask = mask
	if mask:
		_side_shader = load("res://web/render/cart.gdshader")
		_frame_shader = _side_shader
		_floor_shader = load("res://web/render/solid.gdshader")
	else:
		_load_desktop_shaders()
	_apply_layout()
	baked_fades = {sides = _sides, posts = _posts, handle_materials = _handle_materials,
		handle_side = _handle_side_index}
	for shape in _handle_shapes:
		shape.owner = self
	_cart.owner = self

func _apply_layout():
	for entry in _expected_layout():
		var node := get_node_or_null(entry[0])
		if node:
			node.set_indexed(entry[1], entry[2])
	_build_cart()

## Rebuilt from scratch on every change. Not given an owner, so it is never
## saved into the scene.
func _build_cart():
	if _cart:
		_cart.free()
	for shape in _handle_shapes:
		shape.free()
	_handle_shapes.clear()
	_cart = Node3D.new()
	_cart.name = "Cart"
	add_child(_cart)
	_sides.clear()
	_last_eye = Vector3.INF
	_fading = false
	_start_hold_left = start_hold_time
	var frame := _plain_material(FRAME_COLOR, 0.35)
	if frame is StandardMaterial3D:
		frame.metallic_specular = 0.6

	var top := floor_y + height
	var b := bottom_half_width
	var w := half_width
	var corners_bottom: Array[Vector3] = []
	var corners_top: Array[Vector3] = []
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners_bottom.append(Vector3(corner.x * b, floor_y, corner.y * b))
		corners_top.append(Vector3(corner.x * w, top, corner.y * w))

	# Never between the camera and the fruit (it is culled from below), so it
	# can stay opaque, and the drop shadow lands on it. There are no wires under
	# it, only their shadows, as if a grid like the sides' held it up.
	var floor_material := ShaderMaterial.new()
	floor_material.shader = _floor_shader
	floor_material.set_shader_parameter("albedo", FABRIC_COLOR)
	_set_wire_shadows(floor_material, Vector2(2.0 * b, 2.0 * b), GRID_COLUMNS)
	_add_wall(corners_bottom, floor_material)

	const WHEEL_RADIUS := 0.13
	var ground := floor_y - ground_clearance
	var foot_y := ground + WHEEL_RADIUS * 2.0 + 0.1
	# The frame's corners, just outside the bag's.
	var post_bottom: Array[Vector3] = []
	var post_top: Array[Vector3] = []
	var feet: Array[Vector3] = []
	for k in 4:
		var out_k := Vector3(signf(corners_bottom[k].x), 0, signf(corners_bottom[k].z)) * FRAME_OUT
		post_bottom.append(corners_bottom[k] + out_k)
		post_top.append(corners_top[k] + out_k)
		feet.append(Vector3(post_bottom[k].x, foot_y, post_bottom[k].z))

	# Side i runs from corner i to corner i + 1; its plane, in world space, for
	# telling when it stands between the camera and the fruit.
	var planes: Array[Dictionary] = []
	var placement := global_transform if is_inside_tree() else transform
	for i in 4:
		var j := (i + 1) % 4
		var middle := (corners_bottom[i] + corners_bottom[j]) * 0.5
		var outward := Vector3(middle.x, 0, middle.z).normalized()
		planes.append({
			point = placement * ((corners_bottom[i] + corners_bottom[j] + corners_top[i] + corners_top[j]) * 0.25),
			normal = (outward * height - Vector3.UP * (w - b)).normalized(),
		})

	# The frame that holds the bag: a post down each corner to its wheels, and a
	# rim round the bag's top and bottom, joined with balls so the bends look
	# smooth. Kept in view when the sides fade, so the bag stays attached to
	# the wheels; the top rim and the posts, which can cross the fruit, only
	# turn see-through. A post is in the way only when both its sides are.
	_posts.clear()
	var rims: Array[ShaderMaterial] = []
	for k in 4:
		var next := (k + 1) % 4
		var before := (k + 3) % 4
		var post_material := _outline_material(FRAME_COLOR, 0.35, 0.6, planes[k], planes[before])
		var rim_material := _outline_material(FRAME_COLOR, 0.35, 0.6, planes[k])
		rims.append(rim_material)
		_posts.append({material = post_material, sides = [before, k]})
		_tube(post_top[k], post_bottom[k], TUBE, post_material)
		_ball(post_top[k], TUBE, post_material)
		_tube(post_top[k], post_top[next], TUBE, rim_material)
		_tube(post_bottom[k], feet[k], TUBE, frame)
		_tube(post_bottom[k], post_bottom[next], TUBE, frame)
		_tube(feet[k], feet[next], TUBE, frame)
		for joint in [post_bottom[k], feet[k]]:
			_ball(joint, TUBE, frame)

	var out: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][handle_side]
	var across := out.cross(Vector3.UP)
	## The corner on the handle (back) or far (front) side, and on side s across.
	var corner_index := func(back: bool, s: float) -> int:
		for k in 4:
			if (corners_bottom[k].dot(out) > 0.0) == back and corners_bottom[k].dot(across) * s > 0.0:
				return k
		return 0

	# Each side: its fabric and a grid of wires strung between the frame's posts
	# and rims. The two sides next to the handle side also get a diagonal from
	# the front bottom corner to the back top corner, which the handle carries
	# on from.
	var diagonals := {}
	for i in 4:
		var j := (i + 1) % 4
		var middle := (corners_bottom[i] + corners_bottom[j]) * 0.5
		var outward := Vector3(middle.x, 0, middle.z).normalized()
		var fabric := _fade_material(_side_shader, FABRIC_COLOR, 0.9, 0.5, planes[i])
		var wires := _fade_material(_side_shader, FRAME_COLOR, 0.35, 0.6, planes[i])
		var panel_size := Vector2(w + b, Vector2(height, w - b).length())
		_set_wire_shadows(fabric, panel_size, GRID_ROWS)
		_sides.append({
			point = planes[i].point,
			normal = planes[i].normal,
			fabric = fabric,
			wires = wires,
			rim = rims[i],
			alpha = 1.0,
			hiding = false,
		})
		_add_wall([corners_bottom[i], corners_bottom[j], corners_top[j], corners_top[i]], fabric)
		for column in range(1, GRID_COLUMNS + 1):
			var f := float(column) / (GRID_COLUMNS + 1)
			_tube(post_bottom[i].lerp(post_bottom[j], f), post_top[i].lerp(post_top[j], f), WIRE, wires)
		for row in range(1, GRID_ROWS + 1):
			var f := float(row) / (GRID_ROWS + 1)
			_tube(post_bottom[i].lerp(post_top[i], f), post_bottom[j].lerp(post_top[j], f), WIRE, wires)
		if absf(outward.dot(out)) < 0.5:
			var s := signf(outward.dot(across))
			var front: int = corner_index.call(false, s)
			var from := post_bottom[front]
			var to := post_top[corner_index.call(true, s)]
			_tube(from, to, TUBE, wires)
			diagonals[s] = [from, to]
			# UV x runs from corner i to corner j; the diagonal starts low at the front.
			fabric.set_shader_parameter("diagonal", 1.0 if front == i else -1.0)

	# Black wheels, rolling towards the handle. Small twin casters at the front,
	# on a swivel; a big wheel at each back corner, set back and out from the
	# frame so it clears the bag without raising the cart.
	var tyre := _plain_material(Color(0.12, 0.12, 0.13), 0.9)
	var rim := _plain_material(Color(0.05, 0.05, 0.06), 0.4)
	const CASTER_RADIUS := 0.13
	const BACK_RADIUS := 0.22
	for s: float in [-1.0, 1.0]:
		var foot := feet[corner_index.call(false, s)]
		var hub := Vector3(foot.x, ground + CASTER_RADIUS, foot.z)
		_tube(foot, hub, TUBE, frame)
		for side: float in [-1.0, 1.0]:
			_wheel(hub + across * side * 0.06, CASTER_RADIUS, 0.044, across, tyre, rim)
		_tube(hub - across * 0.09, hub + across * 0.09, TUBE * 0.7, frame)
	var axle_ends: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		var foot := feet[corner_index.call(true, s)]
		var axle := Vector3(foot.x, ground + BACK_RADIUS, foot.z) + out * 0.12
		_tube(foot, axle, TUBE, frame)
		_ball(axle, TUBE, frame)
		axle_ends.append(axle)
		_wheel(axle + across * s * 0.07, BACK_RADIUS, 0.06, across, tyre, rim)
		_tube(axle, axle + across * s * 0.11, TUBE * 0.8, frame)
	_tube(axle_ends[0], axle_ends[1], TUBE, frame)

	# The handle: carries on from the two diagonal wires past the back top
	# corners, slanting up and back, then rounds into a bar across the top with
	# a padded grip. It rises over the handle side, so it turns see-through
	# along with that side's frame.
	for i in 4:
		if planes[i].normal.dot(out) > 0.5:
			_handle_side_index = i
	var handle_frame := _outline_material(FRAME_COLOR, 0.35, 0.6, planes[_handle_side_index])
	var handle_grip := _outline_material(Color(0.24, 0.24, 0.26), 0.85, 0.5, planes[_handle_side_index])
	_handle_materials = [handle_frame, handle_grip]
	const HANDLE := TUBE * 1.3
	const BEND_RADIUS := 0.14
	const HANDLE_RISE := 0.55
	var bar_ends: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		var from: Vector3 = diagonals[s][0]
		var root: Vector3 = diagonals[s][1]
		var slant := (root - from).normalized()
		var corner := root + slant * (HANDLE_RISE / slant.y)
		var leg_end := corner - slant * BEND_RADIUS
		var bar_end := corner - across * s * BEND_RADIUS
		_ball(root, HANDLE, handle_frame)
		_handle_tube(root, leg_end, HANDLE, handle_frame)
		# A curve through the corner, from the leg into the bar.
		var previous := leg_end
		for n in range(1, 7):
			var t := n / 6.0
			var point := leg_end.lerp(corner, t).lerp(corner.lerp(bar_end, t), t)
			_ball(previous, HANDLE, handle_frame)
			_handle_tube(previous, point, HANDLE, handle_frame)
			previous = point
		_ball(bar_end, HANDLE, handle_frame)
		bar_ends.append(bar_end)
	# The bar stops at the grip rather than running through it: the frame
	# doesn't write depth (so it can turn see-through), so a bar inside the grip
	# would show its highlight through it.
	var grip_start := bar_ends[0].lerp(bar_ends[1], 0.12)
	var grip_end := bar_ends[0].lerp(bar_ends[1], 0.88)
	_handle_tube(bar_ends[0], grip_start, HANDLE, handle_frame)
	_handle_tube(grip_end, bar_ends[1], HANDLE, handle_frame)
	_handle_tube(grip_start, grip_end, HANDLE * 1.8, handle_grip)

## A wheel turning about `axis`: a tyre, a rim on each face, and spokes.
func _wheel(center: Vector3, radius: float, width: float, axis: Vector3, tyre: Material, rim: Material):
	_tube(center - axis * width * 0.5, center + axis * width * 0.5, radius, tyre, 20)
	_tube(center - axis * width * 0.55, center + axis * width * 0.55, radius * 0.72, rim, 20)
	_tube(center - axis * width * 0.6, center + axis * width * 0.6, radius * 0.18, tyre, 12)
	var up := Vector3.UP
	var forward := axis.cross(up)
	for face: float in [-1.0, 1.0]:
		var offset: Vector3 = axis * face * width * 0.58
		for n in 5:
			var angle := TAU * n / 5.0
			var spoke := (up * cos(angle) + forward * sin(angle)) * radius * 0.7
			_tube(center + offset, center + offset + spoke, radius * 0.06, tyre, 6)

func _plain_material(color: Color, roughness: float) -> Material:
	if _wire_mask:
		var solid := ShaderMaterial.new()
		solid.shader = _floor_shader
		solid.set_shader_parameter("albedo", color)
		solid.set_shader_parameter("gloss", 0.25 * (1.0 - roughness))
		return solid
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

## Lines the fabric's fake wire shadows up with the wires: a panel `size`
## metres across, with GRID_COLUMNS lines across it and `rows` up it.
func _set_wire_shadows(material: ShaderMaterial, size: Vector2, rows: int):
	if _wire_mask:
		material.set_shader_parameter("wire_mask", _wire_mask)
		return
	material.set_shader_parameter("wire_shadow_strength", WIRE_SHADOW_STRENGTH)
	material.set_shader_parameter("panel_size", size)
	material.set_shader_parameter("grid_columns", GRID_COLUMNS)
	material.set_shader_parameter("grid_rows", rows)
	material.set_shader_parameter("wire_shadow_width", WIRE * 2.5)
	material.set_shader_parameter("frame_shadow_width", TUBE * 2.5)

func _outline_material(color: Color, roughness: float, specular: float, plane: Dictionary, plane_b := {}) -> ShaderMaterial:
	var material := _fade_material(_frame_shader, color, roughness, specular, plane, plane_b)
	material.set_shader_parameter("hidden_alpha", FRAME_HIDDEN_ALPHA)
	if _wire_mask:
		# The shared shader writes depth for the wires. Draw the translucent
		# outline after the sides but before the floating fruit.
		material.render_priority = WEB_OUTLINE_PRIORITY
	return material

## A material for a part that fades when it stands between the camera and the
## fruit: outside `plane`'s side (and `plane_b`'s too, if given).
func _fade_material(shader: Shader, color: Color, roughness: float, specular: float, plane: Dictionary, plane_b := {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("albedo", color)
	material.set_shader_parameter("roughness", roughness)
	material.set_shader_parameter("specular", specular)
	material.set_shader_parameter("side_point", plane.point)
	material.set_shader_parameter("side_normal", plane.normal)
	if not plane_b.is_empty():
		material.set_shader_parameter("two_sides", true)
		material.set_shader_parameter("side_point_b", plane_b.point)
		material.set_shader_parameter("side_normal_b", plane_b.normal)
	return material

## A panel through the four `corners`, going round its edge, facing the
## inside of the cart. UV runs from (0, 0) at the first corner to (1, 0) at
## the second and (1, 1) at the third, for the wire shadows.
func _add_wall(corners: Array, material: Material):
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0, floor_y + height * 0.5, 0)
	var middle: Vector3 = (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
	var inward := center - middle
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for tri in [[0, 1, 2], [0, 2, 3]]:
		var order: Array = tri
		# Front faces wind clockwise.
		var a: Vector3 = corners[order[0]]
		if (corners[order[2]] - a).cross(corners[order[1]] - a).dot(inward) < 0.0:
			order = [tri[0], tri[2], tri[1]]
		for k in order:
			tool.set_uv(uvs[k])
			tool.add_vertex(corners[k])
	tool.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cart.add_child(instance)

## A handle tube that fruit bounces off. In Rim's body, so it is as frictionless
## as the rim: fruit slides off the handle rather than resting on it.
func _handle_tube(from: Vector3, to: Vector3, radius: float, material: Material):
	_tube(from, to, radius, material)
	var rim := get_node_or_null("Rim") as CollisionObject3D
	if rim == null:
		return
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = from.distance_to(to) + 2.0 * radius
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	var up := (to - from).normalized()
	var side := (Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).cross(up).normalized()
	shape.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
	rim.add_child(shape)
	_handle_shapes.append(shape)

func _tube(from: Vector3, to: Vector3, radius: float, material: Material, segments := 12):
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = from.distance_to(to)
	mesh.radial_segments = segments
	mesh.rings = 0
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var up := (to - from).normalized()
	var side := (Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).cross(up).normalized()
	instance.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5)
	_cart.add_child(instance)

func _ball(at: Vector3, radius: float, material: Material):
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	_cart.add_child(instance)
