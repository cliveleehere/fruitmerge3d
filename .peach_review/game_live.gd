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
	call_deferred("show_peaches")

func show_peaches():
	var meshes := [preload("res://fruit/models/peach.tres"), preload("res://.peach_review/game_proposal.gd").new().build()]
	root.title = "Peach 1984   |   Drag in any direction   |   Space toggles spin   |   R resets"
	root.content_scale_size = Vector2i(1000,560)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.size = Vector2i(1000,560)
	root.move_to_center()
	var bg := ColorRect.new()
	bg.color = Color("f4f1eb")
	bg.size = Vector2(1000,560)
	root.add_child(bg)
	for i in 2:
		var panel := SubViewportContainer.new()
		panel.position = Vector2(i*500,50)
		root.add_child(panel)
		var view := SubViewport.new()
		view.size = Vector2i(500,500)
		view.own_world_3d = true
		view.transparent_bg = true
		view.msaa_3d = Viewport.MSAA_4X
		panel.add_child(view)
		var camera := Camera3D.new()
		camera.fov = 25
		camera.transform = Transform3D.IDENTITY.translated(Vector3(2.1,1.7,0.85)).looking_at(Vector3.ZERO)
		view.add_child(camera)
		for k in 2:
			var light := DirectionalLight3D.new()
			light.rotation_degrees = Vector3(-45,-35,0) if k==0 else Vector3(-30,145,0)
			light.light_energy = 1 if k==0 else 0.35
			view.add_child(light)
		var model := MeshInstance3D.new()
		model.mesh = meshes[i]
		view.add_child(model)
		models.append(model)
		var label := Label.new()
		var triangles: int = model.mesh.get_faces().size() / 3
		print(i, " triangles ", triangles)
		assert(triangles == 1984)
		label.text = ["Current","Proposed"][i] + "  /  %d triangles" % triangles
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size = Vector2(500,45)
		label.position = Vector2(i*500,16)
		label.add_theme_font_size_override("font_size",26)
		label.add_theme_color_override("font_color",Color("433732"))
		root.add_child(label)
	root.window_input.connect(handle_input)

var models := []
var spinning := true
func handle_input(event: InputEvent):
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

