class_name RecapShare
extends VBoxContainer
## Social sites' share links only take text, not a file. So on desktop a share
## button saves the GIF to the Pictures folder, copies it to the clipboard as a
## file (on Windows; elsewhere it shows it in the file manager instead), and
## opens the site's new-post page with a message filled in, for the player to
## paste or attach the GIF.
##
## In a web build, a share button opens the browser's share sheet with the GIF
## attached, the message and a link to the game, where the browser can share
## files (phones, and some desktop browsers); there the player picks the app,
## whichever button they pressed. Elsewhere it downloads the GIF and opens the
## site's new-post page with the message and link, for the player to attach the
## download. Browsers only let a page copy PNG pictures, not GIFs, so the
## desktop's paste trick doesn't work on the web.

## Where the web build is played, for share messages to link to.
## TODO: put the game's real web address here once it is published.
const GAME_URL := "https://example.com/fruitmerge3d"

## Share links: {text} is the message, {url} the link to the game (both
## URL-encoded). Desktop posts have no link, so {url} is empty there.
const SITES := [
	{name = "X", color = Color(0.1, 0.1, 0.12), url = "https://twitter.com/intent/tweet?text={text}&url={url}"},
	{name = "Bluesky", color = Color(0.07, 0.52, 1.0), url = "https://bsky.app/intent/compose?text={text}%20{url}"},
	{name = "Reddit", color = Color(1.0, 0.27, 0.0), url = "https://www.reddit.com/submit?title={text}&url={url}"},
]
const SAVE_COLOR := Color(0.36, 0.72, 0.16)

## Shares a GIF through the browser's share sheet. Defined on the page once;
## the GIF comes in as base64, the simplest way to hand bytes to JavaScript.
## Returns false where the browser can't share files, so the caller falls back.
const WEB_SHARE_JS := """
window.fruitmergeShareGif = function (base64, name, text, url) {
	if (!navigator.canShare) return false;
	const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
	const data = { files: [new File([bytes], name, { type: "image/gif" })], text: text, url: url };
	if (!navigator.canShare(data)) return false;
	// Rejects when the player closes the sheet without sharing: nothing to do.
	navigator.share(data).catch(() => {});
	return true;
};
"""

var _maker: GifMaker
var _message := ""
var _status: RichTextLabel
var _buttons: Array[Button] = []
## Kept so sharing again doesn't save again.
var _shared_path := ""
var _copy_thread: Thread
var _web_gif_base64 := ""

static func is_web() -> bool:
	return OS.has_feature("web")

func setup(maker: GifMaker, message: String):
	_maker = maker
	_message = message
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var save := _make_button("Download replay" if is_web() else "Save GIF", SAVE_COLOR)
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

	if is_web():
		JavaScriptBridge.eval(WEB_SHARE_JS, true)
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
	if is_web():
		JavaScriptBridge.download_buffer(_maker.gif, _file_name(), "image/gif")
		FruityText.set_text(_status, "Downloaded!")
		return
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
	if is_web():
		_share_on_web(site)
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
	OS.shell_open(_site_link(site, ""))

## Straight from the click, without waiting a frame: browsers only open the
## share sheet, a download or a new tab right after the player's click.
func _share_on_web(site: Dictionary):
	if _web_gif_base64 == "":
		_web_gif_base64 = Marshalls.raw_to_base64(_maker.gif)
	# Untyped: the function is the page's, unknown to Godot.
	var window = JavaScriptBridge.get_interface("window")
	if window and window.fruitmergeShareGif(_web_gif_base64, _file_name(), _message, GAME_URL):
		FruityText.set_text(_status, "Pick where to share it!")
		return
	JavaScriptBridge.download_buffer(_maker.gif, _file_name(), "image/gif")
	OS.shell_open(_site_link(site, GAME_URL))
	FruityText.set_text(_status, "GIF downloaded:\nattach it to your post!")

func _site_link(site: Dictionary, game_url: String) -> String:
	var link: String = site.url
	if game_url == "":
		# No link to add: drop its parameter, or the space before it.
		link = link.replace("&url={url}", "").replace("%20{url}", "")
	return link.replace("{text}", _message.uri_encode()).replace("{url}", game_url.uri_encode())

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

func _make_button(text: String, color: Color) -> Button:
	var button := FruityText.make_button(text, color)
	_buttons.append(button)
	return button
