extends Node3D
## The first time a material is drawn, the graphics driver has to prepare it,
## which can drop a frame or two. Draw the opening fruit under the floor
## first, then prepare later merges in the background once per session.

## Still in the camera's view, so the models are really drawn, but the floor
## hides them.
const DEPTH := 0.3
static var _warmed := false

func _ready():
	if _warmed:
		queue_free()
		return
	var field := PlayField.find(get_tree())
	var spot := Vector3.ZERO
	if field:
		spot = Vector3(field.global_position.x, field.world_floor_y() - DEPTH, field.global_position.z)
	var fruits := Fruit.CATALOG.fruits
	var opening := mini(FruitPicker.BAGS[0].size(), fruits.size())
	for i in opening:
		_prepare(fruits[i], spot)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for child in get_children():
		child.queue_free()
	if OS.has_feature("web"):
		# The other fruit reuse these shaders. The replay camera has also
		# completed its initial readback by this second draw.
		_warmed = true
		JavaScriptBridge.eval("window.cartfulReady?.()", true)
		queue_free()
		return
	for i in range(opening, fruits.size()):
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_prepare(fruits[i], spot)
		await RenderingServer.frame_post_draw
		for child in get_children():
			child.queue_free()
	_warmed = true
	queue_free()

func _prepare(data: FruitData, spot: Vector3):
	if data.mesh == null:
		return
	for ghost in [false, true]:
		var model := MeshInstance3D.new()
		model.set_layer_mask_value(Fruit.BOUNCE_LAYER, true)
		model.mesh = data.mesh
		if ghost:
			var materials := Fruit.see_through_materials(data.mesh)
			for i in materials.size():
				model.set_surface_override_material(i, materials[i])
		add_child(model)
		model.global_position = spot
		model.scale = Vector3.ONE * 0.1
