extends CanvasLayer
## Corner panel counting the fruits dropped this game (the score), styled like
## the next-fruit panel in the opposite corner.

## The cursor whose drops are counted.
@export var cursor: Node3D
## Gap between the panel and the screen corner, in pixels.
@export_range(0, 200) var margin := 16

var _count_label: RichTextLabel

func _ready():
	_build()
	if cursor == null or not cursor.has_signal("fruit_dropped"):
		push_warning("DropCounter: no cursor set; nothing to count.")
		visible = false
		return
	cursor.fruit_dropped.connect(_show)
	_show(cursor.drop_count)

func _show(count: int):
	FruityText.set_text(_count_label, str(count))

func _build():
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.35)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	# Clicks go through to the game: dropping a fruit over the panel still works.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, margin)
	add_child(panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 100  # Keeps the panel steady as the number grows.
	panel.add_child(column)
	column.add_child(FruityText.make("Dropped", 20))
	_count_label = FruityText.make("0", 44)
	column.add_child(_count_label)
