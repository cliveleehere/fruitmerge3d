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
const SAVE_COLOR := Color(0.28, 0.24, 0.32)
const CREATING_LABEL := "Creating replay..."
const DOT_INTERVAL := 0.5
const SHARE_COLOR := Color(0.55, 0.3, 0.85)
## Keep the site shortcuts compact beside the browser's native Share action.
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
var _progress: ProgressBar
var _creating: Label
var _percent: Label
var _dot_time := 0.0
var _dots := 1
var _feedback_slot: Control
var _toast: PanelContainer
var _toast_tween: Tween
var _available := false
var _buttons: Array[Button] = []
## Kept so sharing again doesn't save again.
var _shared_path := ""
var _copy_thread: Thread
var _web_replay_base64 := ""

static func is_web() -> bool:
	return OS.has_feature("web")

static func is_phone() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios")

## Build the layout before the final capture finishes so it holds its place.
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
	_build_progress()

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	if web and can_share_files:
		var share := _make_button("Share replay", SHARE_COLOR, 24)
		share.icon = SHARE_ICON
		share.add_theme_constant_override("icon_max_width", 24)
		share.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		share.pressed.connect(_on_web_share)
		row.add_child(share)
	if not (web and can_share_files and phone):
		for site in SITES:
			if web and not site.get("web", true):
				continue
			var button: Button
			if web and can_share_files:
				button = _make_icon_button(site.icon, site.color, site.name) if site.has("icon") \
					else _make_button(site.name, site.color, 20)
				button.custom_minimum_size.x = SMALL_BUTTON_WIDTH
			else:
				button = _make_button(site.name, site.color, 20)
				if site.has("icon"):
					button.icon = site.icon
					button.add_theme_constant_override("icon_max_width", 20)
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.tooltip_text = "Share on %s" % site.name
			button.pressed.connect(_on_share.bind(site))
			row.add_child(button)

	_save_button = FruityText.make_button("Download replay" if web else "Save replay", SAVE_COLOR, 16)
	_save_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_save_button.pressed.connect(_on_save)
	add_child(_save_button)

func _build_progress():
	# The status replaces the progress bar in its fixed slot at completion.
	# This keeps the share and restart buttons in place during encoding.
	_feedback_slot = Control.new()
	_feedback_slot.custom_minimum_size.y = 32
	_feedback_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feedback_slot)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_slot.add_child(_progress)
	_progress.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#302639")
	background.border_color = FruityText.OUTLINE_COLOR
	background.set_border_width_all(2)
	background.set_corner_radius_all(10)
	_progress.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(8)
	fill.bg_color = SHARE_COLOR
	_progress.add_theme_stylebox_override("fill", fill)

	var labels := HBoxContainer.new()
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.add_child(labels)
	labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_creating = FruityText.make_plain_label(CREATING_LABEL)
	_percent = FruityText.make_plain_label("100%")
	for label in [_creating, _percent]:
		label.add_theme_font_size_override("font_size", 17)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		labels.add_child(label)
	_percent.custom_minimum_size = _percent.get_minimum_size()
	_feedback_slot.custom_minimum_size = _feedback_slot.custom_minimum_size.max(labels.get_minimum_size() + Vector2(12, 6))
	_status = FruityText.make_plain_label("Replay ready!")
	_status.add_theme_font_size_override("font_size", 17)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_slot.add_child(_status)
	_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# A short, non-modal pop-up keeps the progress visible and lets players
	# retry the share action as soon as the browser can open its share sheet.
	_toast = PanelContainer.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.z_index = 10
	var style := StyleBoxFlat.new()
	style.bg_color = SHARE_COLOR
	style.border_color = FruityText.OUTLINE_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 5
	_toast.add_theme_stylebox_override("panel", style)
	var notice := FruityText.make_plain_label("Almost finished!")
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_child(notice)
	_feedback_slot.add_child(_toast)
	_toast.hide()

func _can_share() -> bool:
	if _available:
		return true
	if _maker:
		_show_wait_notice()
	return false

func _show_wait_notice():
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.show()
	_toast.modulate.a = 1.0
	_toast.reset_size()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_KEEP_SIZE)
	_toast.position.y = -_toast.size.y - 6
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.25)
	_toast_tween.tween_callback(_toast.hide)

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
	_available = available
	for button in _buttons:
		button.disabled = _maker == null
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _maker else Control.CURSOR_ARROW
	_save_button.disabled = not available
	_save_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW
	_progress.visible = not available
	_status.visible = available
	set_process(not available and _maker != null)
	if available:
		if _toast_tween and _toast_tween.is_valid():
			_toast_tween.kill()
		_toast.hide()
	else:
		_progress.value = 0
		_percent.text = "0%"
		_dots = 1
		_creating.visible_characters = _creating.text.length() - 2
		_dot_time = 0.0

func _on_save():
	if not _available:
		return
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
	if not _can_share():
		return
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
	if not _can_share():
		return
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

func _make_button(text: String, color: Color, font_size := 17) -> Button:
	var button := FruityText.make_button(text, color, font_size)
	_buttons.append(button)
	return button

func _make_icon_button(icon: Texture2D, color: Color, tooltip: String) -> Button:
	var button := FruityText.make_icon_button(icon, color, tooltip)
	_buttons.append(button)
	return button
