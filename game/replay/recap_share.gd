class_name RecapShare
extends VBoxContainer
## Social sites' share links only take text, not a file. So on desktop a share
## button saves the replay to the Pictures folder, copies it to the clipboard as a
## file (on Windows; elsewhere it shows it in the file manager instead), and
## opens the site's new-post page with a message filled in, for the player to
## paste or attach the replay.
##
## In a web build, Download replay downloads the replay, and a Share button opens
## the browser's share sheet with the replay attached, the message and a link to
## the game, where the browser can share files. On phones that is all: their
## share sheet lists the X and Bluesky apps. On desktop the X and Bluesky
## buttons stay too, as there the share sheet lists installed apps rather than
## sites: they download the replay and open the site's new-post page with the
## message and link, for the player to drag the download in. Browsers only let
## a page copy text and PNG pictures, not video files or GIFs, so the desktop's paste trick
## can't work on the web.

const GAME_URL := "https://shoohoo.itch.io/cartful"

## Share links: {text} is the message, {url} the link to the game (both
## URL-encoded). A site
## with an icon shows its logo instead of its name ("X" already reads as one).
## web = false leaves a site out of the web build: there the replay can't be
## pasted, and a Reddit post with just the message and a link reads as
## self-promotion in most subreddits.
const SITES := [
	{name = "X", color = Color(0.1, 0.1, 0.12), url = "https://twitter.com/intent/tweet?text={text}&url={url}"},
	{name = "Bluesky", color = Color(0.07, 0.52, 1.0), icon = preload("res://game/ui/icons/bluesky.svg"),
			url = "https://bsky.app/intent/compose?text={text}%20{url}"},
	{name = "Reddit", color = Color(1.0, 0.27, 0.0), icon = preload("res://game/ui/icons/reddit.svg"), web = false,
			url = "https://www.reddit.com/submit?title={text}&url={url}"},
]
const SHARE_ICON := preload("res://game/ui/icons/share.svg")
const SAVE_COLOR := Color(0.36, 0.72, 0.16)
const CREATING_LABEL := "Creating replay..."
const DOT_INTERVAL := 0.5
const SHARE_COLOR := Color(0.55, 0.3, 0.85)
## The Share and site buttons, about square, so up to three fit beside
## Download replay, which gets the rest of the row.
const SMALL_BUTTON_WIDTH := 44.0
## Seconds the "downloaded" message shows before the site's tab opens over the
## game. Browsers only open a tab soon after a click (Safari allows about a
## second), so keep it short.
const SITE_OPEN_DELAY := 0.5

## Helpers for the browser's share sheet, defined on the page once. The replay
## comes in as base64, the simplest way to hand bytes to JavaScript.
const WEB_SHARE_JS := """
window.fruitmergeCanShareFiles = function () {
	if (!navigator.canShare) return false;
	const file = new File([new Uint8Array([71, 73, 70])], "test.gif", { type: "image/gif" });
	return navigator.canShare({ files: [file] }) || navigator.canShare({files: [new File([new Uint8Array(8)], "test.mp4", {type: "video/mp4"})]});
};
window.fruitmergeShareReplay = function (base64, name, text, url, mime) {
	if (!navigator.canShare) return false;
	const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
	const data = { files: [new File([bytes], name, { type: mime })], text: text, url: url };
	if (!navigator.canShare(data)) return false;
	// Rejects when the player closes the sheet without sharing: nothing to do.
	navigator.share(data).catch(() => {});
	return true;
};
"""

var _maker: GifMaker
var _message := ""
var _status: Label
var _save_button: Button
var _save_label: String
var _progress: ProgressBar
var _creating: Label
var _percent: Label
var _dot_time := 0.0
var _dots := 1
var _buttons: Array[Button] = []
## Kept so sharing again doesn't save again.
var _shared_path := ""
var _copy_thread: Thread
var _web_replay_base64 := ""

static func is_web() -> bool:
	return OS.has_feature("web")

static func is_phone() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios")

