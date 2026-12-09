class_name FruitData
extends Resource

@export var fruit_name: String
@export var color: Color
@export var size: float = 1.0
## Optional 3D model, 1 unit across and centered on the origin (like the default
## sphere, so the fruit's scaling and sphere collision fit it). When empty, the
## fruit is drawn as a sphere in `color`. `color` is still used for the ghost.
@export var mesh: Mesh
