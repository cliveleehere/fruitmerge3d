class_name RecapShare
extends VBoxContainer
## Buttons under the recap photo for the recap GIF (made by a GifMaker): save
## it anywhere, or share it.
##
## Sharing can't upload a file from here: social sites' share links only take
## text. So a share button saves the GIF to the Pictures folder, copies it to
## the clipboard as a file (on Windows; elsewhere it shows it in the file
## manager instead), and opens the site's new-post page with a message filled
## in, for the player to paste or attach the GIF.

## Share links, in which %s is the message (URL-encoded).
const SITES := [
	{name = "X", color = Color(0.1, 0.1, 0.12), url = "https://twitter.com/intent/tweet?text=%s"},
	{name = "Bluesky", color = Color(0.07, 0.52, 1.0), url = "https://bsky.app/intent/compose?text=%s"},
	{name = "Reddit", color = Color(1.0, 0.27, 0.0), url = "https://www.reddit.com/submit?title=%s"},
]
const SAVE_COLOR := Color(0.36, 0.72, 0.16)

var _maker: GifMaker
var _message := ""
var _status: RichTextLabel
var _buttons: Array[Button] = []
## Where the GIF was saved for sharing, so sharing again doesn't save again.
var _shared_path := ""
## Copies the GIF to the clipboard (see _copy_file_to_clipboard).
var _copy_thread: Thread

## Show the buttons for the GIF `maker` is making; `message` is the text
## filled in when sharing.
func setup(maker: GifMaker, message: String):
	_maker = maker
	_message = message
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var save := _make_button("Save GIF", SAVE_COLOR)
	save.pressed.connect(_on_save)
	add_child(save)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for site in SITES:
		var button := _make_button(site.name, site.color)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_share.bind(site))
		row.add_child(button)
	_status = FruityText.make("", 15)
	add_child(_status)

	_set_ready(not maker.gif.is_empty())
	maker.finished.connect(_set_ready.bind(true))

func _process(_delta):
	if _maker and _maker.gif.is_empty():
		FruityText.set_text(_status, "Making GIF... %d%%" % roundi(_maker.progress * 100.0))

func _set_ready(available: bool):
	for button in _buttons:
		button.disabled = not available
	if available:
		FruityText.set_text(_status, "Share your game!")

func _on_save():
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(["*.gif ; GIF images"])
	dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	dialog.current_file = _file_name()
	dialog.file_selected.connect(func(path: String):
		if _write(path):
			FruityText.set_text(_status, "Saved!"))
	add_child(dialog)
	dialog.popup_centered_ratio(0.6)

func _on_share(site: Dictionary):
	if _shared_path == "":
		var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(_game_name())
		DirAccess.make_dir_recursive_absolute(folder)
		var path := folder.path_join(_file_name())
		if not _write(path):
			return
		_shared_path = path
	if _copy_thread:
		return  # Still copying for the last click.
	# Copy the GIF before opening the page, so it is ready to paste there. On a
	# thread: starting PowerShell takes most of a second.
	FruityText.set_text(_status, "Copying GIF...")
	_copy_thread = Thread.new()
	_copy_thread.start(_copy_file_to_clipboard.bind(_shared_path))
	while _copy_thread.is_alive():
		await get_tree().process_frame
	var copied: bool = _copy_thread.wait_to_finish()
	_copy_thread = null
	if copied:
		FruityText.set_text(_status, "GIF copied: paste it into\nyour post with Ctrl+V!")
	else:
		OS.shell_show_in_file_manager(_shared_path)
		FruityText.set_text(_status, "GIF saved in Pictures:\nattach it to your post!")
	OS.shell_open(site.url % _message.uri_encode())

func _exit_tree():
	if _copy_thread:
		_copy_thread.wait_to_finish()  # Under a second; can't be stopped.
		_copy_thread = null

## Put the file at `path` on the clipboard as a file, as copying it in the file
## manager does, so pasting into a web page's post box attaches it. Godot's
## clipboard only takes text, so this asks Windows PowerShell; elsewhere it
## does nothing. Returns whether it worked.
func _copy_file_to_clipboard(path: String) -> bool:
	if OS.get_name() != "Windows":
		return false
	var windows_path := ProjectSettings.globalize_path(path).replace("/", "\\").replace("'", "''")
	var exit_code := OS.execute("powershell.exe", [
		"-NoProfile", "-NonInteractive", "-Command",
		"Set-Clipboard -LiteralPath '%s'" % windows_path,
	])
	return exit_code == 0

## Write the GIF to `path`; says so in the status line if it can't.
func _write(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		FruityText.set_text(_status, "Couldn't save the GIF")
		push_warning("RecapShare: can't write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_buffer(_maker.gif)
	file.close()
	return true

func _game_name() -> String:
	return ProjectSettings.get_setting("application/config/name", "game")

func _file_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%s-%04d%02d%02d-%02d%02d%02d.gif" % [_game_name(), t.year, t.month, t.day, t.hour, t.minute, t.second]

## A chunky, rounded button in `color`, which doesn't take keyboard focus (keys
## start a new game on this screen).
func _make_button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", FruityText.font())
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_constant_override("outline_size", 4)
	button.add_theme_color_override("font_outline_color", FruityText.OUTLINE_COLOR)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.6))
	button.add_theme_stylebox_override("normal", _button_style(color))
	button.add_theme_stylebox_override("hover", _button_style(color.lightened(0.2)))
	button.add_theme_stylebox_override("pressed", _button_style(color.darkened(0.2)))
	button.add_theme_stylebox_override("disabled", _button_style(color.lerp(Color(0.5, 0.5, 0.5), 0.6)))
	_buttons.append(button)
	return button

func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(10)
	style.set_content_margin_all(6)
	style.border_color = FruityText.OUTLINE_COLOR
	style.set_border_width_all(2)
	return style
