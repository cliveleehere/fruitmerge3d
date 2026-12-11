class_name RecapRecorder
extends Node
## Records a time-lapse of the game for the game-over recap: a small picture of
## the play field each time a fruit is dropped or two fruits merge.
##
## The pictures come from a camera of its own, rendering into a small
## off-screen view only when a picture is taken. Its view is fixed, framed on
## the box from where the game camera starts, so the recap plays smoothly
## whatever the player does with the camera, and the UI isn't in it.

## The cursor whose drops are recorded.
@export var cursor: Node3D
## Width and height of each picture, in pixels.
@export_range(64, 512) var image_size := 240
## Most pictures kept. When full, every other one is dropped and from then on
## only every other event is recorded, so the recap still covers the whole
## game, evenly.
@export_range(16, 1000) var max_frames := 240
## How much room to leave around the box: 1 = the box just fits the picture.
@export_range(0.8, 2.0, 0.01) var fit_margin := 1.0

## The pictures, oldest first.
var frames: Array[Image] = []

var _view: SubViewport
var _camera: Camera3D
## A picture is being taken (they take a frame).
var _busy := false
var _stopped := false
## Events seen, and how many events there are per picture kept.
var _events := 0
var _stride := 1

func _ready():
	var field := PlayField.find(get_tree())
	if field == null:
		push_warning("RecapRecorder: no PlayField in the scene; nothing to record.")
		return
	_build_view(field)
	if cursor and cursor.has_signal("fruit_dropped"):
		cursor.fruit_dropped.connect(_on_event.unbind(1))
	else:
		push_warning("RecapRecorder: no cursor set; drops aren't recorded.")
	# Fruits made after now (dropped or merged) report their merges.
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node):
	if node is Fruit:
		node.merged.connect(_on_event.unbind(1))

func _on_event():
	if _stopped:
		return
	_events += 1
	if (_events - 1) % _stride == 0:
		_take()

## Take one last picture, whatever the stride, and stop recording. Returns
## once the picture is in `frames`.
func finish():
	if _stopped or _view == null:
		return
	_stopped = true
	while _busy:
		await RenderingServer.frame_post_draw
	await _take()

## Take a picture once the event's changes are in place (a new fruit, a merge
## finished). Events in the same frame share one picture.
func _take():
	if _busy:
		return
	_busy = true
	await get_tree().process_frame
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	_add(_view.get_texture().get_image())
	_busy = false

func _add(image: Image):
	frames.append(image)
	if frames.size() > max_frames:
		var kept: Array[Image] = []
		for i in range(0, frames.size(), 2):
			kept.append(frames[i])
		frames = kept
		_stride *= 2

## The off-screen view and its camera, looking at the box from the direction
## the game camera starts in.
func _build_view(field: PlayField):
	_view = SubViewport.new()
	_view.size = Vector2i(image_size, image_size)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)  # Shares the game's 3D world.

	_camera = Camera3D.new()
	_camera.fov = 35.0
	_view.add_child(_camera)
	_camera.current = true

	# Frame the box and the space above it where fruits are dropped from.
	var height := field.height + 0.35
	var target := field.global_position + Vector3(0, field.floor_y + height * 0.5, 0)
	var radius := sqrt(2.0 * field.half_width * field.half_width + pow(height * 0.5, 2.0))
	var distance := radius / sin(deg_to_rad(_camera.fov) * 0.5) * fit_margin
	var game_camera := get_viewport().get_camera_3d()
	var direction := Vector3(1, 1, 1).normalized()
	if game_camera:
		direction = (game_camera.global_position - target).normalized()
	_camera.look_at_from_position(target + direction * distance, target)
