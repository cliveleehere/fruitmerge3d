class_name FullscreenButton
extends CanvasLayer

## A round button in the bottom-right corner that takes the page full screen
## and back. Phones in the web build only: there the browser's bars take a
## good part of a small screen. Left out where the browser can't make a page
## full screen (iPhone Safari only lets videos go full screen).

@export_range(0, 200) var margin := 16
## Matches the help screen's ? button in the other corner.
@export_range(24, 128) var button_size := 52

const COLOR := Color(0.25, 0.6, 0.95)
const ENTER_ICON := preload("res://game/icons/fullscreen.svg")
const EXIT_ICON := preload("res://game/icons/fullscreen_exit.svg")
## The icons are imported at 3× (`svg/scale`) so they stay sharp on phones'
## dense screens, then shrunk to this size (left to themselves, they made the
## button half as big again).
const ICON_SIZE := 26

var _button: Button

func _ready():
	if not (RecapShare.is_phone() and _can_go_full_screen()):
		queue_free()
		return
	# Above the game-over screen, and working while the help screen pauses the
	# game: the player may want full screen at any point.
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()

static func _can_go_full_screen() -> bool:
	return JavaScriptBridge.eval(
			"(document.fullscreenEnabled || document.webkitFullscreenEnabled) ? 1 : 0", true) == 1

func _build():
	_button = FruityText.make_icon_button(ENTER_ICON, COLOR, "Full screen")
	_button.custom_minimum_size = Vector2.ONE * button_size
	_button.expand_icon = true
	for state in ["normal", "hover", "pressed"]:
		var round_style: StyleBoxFlat = _button.get_theme_stylebox(state).duplicate()
		round_style.set_corner_radius_all(button_size)
		round_style.set_content_margin_all((button_size - ICON_SIZE) / 2.0)
		round_style.set_border_width_all(3)
		_button.add_theme_stylebox_override(state, round_style)
	_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, margin)
	_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_button.pressed.connect(_toggle)
	add_child(_button)

func _toggle():
	if _is_full_screen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

static func _is_full_screen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN

## Polled: the player can also leave full screen with the phone's back
## gesture, which the button never hears about.
func _process(_delta):
	var icon := EXIT_ICON if _is_full_screen() else ENTER_ICON
	if _button.icon != icon:
		_button.icon = icon
		_button.tooltip_text = "Leave full screen" if _is_full_screen() else "Full screen"
