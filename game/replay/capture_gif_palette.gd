extends SceneTree
## Run with --fixed-fps 60 --disable-vsync --resolution 640x360 -s res://game/replay/capture_gif_palette.gd
## Save lossless replay frames before palette mapping. The last round is held out.
const DIR := "res://.godot/gif_samples/"

func _initialize():
	await process_frame
	root.get_node("Music").stop()
	DirAccess.make_dir_recursive_absolute(DIR)
	var samples := PackedStringArray()
	for round_index in 5:
		seed(12345 + round_index)
		change_scene_to_file("res://game/game.tscn")
		await scene_changed
		var cursor = current_scene.get_node("Cursor")
		var recorder := current_scene.get_node("RecapRecorder") as RecapRecorder
		var field := PlayField.find(self)
		var rng := RandomNumberGenerator.new()
		rng.seed = 452 + round_index
		var count := 0
		for turn in 44:
			if recorder._stopped:
				break
			var point := Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
			cursor._move_line_to(field.global_position + point * field.half_width)
			# Supplement normal play with late fruit that rarely spawn in short rounds.
			if round_index == 3 or (round_index == 4 and turn >= 24):
				var tier := turn if round_index == 3 else 10 - (turn - 24)
				if tier < 0 or tier >= Fruit.CATALOG.fruits.size():
					break
				cursor.drop(Fruit.CATALOG.fruits[tier], rng.randf_range(0, TAU))
			else:
				cursor.spawn_fruit()
			for tick in 38:
				await physics_frame
			if recorder.frames.size() > count:
				for i in range(count, recorder.frames.size()):
					var frame := recorder.frames[i].decode()
					var path := DIR + "%d_%03d.png" % [round_index, i]
					if frame.save_png(path) != OK:
						quit(1)
						return
					if round_index < 4:
						samples.append(path.get_file())
				count = recorder.frames.size()
		print("Round ", round_index, " drops ", cursor.drop_count, " captured ", count)
		if round_index == 0:
			var footer := await recorder.gif_maker._draw_frame(Vector2i(240,240), GifMaker.caption(128))
			if footer.save_png(DIR + "footer.png") != OK:
				quit(1)
				return
		recorder.discard()
	# Only use this run's frames, even if an earlier round lasted longer.
	var manifest := FileAccess.open(DIR + "samples.txt", FileAccess.WRITE)
	manifest.store_string("\n".join(samples))
	manifest.close()
	quit()
