class_name FruitData
extends Resource

@export var fruit_name: String
@export var color: Color
## Volume relative to a blueberry. The model, collision shape and ghost
## all use Fruit.BASE_DIAMETER times the cube root of this value.
@export var size: float = 1.0
## Optional 3D model, 1 unit across and centered on the origin (like the default
## sphere, so the fruit's scaling and sphere collision fit it). When empty, the
## fruit is drawn as a sphere in `color`. `color` is still used for the ghost.
@export var mesh: Mesh
## Collision shape for `mesh`: its convex hull, baked ahead of time by
## fruit/models/bake_hulls.gd, because working it out during play stalls the
## game for a fraction of a second the first time each fruit appears. Rebake
## after changing a model. When empty, the hull is worked out on first use.
@export var hull: ConvexPolygonShape3D
## Physics mass grows independently of size by about 1.175x per catalog
## step so small fruits can still shove big ones. Keep the heaviest
## fruit within about 32x the lightest: the physics solver can't keep very light
## fruits from being pushed into very heavy ones resting on them (at 1000x, a
## watermelon swallowed whole blueberries in testing).
@export var mass: float = 1.0
## Dropped (and shown in the queue and on the line) standing on end, for long
## fruits whose models lie on their side (they roll and settle better that
## way): upright, they take up less room across the cart, so the drop line can
## go closer to the walls.
@export var drop_upright := false
