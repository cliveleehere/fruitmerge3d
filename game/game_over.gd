extends CanvasLayer
## When the box overflows: stops the cursor and shows a game-over message.
## A click or key press then starts a new game.

@export var detector: OverflowDetector
@export var cursor: Node3D
## Seconds after game over before input restarts, so a click that was already
## on its way (dropping a fruit) doesn't restart straight away.
@export_range(0.0, 3.0, 0.1) var restart_delay := 0.75

var _restart_allowed := false

func _ready():
	visible = false
	_build()
	if detector:
		detector.overflowed.connect(_on_overflowed)
	else:
		push_warning("GameOver: no OverflowDetector set; the game can't end.")

func _build():
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var label := Label.new()
	label.text = "Game over\n\nClick to play again"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", 48)
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

func _on_overflowed():
	if cursor and cursor.has_method("stop"):
		cursor.stop()
	visible = true
	await get_tree().create_timer(restart_delay).timeout
	_restart_allowed = true

func _unhandled_input(event: InputEvent):
	if not _restart_allowed:
		return
	var pressed := (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed()
	if pressed and not event.is_echo():
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()
