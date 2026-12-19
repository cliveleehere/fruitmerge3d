class_name RecapRecorder
extends Node
## Uses a camera of its own with a fixed view, so the recap plays smoothly
## whatever the player does with the camera, and the UI isn't in it.

## The cursor whose drops are recorded.
@export var cursor: Node3D
## Width and height of each picture, in pixels.
@export_range(64, 512) var image_size := 240
## Bound both playback storage and GIF work on phones. Keep the final
## game-over picture separately even when the event budget is full.
const MOBILE_FRAMES := 360
const MOBILE_BYTES := 32 * 1024 * 1024
const SHELF_LAYER := 4
var mobile_limits := RecapShare.is_phone() or OS.has_feature("mobile")
## How much room to leave around the box: 1 = the box just fits the picture.
@export_range(0.8, 2.0, 0.01) var fit_margin := 1.0
## Which way the recap camera looks at the box from: always the same, however
## the player has turned the game camera (which keeps its view across games).
## The default matches the game camera's first view, a corner seen from above.
@export var view_direction := Vector3(1, 1.84, 1)

var frames: Array[GifEncoder.Picture] = []
var gif_maker: GifMaker

var _field: PlayField
var _view: SubViewport
var _camera: Camera3D
## Taking a picture takes a frame.
var _busy := false
var _pending := 0
var _web := OS.has_feature("web")
var _stopped := false
var _discarded := false
var _events := 0
var _stride := 1
var _stored_bytes := 0

func _ready():
	_field = PlayField.find(get_tree())
	if _field == null:
		push_warning("RecapRecorder: no PlayField in the scene; nothing to record.")
		return
	if cursor and cursor.has_signal("fruit_dropped"):
		cursor.fruit_dropped.connect(_on_event.unbind(1))
	else:
		push_warning("RecapRecorder: no cursor set; drops aren't recorded.")
	get_tree().node_added.connect(_on_node_added)
	if _web:
		# Exercise the first GPU readback behind the splash. This is not a
		# gameplay event and must never become a frame in the replay.
		_build_view(_field)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if is_inside_tree() and not _discarded:
			_view.get_texture().get_image()

func _on_node_added(node: Node):
	if node is Fruit:
		node.merged.connect(_on_merged)

func _on_merged(result: Fruit):
	# Two watermelons clear each other, so that merge has no result fruit.
	if result == null or result.data == Fruit.CATALOG.fruits[-1]:
		_on_event()

func _on_event():
	if _stopped:
		return
	if gif_maker:
		gif_maker.rest()
	var index := _events
	_events += 1
	# Multiple events before a draw share its picture and combined delay.
	if not _busy and index % _stride == 0:
		_take(index)

func finish():
	if _stopped or _field == null:
		return
	_stopped = true
	while (_busy or _pending > 0) and not _discarded:
		await RenderingServer.frame_post_draw
	if not _discarded:
		await _take(_events)

## The recorder, GIF maker and game-over photo share the same frame array.
## Stop the encoder before releasing it, even if the last capture is pending.
func discard():
	_stopped = true
	_discarded = true
	if gif_maker:
		gif_maker.cancel()
	frames.clear()
	_stored_bytes = 0

func _take(index: int):
	_busy = true
	await get_tree().process_frame
	if _discarded or not is_inside_tree():
		_busy = false
		return
	if not gif_maker:
		gif_maker = GifMaker.new()
		add_child(gif_maker)
		gif_maker.rest()
	if not _view:
		_build_view(_field)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	_busy = false
	if not _discarded and is_inside_tree():
		var image := _view.get_texture().get_image()
		var final := index == _events
		if _web and not final:
			# Keep the captured pixels, but let the next event use the camera
			# while this frame waits for a separate compression budget.
			_pending += 1
			await RenderingServer.frame_post_draw
			_pending -= 1
			if _discarded or not is_inside_tree() or index % _stride != 0:
				return
		_add(image, index, final)

func _add(image: Image, index: int, final := false):
	var picture := GifEncoder.Picture.new(image, index, _web)
	frames.append(picture)
	_stored_bytes += picture.pixels.size()
	var thinned := false
	if mobile_limits and not final:
		while frames.size() > MOBILE_FRAMES or (_stored_bytes > MOBILE_BYTES and frames.size() > 1):
			_stride *= 2
			thinned = true
			var kept: Array[GifEncoder.Picture] = []
			for sample in frames:
				if sample.event % _stride == 0:
					kept.append(sample)
				else:
					_stored_bytes -= sample.pixels.size()
			frames = kept
	gif_maker.prepare(frames, thinned)

func _build_view(field: PlayField):
	_view = SubViewport.new()
	_view.size = Vector2i(image_size, image_size)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)

	_camera = Camera3D.new()
	_camera.fov = 35.0
	_camera.set_cull_mask_value(Fruit.GHOST_LAYER, false)
	_camera.set_cull_mask_value(SHELF_LAYER, false)
	_view.add_child(_camera)
	_camera.current = true

	# Room above the walls for the fruit just dropped (Cursor.drop_height up).
	var height := field.height + 0.7
	var target := field.global_position + Vector3(0, field.floor_y + height * 0.5, 0)
	var radius := sqrt(2.0 * field.half_width * field.half_width + pow(height * 0.5, 2.0))
	var distance := radius / sin(deg_to_rad(_camera.fov) * 0.5) * fit_margin
	_camera.look_at_from_position(target + view_direction.normalized() * distance, target)
