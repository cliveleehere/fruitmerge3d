extends CanvasLayer
## When the box overflows: stops the cursor and shows a game-over message with
## the score (fruits dropped) on a splat of juice, which pops out from the
## middle of the screen. A click or key press then starts a new game.

const SPLAT_SHADER := preload("res://game/splat.gdshader")

@export var detector: OverflowDetector
@export var cursor: Node3D
## Seconds after game over before input restarts, so a click that was already
## on its way (dropping a fruit) doesn't restart straight away.
@export_range(0.0, 3.0, 0.1) var restart_delay := 0.75
## Seconds the splat takes to pop out to full size.
@export_range(0.05, 2.0, 0.05) var pop_time := 0.55
## Size of the splat's area, in pixels; the splat itself fills about two thirds.
@export var card_size := Vector2(900, 560)

var _restart_allowed := false
var _dim: ColorRect
## The splat and the text on it, scaled together from its middle.
var _card: Control
var _splat_material: ShaderMaterial
var _score_label: RichTextLabel

func _ready():
	visible = false
	_build()
	if detector:
		detector.overflowed.connect(_on_overflowed)
	else:
		push_warning("GameOver: no OverflowDetector set; the game can't end.")

func _build():
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	# Anchored to the middle of the screen rather than put in a container, which
	# would reset the scale and rotation the pop-in animates.
	_card = Control.new()
	_card.size = card_size
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.pivot_offset = card_size * 0.5  # Grows from its middle.
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)

	var splat := ColorRect.new()
	_splat_material = ShaderMaterial.new()
	_splat_material.shader = SPLAT_SHADER
	_splat_material.set_shader_parameter("aspect", card_size.x / card_size.y)
	splat.material = _splat_material
	splat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	splat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(splat)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	column.add_child(FruityText.make("Game over!", 76, "wave amp=40 freq=3"))
	_score_label = FruityText.make("", 38)
	column.add_child(_score_label)
	column.add_child(FruityText.make("Click or press any key to play again", 22))

func _on_overflowed():
	if cursor and cursor.has_method("stop"):
		cursor.stop()
	var dropped: int = cursor.drop_count if cursor and "drop_count" in cursor else 0
	FruityText.set_text(_score_label, "Fruits dropped: %d" % dropped)
	# A differently shaped splat each game.
	_splat_material.set_shader_parameter("seed", randf() * 100.0)
	visible = true
	_pop_in()
	await get_tree().create_timer(restart_delay).timeout
	_restart_allowed = true

## Dim the game and pop the card out from a speck in the middle, overshooting
## a little and settling, with a small twist.
func _pop_in():
	_dim.modulate.a = 0.0
	_card.scale = Vector2.ONE * 0.05
	_card.rotation = -0.25
	var tween := create_tween().set_parallel()
	tween.tween_property(_dim, "modulate:a", 1.0, pop_time * 0.6)
	tween.tween_property(_card, "scale", Vector2.ONE, pop_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_card, "rotation", 0.0, pop_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _unhandled_input(event: InputEvent):
	if not _restart_allowed:
		return
	var pressed := (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed()
	if pressed and not event.is_echo():
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()
