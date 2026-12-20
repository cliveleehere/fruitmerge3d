extends SceneTree
func _initialize():
	call_deferred("show_peaches")

func show_peaches():
	var meshes := [preload("res://fruit/models/peach.tres"), preload("res://.peach_review/game_proposal.gd").new().build()]
	meshes = [preload("res://.peach_review/bright.gd").new().build(),preload("res://.peach_review/veins.gd").new().build(0.8),preload("res://.peach_review/veins.gd").new().build(1.4)]
	for m in meshes:
		print(m.get_faces().size()/3)
	build_finishes(meshes[1].surface_get_material(0))
	var sheet := Image.create(576,624,false,Image.FORMAT_RGBA8)
	sheet.fill(Color("f4f1eb"))
	var view := SubViewport.new()
	view.size = Vector2i(192,192)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var cam := Camera3D.new()
	cam.fov = 27
	cam.transform = Transform3D.IDENTITY.translated(Vector3(0,0.63,2.46)).looking_at(Vector3.ZERO)
	view.add_child(cam)
	for k in 2:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-45,-35,0) if k==0 else Vector3(-30,145,0)
		light.light_energy = 1 if k==0 else 0.35
		view.add_child(light)
	var model := MeshInstance3D.new()
	view.add_child(model)
	for col in 3:
		model.mesh = meshes[col]
		model.set_surface_override_material(0,finishes[13])
		for row in 4:
			cam.transform = Transform3D.IDENTITY.translated(Vector3(0,1.85,1.78) if row==2 else Vector3(0,0.63,2.46)).looking_at(Vector3.ZERO)
			cam.fov = 27
			if row == 0:
				cam.transform = Transform3D.IDENTITY.translated(Vector3(0,2.55,0.65)).looking_at(Vector3(0,0.45,0))
				cam.fov = 21
			model.rotation.y = [-1.8,-1.25,0.32,0.32][row]
			view.size = Vector2i(48,48) if row==3 else Vector2i(192,192)
			for f in 3:
				await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(img,Rect2i(Vector2i.ZERO,view.size),Vector2i(col*192+(72 if row==3 else 0),row*192))
	sheet.save_png("res://.peach_review/detail.png")
	quit()
