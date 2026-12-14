extends SceneTree
## Writes game/splash/splash.png, the loading screen's picture (the project's
## boot splash, which the web export also shows while it downloads): the
## fruits in a row from smallest to largest, the title and the tagline, in the
## UI's lettering, on a transparent background over the boot splash colour.
## Run windowed (it needs a real renderer), then --import:
## <godot> --path . --quit-after 300 -s res://game/splash/make_splash.gd

const SIZE := Vector2i(720, 360)
const OUT := "res://game/splash/splash.png"
const TITLE := "Cartful"
const TAGLINE := "Merge the fruit. Mind the cart."
## Icon heights of the smallest and largest fruit; they grow by the same factor
## each step, like the fruits (and the help screen's merge chain).
const SMALLEST_ICON := 30.0
const LARGEST_ICON := 92.0

func _initialize():
	var view := SubViewport.new()
	view.size = SIZE
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	column.size = Vector2(SIZE)
	view.add_child(column)

	var fruits := HBoxContainer.new()
	fruits.alignment = BoxContainer.ALIGNMENT_CENTER
	fruits.add_theme_constant_override("separation", 2)
	column.add_child(fruits)
	var catalog := Fruit.CATALOG.fruits
	for i in catalog.size():
		var icon := TextureRect.new()
		icon.texture = load("res://fruit/icons/%s.png" % catalog[i].fruit_name)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var t := float(i) / maxf(catalog.size() - 1, 1.0)
		var size := SMALLEST_ICON * pow(LARGEST_ICON / SMALLEST_ICON, t)
		icon.custom_minimum_size = Vector2(size, size)
		# Bottoms lined up, as if sitting on a shelf.
		icon.size_flags_vertical = Control.SIZE_SHRINK_END
		fruits.add_child(icon)

	column.add_child(FruityText.make(TITLE, 110))
	column.add_child(FruityText.make(TAGLINE, 30))

	# A few frames for the text to lay itself out and the icons to load.
	for i in 4:
		await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var error := image.save_png(OUT)
	if error != OK:
		push_error("make_splash: can't write %s: %s" % [OUT, error_string(error)])
	else:
		print("make_splash: wrote ", OUT)
	quit()
