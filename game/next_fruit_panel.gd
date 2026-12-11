extends CanvasLayer
## Corner panel showing the next fruit to drop: its model turning slowly at a
## fixed size, with its name. Readable whatever the camera angle, and during
## the cooldown after a drop.

## The cursor whose next fruit is shown.
@export var cursor: Node3D
## Width and height of the fruit view, in pixels.
@export_range(64, 512) var view_size := 150
## Gap between the panel and the screen corner, in pixels.
@export_range(0, 200) var margin := 16
## How fast the fruit turns, in turns per second.
@export_range(0.0, 2.0, 0.01) var turn_speed := 0.1

## The fruit on show, in the panel's own little 3D world.
var _model: MeshInstance3D
var _name_label: Label
## For fruits without a model: a sphere in the fruit's colour.
var _sphere := SphereMesh.new()
var _sphere_material := StandardMaterial3D.new()

func _ready():
	_build()
	if cursor == null or not cursor.has_signal("next_fruit_changed"):
		push_warning("NextFruitPanel: no cursor set; nothing to show.")
		visible = false
		return
	cursor.next_fruit_changed.connect(_show)
	_show(cursor.next_fruit)  # Already chosen if the cursor was ready first.

func _process(delta):
	_model.rotate_y(TAU * turn_speed * delta)

func _show(fruit: FruitData):
	_model.visible = fruit != null
	_name_label.text = fruit.fruit_name.capitalize() if fruit else ""
	if fruit == null:
		return
	if fruit.mesh:
		_model.mesh = fruit.mesh
		_model.material_override = null
	else:
		_model.mesh = _sphere
		_sphere_material.albedo_color = fruit.color
		_model.material_override = _sphere_material

func _build():
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.35)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	# Clicks go through to the game: dropping a fruit over the panel still works.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, margin)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)

	var title := _make_label("Next", 18)
	column.add_child(title)

	var view_container := SubViewportContainer.new()
	view_container.stretch = true
	view_container.custom_minimum_size = Vector2(view_size, view_size)
	view_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(view_container)
	view_container.add_child(_build_view())

	_name_label = _make_label("", 24)
	column.add_child(_name_label)

## A small 3D world of its own: the fruit, a camera and two lights placed like
## the game's key and fill lights.
func _build_view() -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X

	var camera := Camera3D.new()
	camera.fov = 30.0
	# Slightly from above, far enough for a 1-unit fruit to fill most of the view.
	camera.transform = Transform3D.IDENTITY.translated(Vector3(0, 0.9, 2.4)).looking_at(Vector3.ZERO)
	view.add_child(camera)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, -35, 0)
	view.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 145, 0)
	fill.light_energy = 0.35
	view.add_child(fill)

	_model = MeshInstance3D.new()
	view.add_child(_model)
	return view

func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
