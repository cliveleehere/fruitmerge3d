extends SceneTree
## Render the boot splash with a windowed renderer, then run --import.
## <godot> --path . --quit-after 300 -s res://game/splash/make_splash.gd

const SIZE := Vector2i(720, 360)
const OUT := "res://game/splash/splash.png"
const TITLE := "Cartful"
const TAGLINE := "Merge the fruits.\nMind the cart."

func _initialize():
	await process_frame
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)

	var camera := Camera3D.new()
	var target := Vector3(-1.78, 1.14, 1.56)
	camera.look_at_from_position(target + Vector3(4.62, 2.1, 5.28), target)
	camera.fov = 38
	# Clip the shelves between the camera and the cart.
	camera.near = 4.2
	view.add_child(camera)

	# Light both perpendicular freezer fronts equally from the aisle diagonal.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, 45, 0)
	view.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, -135, 0)
	fill.light_energy = 0.35
	view.add_child(fill)

	var cart: PlayField = preload("res://level.tscn").instantiate()
	view.add_child(cart)
	# Freeze halfway through the near sides' fade to keep just the wires.
	cart.start_hold_time = 0.0
	cart.set_process(false)
	cart._process(cart.side_fade_time * 0.5)

	var store := preload("res://level/supermarket.gd").new()
	store.inner_ring = 6.0
	store.show_department_signs = false
	# Face the fruit aisle while keeping the cart and spill framed together.
	store.rotation.y = PI / 2
	view.add_child(store)
	_stock_cart(cart)

	var column := VBoxContainer.new()
	column.position.y = -40
	column.size = Vector2(406, SIZE.y)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	view.add_child(column)
	column.add_child(FruityText.make(TITLE, 90))

	var subtitle := FruityText.make(TAGLINE, 25)
	subtitle.position = column.position + Vector2(0, 232)
	subtitle.size.x = column.size.x
	subtitle.add_theme_color_override("font_outline_color", Color.BLACK)
	subtitle.add_theme_constant_override("outline_size", 9)
	view.add_child(subtitle)

	# Let both labels finish layout before capturing the frame.
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var error := image.save_png(OUT)
	if error != OK:
		push_error("make_splash: can't write %s: %s" % [OUT, error_string(error)])
	else:
		print("make_splash: wrote ", OUT)
	quit()

func _stock_cart(cart: PlayField):
	var berry_size := Fruit.diameter_for(preload("res://fruit/strawberry.tres"))
	var melon_size := Fruit.diameter_for(preload("res://fruit/honeydew.tres"))
	# Pack the smaller fruit around the honeydew at the bottom.
	_fruit(cart, "honeydew", Vector3(-0.18, 0.57, 0.18), melon_size, 0.35)
	_fruit(cart, "apple", Vector3(-0.46, 0.31, -0.48), 0.61, -0.45)
	_fruit(cart, "orange", Vector3(0.35, 0.37, -0.38), 0.74, 0.6)
	_fruit(cart, "peach", Vector3(0.47, 0.29, 0.48), 0.58, 0.1)
	_fruit(cart, "lemon", Vector3(-0.42, 1.0, -0.46), 0.64, -0.5)
	_fruit(cart, "dragonfruit", Vector3(0.39, 1.1, -0.39), 0.76, -0.67)
	_fruit(cart, "strawberry", Vector3(-0.43, 1.16, 0.55), berry_size, -0.2)
	_fruit(cart, "apple", Vector3(0.42, 1.0, 0.4), 0.7, 0.46)
	_fruit(cart, "orange", Vector3(-0.38, 1.69, -0.38), 0.73, 0.69)
	_fruit(cart, "coconut", Vector3(0.37, 1.79, -0.37), 0.76, 0.29)
	_fruit(cart, "peach", Vector3(-0.35, 1.71, 0.37), 0.71, -0.38)
	_fruit(cart, "lemon", Vector3(0.4, 1.69, 0.4), 0.71, -0.7)

	_fruit(cart, "pineapple", Vector3(-0.58, 2.61, -0.38), 1.08, 0.52)
	_fruit(cart, "watermelon", Vector3(0.37, 2.5, -0.15), 1.11, -0.35)
	_fruit(cart, "apple", Vector3(-0.3, 2.37, 0.48), 0.71, -0.25)
	_fruit(cart, "orange", Vector3(0.49, 2.29, 0.64), 0.6, 0.5)
	_fruit(cart, "strawberry", Vector3(-0.75, 2.14, 0.82), berry_size, -0.6)
	_fruit(cart, "lemon", Vector3(-1.0, 1.62, 1.26), 0.55, 0.7)
	_fruit(cart, "apple", Vector3(-0.9, 0.66, 1.57), 0.62, 1.7)
	var floor_y := cart.floor_y - cart.ground_clearance
	_shadow(cart, Vector3(0, floor_y, 0), 3.1)
	_fruit(cart, "orange", Vector3(-1.46, floor_y + 0.32, 1.95), 0.64, 0.8)
	_fruit(cart, "blueberry", Vector3(-2.13, floor_y + 0.16, 1.83), 0.32, 1.4)

func _fruit(cart: PlayField, kind: String, pos: Vector3, diameter: float, tilt: float):
	var data: FruitData = load("res://fruit/%s.tres" % kind)
	var model := MeshInstance3D.new()
	model.mesh = data.mesh
	model.position = pos
	model.basis = Basis(Vector3.BACK, tilt) * Basis(Vector3.UP, 0.6) * Fruit.drop_basis_for(data)
	model.scale = Vector3.ONE * diameter
	cart.add_child(model)
	if pos.y < cart.floor_y:
		_shadow(cart, Vector3(pos.x, cart.floor_y - cart.ground_clearance, pos.z), diameter * 1.7)

# The store floor is unshaded, so paint soft contact shadows on it.
func _shadow(cart: PlayField, pos: Vector3, width: float):
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0.56), Color.TRANSPARENT])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	var shadow := Sprite3D.new()
	shadow.texture = texture
	shadow.pixel_size = width / texture.width
	shadow.rotation.x = -PI / 2
	shadow.position = pos + Vector3.UP * 0.005
	cart.add_child(shadow)
