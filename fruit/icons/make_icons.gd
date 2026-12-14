extends SceneTree
## Writes fruit/icons/<name>.png: a small picture of each catalog fruit on a
## transparent background, for the UI (the merge chain). Pictures rather than
## live 3D views, so the UI costs nothing to draw.
##
## Lit like the next-fruit panel's views, so a fruit looks the same in both.
## Needs a real renderer, so run it windowed, not headless:
##   Godot_console.exe --path . --quit-after 300 -s res://fruit/icons/make_icons.gd
## then rescan (--import) so Godot imports the pictures.

const SIZE := 128
const CAMERA_POSITION := Vector3(0, 0.9, 2.4)
## Narrower than the panel's view, so the fruit fills the picture (with room
## for the pineapple's crown).
const FOV := 25.0
## Turned so each fruit shows its best side: the stem leaning a little away.
const TURN := 0.6
## Models the game shows lying down (they roll better) stand up in their icons,
## so they read as the fruit at a glance. Rotating +X back to up undoes the
## models' LAY_DOWN.
const STAND_UP := ["dragonfruit", "pineapple"]
## Standing, they are taller than the picture; shrunk to fit, crown and all.
const STAND_UP_SCALE := 0.72
## The coconut's three eyes sit near its top, which the camera only grazes;
## tipped toward the camera, they show.
const COCONUT_TILT := 0.75

func _initialize():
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

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://fruit/icons"))
	for data: FruitData in Fruit.CATALOG.fruits:
		if data.mesh == null:
			continue
		model.mesh = data.mesh
		var pose := Basis(Vector3.UP, TURN)
		if data.fruit_name in STAND_UP:
			pose = pose * Basis(Vector3.BACK, PI / 2).scaled(Vector3.ONE * STAND_UP_SCALE)
		elif data.fruit_name == "coconut":
			pose = Basis(Vector3.RIGHT, COCONUT_TILT) * pose
		model.basis = pose
		# A few frames, so the new mesh has certainly been drawn.
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := "res://fruit/icons/%s.png" % data.fruit_name
		var error := view.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
		if error != OK:
			push_error("Couldn't write %s: %s" % [path, error_string(error)])
		else:
			print("Wrote ", path)
	quit()
