@tool
class_name PlayField
extends StaticBody3D
## The box the fruits are dropped into. Single source of truth for its size:
## lays out the floor and wall meshes and collision from the values below
## (also in the editor), and gives other scripts the field's measurements.
## Assumes the node is not rotated or scaled.

const GROUP := &"play_field"
## How far the floor's collision sits above the floor surface. It must be a bit
## more than Jolt's penetration_slop (0.002, in Project Settings) so resting fruits
## sit just above the floor: then Fruit's hard floor clamp never fights the physics
## solver, which would otherwise stop resting fruits from ever falling asleep.
const FLOOR_COLLISION_RAISE := 0.0025
## Thickness of the collision slabs, placed outside the play area.
const WALL_THICKNESS := 0.2

## Half the inside width of the box: walls stand at +-half_width on x and z.
@export var half_width := 1.0:
	set(value):
		half_width = maxf(value, 0.01)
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

static func find(tree: SceneTree) -> PlayField:
	return tree.get_first_node_in_group(GROUP) as PlayField

func _enter_tree():
	# Join the group before anyone's _ready runs, so they can find us.
	add_to_group(GROUP)

## Seconds between re-checks of the editor warning.
const _WARNING_CHECK_INTERVAL := 0.5
var _since_warning_check := 0.0

func _ready():
	_layout()
	# Re-check the configuration warning in the editor only; the game doesn't need it.
	set_process(Engine.is_editor_hint())

func _process(delta):
	_since_warning_check += delta
	if _since_warning_check >= _WARNING_CHECK_INTERVAL:
		_since_warning_check = 0.0
		update_configuration_warnings()

## Shown in the editor (warning icon on this node) when a wall, the floor or a
## collision shape was moved or resized directly instead of through the settings.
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
		"The box's walls, floor or collision don't match this node's settings. " +
		"Resize the box with half_width, height and floor_y instead: the nodes are " +
		"reset to match them whenever the scene loads or a setting changes.\n" +
		"\n".join(problems)])

## World-space height of the floor surface.
func world_floor_y() -> float:
	return global_position.y + floor_y

## `pos` with x and z moved inside the walls, far enough for a sphere of
## `radius` to fit. y is left unchanged.
func clamp_inside(pos: Vector3, radius: float) -> Vector3:
	var limit := maxf(half_width - radius, 0.0)
	var c := global_position
	return Vector3(
		clampf(pos.x, c.x - limit, c.x + limit),
		pos.y,
		clampf(pos.z, c.z - limit, c.z + limit))

## Where every part of the box should be, from the settings: a list of
## [node path, property path, value]. Used both to lay the box out and to
## check it for the editor warning, so the two can never disagree.
func _expected_layout() -> Array:
	var w := half_width
	var t := WALL_THICKNESS
	var mid_y := floor_y + height * 0.5
	var outer := 2.0 * (w + t)  # Collision slabs overlap at the corners.
	var wall_size := Vector2(height, 2.0 * w)  # Wall planes are rotated: their x side is vertical.
	var cx := w + t * 0.5  # Collision slabs sit outside the walls.
	return [
		["MeshFloor", "mesh:size", Vector2(2.0 * w, 2.0 * w)],
		["MeshFloor", "position", Vector3(0, floor_y, 0)],
		["WallPosX", "mesh:size", wall_size],
		["WallPosX", "position", Vector3(w, mid_y, 0)],
		["WallNegX", "mesh:size", wall_size],
		["WallNegX", "position", Vector3(-w, mid_y, 0)],
		["WallPosZ", "mesh:size", wall_size],
		["WallPosZ", "position", Vector3(0, mid_y, w)],
		["WallNegZ", "mesh:size", wall_size],
		["WallNegZ", "position", Vector3(0, mid_y, -w)],
		["FloorCollision", "shape:size", Vector3(outer, t, outer)],
		["FloorCollision", "position", Vector3(0, floor_y - t * 0.5 + FLOOR_COLLISION_RAISE, 0)],
		["WallCollisionPosX", "shape:size", Vector3(t, height, outer)],
		["WallCollisionPosX", "position", Vector3(cx, mid_y, 0)],
		["WallCollisionNegX", "shape:size", Vector3(t, height, outer)],
		["WallCollisionNegX", "position", Vector3(-cx, mid_y, 0)],
		["WallCollisionPosZ", "shape:size", Vector3(outer, height, t)],
		["WallCollisionPosZ", "position", Vector3(0, mid_y, cx)],
		["WallCollisionNegZ", "shape:size", Vector3(outer, height, t)],
		["WallCollisionNegZ", "position", Vector3(0, mid_y, -cx)],
	]

func _layout():
	if not is_node_ready():
		return
	for entry in _expected_layout():
		var node := get_node_or_null(entry[0])
		if node:
			node.set_indexed(entry[1], entry[2])
	update_configuration_warnings()
