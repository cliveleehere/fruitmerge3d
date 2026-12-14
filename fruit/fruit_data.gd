class_name FruitData
extends Resource

@export var fruit_name: String
@export var color: Color
## Volume relative to the smallest fruit: the diameter is Fruit.BASE_DIAMETER
## times the cube root of this. Each fruit in the catalog is 1.622x the one
## before (1.175x wider), so a merge makes a fruit a little smaller than the two
## it replaces.
@export var size: float = 1.0
## Shrinks (or grows) the fruit from the size its catalog step gives it, for
## models whose spikes or crown make them look bigger than their neighbours in
## the catalog. Applied to everything sized from the diameter: the model, its
## collision and the ghost.
@export var model_scale: float = 1.0
## Optional 3D model, 1 unit across and centered on the origin (like the default
## sphere, so the fruit's scaling and sphere collision fit it). When empty, the
## fruit is drawn as a sphere in `color`. `color` is still used for the ghost.
@export var mesh: Mesh
## Collision shape for `mesh`: its convex hull, baked ahead of time by
## fruit/models/bake_hulls.gd, because working it out during play stalls the
## game for a fraction of a second the first time each fruit appears. Rebake
## after changing a model. When empty, the hull is worked out on first use.
@export var hull: ConvexPolygonShape3D
## Physics mass. Heavier fruits push lighter ones around more. Set to the cube
## root of size, so it grows only as fast as the fruit's width (1.175x per
## step): small fruits can still shove big ones. Keep the heaviest
## fruit within about 32x the lightest: the physics solver can't keep very light
## fruits from being pushed into very heavy ones resting on them (at 1000x, a
## watermelon swallowed whole blueberries in testing).
@export var mass: float = 1.0
## Dropped (and shown in the queue and on the line) standing on end, for long
## fruits whose models lie on their side (they roll and settle better that
## way): upright, they take up less room across the cart, so the drop line can
## go closer to the walls.
@export var drop_upright := false