## Built straight away, buttons disabled, so a layout can hold its place
## before there is a replay; setup() hands it one.
func _ready():
	var can_share_files := false
	if is_web():
		JavaScriptBridge.eval(WEB_SHARE_JS, true)
		# eval hands JavaScript booleans back as 1 or 0.
		can_share_files = JavaScriptBridge.eval("window.fruitmergeCanShareFiles() ? 1 : 0", true) == 1
	_build(is_web(), can_share_files, is_phone())
	_set_ready(false)

func setup(maker: GifMaker, message: String):
	_maker = maker
	_message = message
	_set_ready(not maker.replay_bytes().is_empty())
	maker.finished.connect(_set_ready.bind(true))

## On phones the share sheet already lists the social apps.
func _build(web: bool, can_share_files: bool, phone: bool):
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_save_label = "Download replay" if web else "Save replay"
	_save_button = _make_button(_save_label, SAVE_COLOR)
	_save_button.add_theme_font_size_override("font_size", 19)
	_save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_button.pressed.connect(_on_save)
	row.add_child(_save_button)
	_build_progress()
	var small: Array[Button] = []
	if web and can_share_files:
		var share := _make_icon_button(SHARE_ICON, SHARE_COLOR, "Share")
		share.pressed.connect(_on_web_share)
		small.append(share)
	if not (web and can_share_files and phone):
		for site in SITES:
			if web and not site.get("web", true):
				continue
			var button := _make_icon_button(site.icon, site.color, site.name) if site.has("icon") \
					else _make_button(site.name, site.color)
			button.pressed.connect(_on_share.bind(site))
			small.append(button)
	for button in small:
		button.custom_minimum_size.x = SMALL_BUTTON_WIDTH
		row.add_child(button)
	_status = FruityText.make_plain_label("Share your replay!")
	add_child(_status)

func _build_progress():
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_save_button.add_child(_progress)
	var background := _save_button.get_theme_stylebox("disabled").duplicate() as StyleBoxFlat
	background.bg_color = Color("#302639")
	_save_button.add_theme_stylebox_override("disabled", background)
	_progress.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,
		Control.PRESET_MODE_MINSIZE, background.border_width_left)
	_progress.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(background.corner_radius_top_left - background.border_width_left)
	fill.bg_color = SAVE_COLOR.darkened(0.18)
	_progress.add_theme_stylebox_override("fill", fill)

	var labels := HBoxContainer.new()
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	_progress.add_child(labels)
	labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_creating = FruityText.make_plain_label(CREATING_LABEL)
	_percent = FruityText.make_plain_label("100%")
	for label in [_creating, _percent]:
		label.add_theme_font_size_override("font_size", 19)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		labels.add_child(label)
	# Reserve space for every dot and digit so the row stays still.
	_percent.custom_minimum_size = _percent.get_minimum_size()
	_save_button.custom_minimum_size = _save_button.get_minimum_size().max(
		labels.get_minimum_size() + background.get_minimum_size())

func _process(delta: float):
	var percent := maxi(int(_progress.value), mini(99, roundi(_maker.replay_progress() * 100.0)))
	if _progress.value != percent:
		_progress.value = percent
		_percent.text = "%d%%" % percent
	_dot_time += delta
	if _dot_time >= DOT_INTERVAL:
		_dot_time = fmod(_dot_time, DOT_INTERVAL)
		_dots = _dots % 3 + 1
		_creating.visible_characters = _creating.text.length() - 3 + _dots

func _set_ready(available: bool):
	for button in _buttons:
		button.disabled = not available
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW
	_save_button.text = _save_label if available else ""
	_progress.visible = not available
	set_process(not available and _maker != null)
	if not available:
		_progress.value = 0
		_percent.text = "0%"
		_dots = 1
		_creating.visible_characters = _creating.text.length() - 2
		_dot_time = 0.0

func _on_save():
	if is_web():
		_web_download()
		_status.text = "Downloaded!"
		return
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	dialog.filters = PackedStringArray(["*.mp4 ; MP4 video" if _maker.replay_extension() == "mp4" else "*.gif ; GIF images"])
	dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	dialog.current_file = _file_name()
	dialog.file_selected.connect(func(path: String):
		if _write(path):
			_status.text = "Saved!")
	add_child(dialog)
	dialog.popup_centered_ratio(0.6)

