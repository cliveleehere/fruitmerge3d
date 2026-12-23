extends SceneTree
## Run with Godot --fixed-fps 60 -s res://tests/restart.gd (requires rendering).

func _initialize():
	preload("res://game/ui/game_over.gd")._high_score = preload("res://game/ui/high_score.gd").new("")
	await process_frame
	var music := root.get_node("Music") as AudioStreamPlayer
	assert(music.playing)
	# Cross a real Ogg loop before restarting, without waiting for the song.
	var length := music.stream.get_length()
	music.seek(length - 0.5)
	var playback := music.get_stream_playback()
	var loops := playback.get_loop_count()
	var deadline := Time.get_ticks_msec() + 5000
	while playback.get_loop_count() == loops and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(playback.get_loop_count() > loops)
	print("Native loop position ", music.get_playback_position(), " of ", length)
	change_scene_to_file("res://game/game.tscn")
	await scene_changed
	var warmup := current_scene.get_node("ModelWarmup")
	assert(warmup.get_child_count() == FruitPicker.BAGS[0].size() * 2)
	for frame in 16:
		await process_frame
	assert(not is_instance_valid(warmup))
	for i in 5:
		var game := current_scene
		var recorder := game.get_node("RecapRecorder") as RecapRecorder
		assert(recorder.gif_maker == null and recorder._view == null)
		var over = game.get_node("GameOver")
		assert(over._card == null)
		game.get_node("Cursor").spawn_fruit(true)
		for frame in 3:
			await process_frame
		var maker := recorder.gif_maker
		assert(maker != null and recorder._view != null)
		maker.use_thread = i % 2 == 0
		maker.prefer_video = false
		if i < 4:
			# Force a backlog that outlasts the normal restart delay on either
			# scheduling path, including on fast desktops.
			var image := recorder.frames[0].decode()
			for index in range(1, 256):
				recorder._add(image, index)
			recorder._events = 256
		game.get_node("OverflowDetector").force_overflow()
		for frame in 60:
			await process_frame
		assert(not over._card.visible and not over.is_processing())
		assert(maker._finishing and maker._completed > 0)
		var encoded_during_orbit := maker._completed
		while over._play_again.disabled:
			await process_frame
		assert(over._photo.is_visible_in_tree() and over.is_processing())
		assert(maker._priority)
		var progress_at_reveal := maker.progress
		var camera := game.get_node("Camera3D") as Camera3D
		var final_view := camera.transform
		for frame in 4:
			await process_frame
		assert(camera.transform == final_view)
		if i < 4:
			# Worker threads finish according to wall time, independent of simulation frames.
			var progress_deadline := Time.get_ticks_msec() + 5000
			while maker.progress <= progress_at_reveal and Time.get_ticks_msec() < progress_deadline:
				await process_frame
			assert(maker._completed > encoded_during_orbit)
			assert(maker.progress > progress_at_reveal)
			assert(maker._finishing and maker.gif.is_empty())
			assert(maker.progress > 0.0 and maker.progress < 1.0)
		else:
			if maker.gif.is_empty():
				await maker.finished
			assert(maker.gif.slice(0, 6).get_string_from_ascii() == "GIF89a")
		var picture: WeakRef = weakref(recorder.frames[0])
		over._play_again.pressed.emit()
		assert(maker._task == -1 and maker._group == -1 and maker._encoder == null and not maker.is_processing())
		assert(recorder.frames.is_empty() and picture.get_ref() == null)
		over._play_again.pressed.emit() # A second tap cannot queue another reload.
		await scene_changed
		await process_frame
		assert(not is_instance_valid(recorder) and picture.get_ref() == null)
		assert(music.playing and music.get_stream_playback() == playback)
		assert(playback.get_loop_count() > loops)
		assert(not current_scene.has_node("Music"))
		assert(not current_scene.has_node("ModelWarmup"))
	print("Five restarts kept the original music playback and released earlier replays")
	music.stop()
	playback = null
	await create_timer(0.5).timeout
	quit()
