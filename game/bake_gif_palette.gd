extends SceneTree
## Bake once with --headless -s res://game/bake_gif_palette.gd. Use the
## representative trailer replay so even early frames know late fruit colours.
func _initialize():
	var gif := FileAccess.get_file_as_bytes("res://marketing/Cartful-Replay.gif")
	if gif.size() < 781 or (gif[10] & 0x87) != 0x87:
		push_error("Expected a GIF with a global 256-colour palette")
		quit(1)
		return
	# Three rows of palette bytes, then one index for each RGB555 colour.
	var data := gif.slice(13, 781)
	for key in 32768:
		var r := (key >> 10) * 8 + 4
		var g := ((key >> 5) & 31) * 8 + 4
		var b := (key & 31) * 8 + 4
		var best := 0
		var distance := 1 << 30
		# Reserve the last entry for the transparent corners.
		for i in GifEncoder.TRANSPARENT:
			var dr := data[i * 3] - r
			var dg := data[i * 3 + 1] - g
			var db := data[i * 3 + 2] - b
			var d := dr * dr + dg * dg + db * db
			if d < distance:
				best = i
				distance = d
		data.append(best)
	var table := Image.create_from_data(256, 131, false, Image.FORMAT_R8, data)
	quit(ResourceSaver.save(table, "res://game/gif_palette.res", ResourceSaver.FLAG_COMPRESS))
