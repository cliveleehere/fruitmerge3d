extends SceneTree
func _initialize():
	call_deferred("show_peaches")

func show_peaches():
	var peach := preload("res://fruit/data/peach.tres")
	var m := peach.mesh
	assert(m.get_surface_count()==2 and m.get_faces().size()==5952)
	var body := ArrayMesh.new()
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,m.surface_get_arrays(0))
	assert(peach.hull.points == Fruit.make_hull(body).points)
	var tex = m.surface_get_material(0).albedo_texture
	assert(tex == m.surface_get_material(1).albedo_texture)
	print("texture ",tex.get_size()," bytes ",tex.get_image().get_data_size()," mip levels ",tex.get_image().get_mipmap_count())
	var ghosts := Fruit.see_through_materials(m)
	var sheet := Image.create(480,624,false,Image.FORMAT_RGBA8)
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
	for col in 2:
		model.mesh = m
		if col==1:
			for i in 2:
				ghosts[i].albedo_color.a=0.8
				model.set_surface_override_material(i,ghosts[i])
		for row in 4:
			cam.transform = Transform3D.IDENTITY.translated(Vector3(0,1.85,1.78) if row==3 else Vector3(0,0.63,2.46)).looking_at(Vector3.ZERO)
			cam.fov = 27
			if row == 0:
				cam.transform = Transform3D.IDENTITY.translated(Vector3(0,2.55,0.65)).looking_at(Vector3(0,0.45,0))
				cam.fov = 21
			model.rotation.y = [-1.8,-1.25,1.95,0.32][row]
			view.size = Vector2i.ONE * [240,216,104,48][row]
			for f in 3:
				await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(img,Rect2i(Vector2i.ZERO,view.size),Vector2i(col*240+120-view.size.x/2,[0,240,462,570][row]))
	sheet.save_png("res://.peach_review/baked.png")
	quit()

