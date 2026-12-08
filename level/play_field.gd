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

func _ready():
	_layout()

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

func _layout():
	if not is_node_ready():
		return
	var w := half_width
	var t := WALL_THICKNESS
	var mid_y := floor_y + height * 0.5
	var outer := 2.0 * (w + t)  # Collision slabs overlap at the corners.

	$MeshFloor.mesh.size = Vector2(2.0 * w, 2.0 * w)
	$MeshFloor.position = Vector3(0, floor_y, 0)
	# All four walls share one PlaneMesh; its x side is the vertical one.
	$WallPosX.mesh.size = Vector2(height, 2.0 * w)
	$WallPosX.position = Vector3(w, mid_y, 0)
	$WallNegX.position = Vector3(-w, mid_y, 0)
	$WallPosZ.position = Vector3(0, mid_y, w)
	$WallNegZ.position = Vector3(0, mid_y, -w)

	$FloorCollision.shape.size = Vector3(outer, t, outer)
	$FloorCollision.position = Vector3(0, floor_y - t * 0.5 + FLOOR_COLLISION_RAISE, 0)
	# The two x walls share one shape, as do the two z walls.
	$WallCollisionPosX.shape.size = Vector3(t, height, outer)
	$WallCollisionPosX.position = Vector3(w + t * 0.5, mid_y, 0)
	$WallCollisionNegX.position = Vector3(-(w + t * 0.5), mid_y, 0)
	$WallCollisionPosZ.shape.size = Vector3(outer, height, t)
	$WallCollisionPosZ.position = Vector3(0, mid_y, w + t * 0.5)
	$WallCollisionNegZ.position = Vector3(0, mid_y, -(w + t * 0.5))