var finish_label: Label
var finishes := []
var finish := 2
var palette := 3
func build_finishes(base: StandardMaterial3D):
	var grain := base.duplicate() as StandardMaterial3D
	var img := base.albedo_texture.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var rich := [img.duplicate(),img.duplicate()]
	var cheek_plain := img.duplicate() as Image
	var cheek_skin := img.duplicate() as Image
	var cheek_center := Vector3(0.83,0.31,-0.46).normalized()
	var cherry := Color("cc1937")
	var pink_plain := img.duplicate() as Image
	var pink_skin := img.duplicate() as Image
	var pink := Color("ff8699")
	var raspberry := Color("db365c")
	var red_skin := img.duplicate() as Image
	var red_plain := img.duplicate() as Image
	var noise := FastNoiseLite.new()
	noise.seed = 137
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var cream := Color("fff1d6")
	for y in img.get_height():
		var phi := PI * (y + 0.5) / img.get_height()
		for x in img.get_width():
			var c := img.get_pixel(x,y)
			if c.r < 0.57 or c.b > 0.58:
				continue
			var theta := TAU * (x + 0.5) / img.get_width()
			var p := Vector3(cos(theta)*sin(phi),cos(phi),sin(theta)*sin(phi))
			var fiber := noise.get_noise_3dv(p*Vector3(72,36,72))
			var fleck := noise.get_noise_3dv(p*115)
			var t := clampf(0.07 + 0.23*fiber + 0.16*fleck, -0.1, 0.32)
			img.set_pixel(x,y,c.lerp(cream,t))
			var blush := smoothstep(0.55,0.98,c.r) * (1.0-smoothstep(0.43,0.79,c.g))
			var red := c.lerp(Color(0.94,0.105,0.165),0.49*blush)
			red_plain.set_pixel(x,y,red)
			var wash := noise.get_noise_3dv(p*3.7)
			var patches := noise.get_noise_3dv(p*12.0) + 0.52*noise.get_noise_3dv(p*28.0)
			var sun := p.dot(Vector3(0.6,0.35,0.72).normalized())
			var coverage := smoothstep(-1.08,0.04,sun + 0.48*wash + 0.21*patches)
			var depth := clampf(0.19 + 0.37*sun + 0.35*wash + 0.42*patches,0.0,0.94)
			var skin := c.lerp(pink.lerp(raspberry,depth),0.24+0.65*coverage)
			pink_plain.set_pixel(x,y,skin)
			pink_skin.set_pixel(x,y,skin.lerp(cream,t))
			var distance := (p-cheek_center).length() + 0.065*patches + 0.08*wash
			var strength := (1.0-smoothstep(0.10,0.59,distance))*clampf(0.84+0.16*patches,0.0,1.0)
			var cheek := skin.lerp(cherry,strength)
			cheek_plain.set_pixel(x,y,cheek)
			cheek_skin.set_pixel(x,y,cheek.lerp(cream,t))
			for k in 2:
				var hue := fposmod(cheek.h + (0.0),1.0)
				var sat := minf(0.93,cheek.s * (1.15) + 0.055)
				var vivid := Color.from_hsv(hue,sat,minf(1.0,cheek.v*1.07))
				if k == 1:
					var spot := (1.0-smoothstep(0.04,0.56,distance + 0.04*patches))*clampf(0.88+0.21*patches,0.0,1.0)
					vivid = vivid.lerp(Color("c70710"),spot)
				var light := Color.from_hsv(vivid.h,vivid.s*0.36,1.0)
				rich[k].set_pixel(x,y,vivid.lerp(light,t-0.025))
			red_skin.set_pixel(x,y,red.lerp(cream,t))
	img.generate_mipmaps()
	grain.albedo_texture = ImageTexture.create_from_image(img)
	var velvet := grain.duplicate() as StandardMaterial3D
	velvet.roughness = 1.0
	velvet.rim_enabled = true
	velvet.rim = 0.36
	velvet.rim_tint = 0.55
	red_skin.generate_mipmaps()
	var red_grain := grain.duplicate() as StandardMaterial3D
	red_grain.albedo_texture = ImageTexture.create_from_image(red_skin)
	var red_velvet := velvet.duplicate() as StandardMaterial3D
	red_velvet.albedo_texture = red_grain.albedo_texture
	red_plain.generate_mipmaps()
	var red_base := base.duplicate() as StandardMaterial3D
	red_base.albedo_texture = ImageTexture.create_from_image(red_plain)
	finishes = [base,grain,velvet,red_base,red_grain,red_velvet]
	pink_plain.generate_mipmaps()
	pink_skin.generate_mipmaps()
	var plain_tex := ImageTexture.create_from_image(pink_plain)
	var fuzz_tex := ImageTexture.create_from_image(pink_skin)
	for source in [base,grain,velvet]:
		var material := source.duplicate() as StandardMaterial3D
		material.albedo_texture = plain_tex if source == base else fuzz_tex
		finishes.append(material)
	cheek_plain.generate_mipmaps()
	cheek_skin.generate_mipmaps()
	var cheek_tex := ImageTexture.create_from_image(cheek_plain)
	var cheek_fuzz := ImageTexture.create_from_image(cheek_skin)
	for source in [base,grain,velvet]:
		var variant := source.duplicate() as StandardMaterial3D
		variant.albedo_texture = cheek_tex if source == base else cheek_fuzz
		finishes.append(variant)
	for texture in rich:
		texture.generate_mipmaps()
		var bright := grain.duplicate() as StandardMaterial3D
		bright.albedo_texture = ImageTexture.create_from_image(texture)
		finishes.append(bright)

func set_finish(index: int):
	finish = index
	models[1].set_surface_override_material(0,finishes[index + 3*palette])
	finish_label.text = ["Original","Red","Pink","Red cheek"][palette] + [" / smooth"," / texture"," / texture + rim"][index] + " / 1984 tris"
	print(finish_label.text)

var models := []
var spinning := false
func handle_input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		palette = (palette + 3) % 4
		set_finish(finish)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F:
		set_finish((finish+1)%3)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		spinning = not spinning
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		spinning = false
		for model in models:
			model.rotate(camera_up, event.relative.x * 0.01)
			model.rotate(camera_right, event.relative.y * 0.01)
			model.orthonormalize()
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		spinning = false
		for model in models:
			model.basis = Basis.IDENTITY

var camera_right := Vector3.UP.cross(Vector3(2.1,1.7,0.85)).normalized()
var camera_up := Vector3(2.1,1.7,0.85).cross(camera_right).normalized()

func _process(delta):
	if spinning:
		for model in models:
			model.rotate_y(delta * 0.44)
	return false















