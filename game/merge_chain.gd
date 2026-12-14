class_name MergeChain
extends HBoxContainer
## The merge chain: every fruit from smallest to largest with an arrow to the
## one two of it make. The icons grow along the chain, so it also shows that
## each fruit is bigger than the last. Shown on the help screen.
##
## The icons are pictures made ahead of time (fruit/icons/make_icons.gd).

## Height of the smallest and the largest fruit's icon, in pixels.
@export_range(8, 128) var smallest_icon := 18
@export_range(8, 128) var largest_icon := 80

const ARROW_WIDTH := 14.0
const OUTLINE := Color(0.1, 0.08, 0.1, 0.9)

func _ready():
	_build()

func _build():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 2)
	var fruits := Fruit.CATALOG.fruits
	for i in fruits.size():
		if i > 0:
			add_child(_make_arrow())
		var icon := TextureRect.new()
		icon.texture = load("res://fruit/icons/%s.png" % fruits[i].fruit_name)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var t := float(i) / maxf(fruits.size() - 1, 1.0)
		# Growing by the same factor each step, like the fruits themselves, so the
		# small ones stay told apart while the big end swells.
		var size := smallest_icon * pow(float(largest_icon) / smallest_icon, t)
		icon.custom_minimum_size = Vector2(size, size)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)

## A small white chevron with a dark outline, like FruityText's letters.
func _make_arrow() -> Control:
	var arrow := Control.new()
	arrow.custom_minimum_size = Vector2(ARROW_WIDTH, ARROW_WIDTH)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(func():
		var w := arrow.size.x
		var h := arrow.size.y
		var points := PackedVector2Array([Vector2(w * 0.25, h * 0.15), Vector2(w * 0.75, h * 0.5), Vector2(w * 0.25, h * 0.85)])
		arrow.draw_polyline(points, OUTLINE, 5.0, true)
		arrow.draw_polyline(points, Color.WHITE, 2.5, true))
	return arrow
