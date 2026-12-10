extends Node3D
## Draws every fruit model once when the game starts, hidden just under the
## floor, then removes them. The first time a material is drawn, the graphics
## driver has to prepare it, which drops a frame or two; doing it here means
## that happens before play rather than the first time each fruit appears.
## (Collision hulls are baked ahead of time instead; see FruitData.hull.)

## How far under the floor the models are drawn. Still in the camera's view,
## so they are really drawn, but the floor hides them.
const DEPTH := 0.3

func _ready():
	var field := PlayField.find(get_tree())
	var spot := Vector3.ZERO
	if field:
		spot = Vector3(field.global_position.x, field.world_floor_y() - DEPTH, field.global_position.z)
	for data in Fruit.CATALOG.fruits:
		if data.mesh == null:
			continue
		var model := MeshInstance3D.new()
		model.mesh = data.mesh
		add_child(model)
		model.global_position = spot
		model.scale = Vector3.ONE * 0.1
	# Wait until they have been drawn, then they are no longer needed.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	queue_free()
