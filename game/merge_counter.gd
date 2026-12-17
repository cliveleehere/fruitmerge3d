extends CanvasLayer

@export var detector: OverflowDetector
## Gap between the panel and the screen corner, in pixels.
@export_range(0, 200) var margin := 16

var merges := 0
var watermelons := 0
var _count_label: RichTextLabel

func _ready():
	_build()
	get_tree().node_added.connect(_watch_fruit)

func _watch_fruit(node: Node):
	if node is Fruit:
		node.merged.connect(_on_merged)

func _on_merged(result: Fruit):
	if detector.has_overflowed():
		return
	# Each pair emits once, including two watermelons disappearing together.
	merges += 1
	if result and result.data == Fruit.CATALOG.fruits[-1]:
		watermelons += 1
	FruityText.set_text(_count_label, str(merges))

func _build():
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.45)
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
	column.add_child(FruityText.make("Merges", 20))
	_count_label = FruityText.make("0", 44)
	column.add_child(_count_label)