func _on_share(site: Dictionary):
	if is_web():
		_open_site_on_web(site)
		return
	if _shared_path == "":
		var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES).path_join(_game_name())
		DirAccess.make_dir_recursive_absolute(folder)
		var path := folder.path_join(_file_name())
		if not _write(path):
			return
		_shared_path = path
	if _copy_thread:
		return  # Still copying for the last click.
	# Copy the replay before opening the page, so it is ready to paste there. On a
	# thread: starting PowerShell takes most of a second.
	_status.text = "Copying replay..."
	_copy_thread = Thread.new()
	_copy_thread.start(_copy_file_to_clipboard.bind(_shared_path))
	while _copy_thread.is_alive():
		await get_tree().process_frame
	var copied: bool = _copy_thread.wait_to_finish()
	_copy_thread = null
	if copied:
		_status.text = "Paste replay with Ctrl+V."
	else:
		OS.shell_show_in_file_manager(_shared_path)
		_status.text = "Attach replay from Pictures."
	OS.shell_open(_site_link(site))

## Straight from the click, without waiting a frame: browsers only open the
## share sheet right after the player's click.
func _on_web_share():
	if _web_replay_base64 == "":
		_web_replay_base64 = Marshalls.raw_to_base64(_maker.replay_bytes())
	# Untyped: the function is the page's, unknown to Godot.
	var window = JavaScriptBridge.get_interface("window")
	if window and window.fruitmergeShareReplay(_web_replay_base64, _file_name(), _message, GAME_URL, _mime_type()):
		_status.text = "Pick where to share it!"
		return
	_web_download()
	_status.text = "Replay downloaded instead."

## Downloads every time, even if the player already did: the browser then shows
## the file in its downloads pop-up, ready to drag into the post.
func _open_site_on_web(site: Dictionary):
	_web_download()
	_status.text = "Drag replay from Downloads."
	await get_tree().create_timer(SITE_OPEN_DELAY).timeout
	OS.shell_open(_site_link(site))

func _web_download():
	JavaScriptBridge.download_buffer(_maker.replay_bytes(), _file_name(), _mime_type())

func _site_link(site: Dictionary) -> String:
	var link: String = site.url
	return link.replace("{text}", _message.uri_encode()).replace("{url}", GAME_URL.uri_encode())

func _exit_tree():
	if _copy_thread:
		_copy_thread.wait_to_finish()  # Under a second; can't be stopped.
		_copy_thread = null

## As a file, as copying it in the file manager does, so pasting into a web
## page's post box attaches it. Godot's clipboard only takes text, so this
## asks Windows PowerShell.
func _copy_file_to_clipboard(path: String) -> bool:
	if OS.get_name() != "Windows":
		return false
	var windows_path := ProjectSettings.globalize_path(path).replace("/", "\\").replace("'", "''")
	var exit_code := OS.execute("powershell.exe", [
		"-NoProfile", "-NonInteractive", "-Command",
		"Set-Clipboard -LiteralPath '%s'" % windows_path,
	])
	return exit_code == 0

func _write(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_status.text = "Couldn't save the replay"
		push_warning("RecapShare: can't write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_buffer(_maker.replay_bytes())
	file.close()
	return true

func _game_name() -> String:
	return ProjectSettings.get_setting("application/config/name", "game")

func _mime_type() -> String:
	return "video/mp4" if _maker.replay_extension() == "mp4" else "image/gif"

func _file_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%s-%04d%02d%02d-%02d%02d%02d.%s" % [_game_name(), t.year, t.month, t.day, t.hour, t.minute, t.second, _maker.replay_extension()]

func _make_button(text: String, color: Color) -> Button:
	var button := FruityText.make_button(text, color)
	_buttons.append(button)
	return button

func _make_icon_button(icon: Texture2D, color: Color, tooltip: String) -> Button:
	var button := FruityText.make_icon_button(icon, color, tooltip)
	_buttons.append(button)
	return button
