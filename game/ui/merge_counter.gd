extends CanvasLayer

const CHAIN_TIME := 0.5
const CHAIN_FONT_SIZE := 32
const POWER_CAPACITY := 50

@export var detector: OverflowDetector
## Gap between the panel and the screen corner, in pixels.
@export_range(0, 200) var margin := 16

var merges := 0
var watermelons := 0
var power_charge := 0
var _count_label: RichTextLabel
var _chain_count := 0
var _chain_left := 0.0
var _chain_panel: PanelContainer
var _chain_label: RichTextLabel
var _chain_clock: ChainClock
var _power_bar: PowerBar

func _ready():
	_build()
	get_tree().node_added.connect(_watch_fruit)
	detector.overflowed.connect(_clear_chain)
	_clear_chain()

func _process(delta: float) -> void:
	_chain_left = maxf(0.0, _chain_left - delta)
	if _chain_left == 0.0:
		_clear_chain()
	else:
		_chain_clock.set_fraction(_chain_left / CHAIN_TIME)

func _watch_fruit(node: Node):
	if node is Fruit:
		node.merged.connect(_on_merged)

func _on_merged(result: Fruit):
	if detector.has_overflowed():
		return
	merges += 1
	if result and result.data == Fruit.CATALOG.fruits[-1]:
		watermelons += 1
	FruityText.set_text(_count_label, str(merges))
	_chain_count += 1
	power_charge = mini(POWER_CAPACITY, power_charge + 2 * _chain_count - 1)
	_power_bar.set_charge(power_charge)
	_chain_left = CHAIN_TIME
	_chain_clock.set_fraction(1.0)
	set_process(true)
	_update_chain_label()

func _update_chain_label() -> void:
	var text := "%dx" % _chain_count
	FruityText.set_text(_chain_label, text)
	_chain_label.custom_minimum_size.x = ceilf(FruityText.font().get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, CHAIN_FONT_SIZE).x) + 8

func _clear_chain() -> void:
	_chain_count = 0
	_chain_left = 0.0
	_update_chain_label()
	_chain_clock.set_fraction(0.0)
	set_process(false)

func _build():
	var hud := HBoxContainer.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_theme_constant_override("separation", 6)
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, margin)
	add_child(hud)

	var panels := VBoxContainer.new()
	panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.add_theme_constant_override("separation", 6)
	hud.add_child(panels)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.45)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(8)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	# Clicks go through to the game: dropping a fruit over the panel still works.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.add_child(panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 100  # Keeps the panel steady as the number grows.
	panel.add_child(column)
	column.add_child(FruityText.make("Merges", 20))
	_count_label = FruityText.make("0", 44)
	column.add_child(_count_label)

	_chain_panel = PanelContainer.new()
	_chain_panel.add_theme_stylebox_override("panel", style)
	_chain_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panels.add_child(_chain_panel)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	_chain_panel.add_child(row)
	_chain_label = FruityText.make("0x", CHAIN_FONT_SIZE)
	row.add_child(_chain_label)
	_chain_clock = ChainClock.new()
	_chain_clock.custom_minimum_size = Vector2.ONE * 30
	_chain_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chain_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_chain_clock)

	var power_panel := PanelContainer.new()
	power_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	power_panel.add_theme_stylebox_override("panel", style)
	hud.add_child(power_panel)
	_power_bar = PowerBar.new()
	_power_bar.custom_minimum_size.x = 24
	_power_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	power_panel.add_child(_power_bar)


class PowerBar extends Control:
	var _charge := 0
	var _track := StyleBoxFlat.new()
	var _fill := StyleBoxFlat.new()
	var _full := StyleBoxFlat.new()

	func _ready() -> void:
		_track.bg_color = FruityText.OUTLINE_COLOR.darkened(0.25)
		_track.set_corner_radius_all(12)
		_fill.bg_color = FruityText.COLORS[3]
		_fill.set_corner_radius_all(10)
		_full.bg_color = FruityText.COLORS[2]
		_full.set_corner_radius_all(10)
		_full.border_color = Color(1.0, 0.99, 0.72)
		_full.set_border_width_all(2)
		_full.shadow_color = Color(1.0, 0.78, 0.15, 0.8)
		_full.shadow_size = 5

	func set_charge(charge: int) -> void:
		_charge = charge
		queue_redraw()

	func _draw() -> void:
		draw_style_box(_track, Rect2(Vector2.ZERO, size))
		if _charge == 0:
			return
		var inside := Rect2(Vector2.ONE * 2, size - Vector2.ONE * 4)
		var fill_height := inside.size.y * _charge / POWER_CAPACITY
		var fill_rect := Rect2(Vector2(inside.position.x, inside.end.y - fill_height),
			Vector2(inside.size.x, fill_height))
		var full := _charge == POWER_CAPACITY
		draw_style_box(_full if full else _fill, fill_rect)
		if full:
			var bolt := PackedVector2Array([
				Vector2(1, -13), Vector2(-8, 1), Vector2(-1, 1),
				Vector2(-4, 13), Vector2(9, -3), Vector2(2, -3),
			])
			for i in bolt.size():
				bolt[i] += size * 0.5
			draw_colored_polygon(bolt, FruityText.OUTLINE_COLOR)


class ChainClock extends Control:
	var _fraction := 0.0

	func set_fraction(fraction: float) -> void:
		_fraction = fraction
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var outline := FruityText.OUTLINE_COLOR
		draw_circle(center, 15, outline, true, -1, true)
		draw_circle(center, 13, Color(0.44, 0.38, 0.39), true, -1, true)
		if _fraction > 0.0:
			draw_arc(center, 11, -PI / 2, -PI / 2 + TAU * _fraction,
				48, FruityText.COLORS[1], 4, true)
		draw_circle(center, 8, Color(1.0, 0.94, 0.82), true, -1, true)
		draw_line(center, center + Vector2(0, -5), outline, 2, true)
		draw_line(center, center + Vector2(4, 1), outline, 2, true)
