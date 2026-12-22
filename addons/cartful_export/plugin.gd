@tool
extends EditorPlugin

class WebMusicExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "CartfulWebMusic"

	func _export_begin(features: PackedStringArray, _debug: bool, path: String, _flags: int):
		if not features.has("web") or path.get_extension() != "html":
			return
		# The editor HTTP server rejects .mp3 but serves .pck as binary data.
		# Keep the MP3 separate from the game's pack and match web/shell.html.
		var preview := path.get_file() == "tmp_js_export.html"
		var output := path.get_base_dir().path_join("music.mp3.pck" if preview else "music.mp3")
		var error := DirAccess.copy_absolute("res://web/audio/music.mp3", output)
		if error != OK:
			push_error("Could not export %s: %s" % [output, error_string(error)])

var exporter := WebMusicExport.new()
var rendering := preload("res://addons/cartful_export/render_export.gd").new()

func _enter_tree():
	add_export_plugin(exporter)
	add_export_plugin(rendering)

func _exit_tree():
	remove_export_plugin(exporter)
	remove_export_plugin(rendering)
