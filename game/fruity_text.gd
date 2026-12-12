class_name FruityText
## Colourful, chunky text for the game's UI: each letter in a different fruit
## colour, in a rounded bold font with a thick dark outline and a drop shadow.
## Made as RichTextLabels, so the colours (and effects such as [wave]) are
## BBCode; set_text() keeps the look when the text changes.

## Letter colours, cycled through: strawberry, orange, lemon, lime,
## blueberry, grape.
const COLORS: Array[Color] = [
	Color(1.0, 0.3, 0.36),
	Color(1.0, 0.6, 0.12),
	Color(1.0, 0.88, 0.2),
	Color(0.56, 0.9, 0.22),
	Color(0.38, 0.62, 1.0),
	Color(0.78, 0.46, 1.0),
]
const OUTLINE_COLOR := Color(0.24, 0.05, 0.17)
const SHADOW_COLOR := Color(0.24, 0.05, 0.17, 0.6)

## Rounded, heavy fonts tried in order. The system's own fonts are used rather
## than one shipped with the game (these can't be redistributed); if none is
## installed, Godot falls back to a bold default.
const FONT_NAMES := ["Arial Rounded MT Bold", "Arial Black", "Segoe UI Black", "sans-serif"]

static var _font: SystemFont

static func font() -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(FONT_NAMES)
		_font.font_weight = 800
	return _font

## A centred label showing `text` in fruit colours. `effect` is an optional
## BBCode effect wrapped around it, such as "wave amp=30 freq=3".
static func make(text: String, font_size: int, effect := "") -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.scroll_active = false
	label.clip_contents = false  # Effects such as [wave] move letters past the edges.
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", font())
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_constant_override("outline_size", maxi(4, font_size / 5))
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_color_override("font_shadow_color", SHADOW_COLOR)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", maxi(2, font_size / 12))
	label.add_theme_constant_override("shadow_outline_size", maxi(4, font_size / 5))
	label.set_meta(&"fruity_effect", effect)
	set_text(label, text)
	return label

## Change the text of a label made by make(), keeping its colours and effect.
static func set_text(label: RichTextLabel, text: String):
	var effect: String = label.get_meta(&"fruity_effect", "")
	var body := colored(text)
	if effect != "":
		body = "[%s]%s[/%s]" % [effect, body, effect.get_slice(" ", 0)]
	label.text = "[center]%s[/center]" % body

## `text` as BBCode with each letter in the next fruit colour (spaces and line
## breaks don't use one up).
static func colored(text: String) -> String:
	var out := ""
	var n := 0
	for c in text:
		if c == " " or c == "\n":
			out += c
			continue
		var letter := "[lb]" if c == "[" else c
		out += "[color=#%s]%s[/color]" % [COLORS[n % COLORS.size()].to_html(false), letter]
		n += 1
	return out

## A chunky, rounded button in `color` with white outlined text, in the same
## font as the labels. It doesn't take keyboard focus, so Space (the drop
## key) or Enter can't press it by accident; set focus_mode to opt in, as the
## game-over screen does for Play again.
static func make_button(text: String, color: Color, font_size := 17) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", font())
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_constant_override("outline_size", maxi(4, roundi(font_size * 0.25)))
	button.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.6))
	var padding := maxf(6.0, font_size * 0.35)
	button.add_theme_stylebox_override("normal", _button_style(color, padding))
	button.add_theme_stylebox_override("hover", _button_style(color.lightened(0.2), padding))
	button.add_theme_stylebox_override("pressed", _button_style(color.darkened(0.2), padding))
	button.add_theme_stylebox_override("disabled", _button_style(color.lerp(Color(0.5, 0.5, 0.5), 0.6), padding))
	return button

static func _button_style(color: Color, padding: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(int(padding + 4.0))
	style.set_content_margin_all(padding)
	style.border_color = OUTLINE_COLOR
	style.set_border_width_all(2)
	return style
