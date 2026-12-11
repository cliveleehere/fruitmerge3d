extends CanvasLayer
## When the box overflows: stops the cursor and shows a game-over message with
## the score (fruits dropped).
## A click or key press then starts a new game.

@export var detector: OverflowDetector
@export var cursor: Node3D
## Seconds after game over before input restarts, so a click that was already
## on its way (dropping a fruit) doesn't restart straight away.
@export_range(0.0, 3.0, 0.1) var restart_delay := 0.75

var _restart_allowed := false
var _label: Label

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
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.add_theme_font_size_override("font_size", 48)
	_label.add_theme_constant_override("outline_size", 10)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

func _on_overflowed():
	if cursor and cursor.has_method("stop"):
		cursor.stop()
	var score := "Fruits dropped: %d\n\n" % cursor.drop_count if cursor and "drop_count" in cursor else ""
	_label.text = "Game over\n\n%sClick or press any key to play again" % score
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
