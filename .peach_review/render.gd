extends SceneTree
## Writes fruit/icons/<name>.png: a small picture of each catalog fruit on a
## transparent background for the help merge chain and static queue slots.
## Only the rasterized icons are loaded by the UI.
##
## Lit like the next-fruit panel's views, so a fruit looks the same in both.
## Needs a real renderer, so run it windowed, not headless:
##   Godot_console.exe --path . --quit-after 300 -s res://fruit/icons/make_icons.gd
## then rescan (--import) so Godot imports the pictures.

const SIZE := 360
const CAMERA_POSITION := Fruit.PREVIEW_CAMERA_POSITION
## Narrower than the panel's view, so the fruit fills the picture (with room
## for the pineapple's crown).
const FOV := 25.0

func _initialize():
	var meshes := [preload("res://fruit/high_poly/peach.gd").new().build(), preload("res://.peach_review/proposal.gd").new().build()]
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)

	var camera := Camera3D.new()
	camera.fov = FOV
	camera.transform = Transform3D.IDENTITY.translated(CAMERA_POSITION).looking_at(Vector3.ZERO)
	view.add_child(camera)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, -35, 0)
	view.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 145, 0)
	fill.light_energy = 0.35
	view.add_child(fill)

	var model := MeshInstance3D.new()
	view.add_child(model)

	var sheet := Image.create(720, 720, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("f4f1eb"))
	for row in 2:
		var pos := Vector3(2.5,1.15,0.85) if row == 0 else Vector3(1.35,2.25,1.1)
		camera.transform = Transform3D.IDENTITY.translated(pos).looking_at(Vector3.ZERO)
		for col in 2:
			model.mesh = meshes[col]
			for i in 3:
				await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(img,Rect2i(0,0,360,360),Vector2i(col*360,row*360))
	print(sheet.save_png("res://.peach_review/comparison.png"))
	quit()

