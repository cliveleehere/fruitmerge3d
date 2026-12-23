extends SceneTree

func _initialize():
	await process_frame
	var share := RecapShare.new()
	root.add_child(share)
	var maker := GifMaker.new()
	assert(not share.is_processing())
	share.setup(maker, "test")
	assert(share.is_processing() and share._save_button.disabled)
	share.set_process(false)
	await process_frame
	var width := share._save_button.size.x
	maker.progress = 0.42
	for count in [2, 3, 1]:
		share._process(0.5)
		await process_frame
		assert(share._creating.visible_characters == "Creating replay".length() + count)
		assert(share._progress.value == 42 and share._percent.text == "42%")
		assert(share._save_button.size.x == width)
		assert(share._save_button.get_rect().size.x > share._progress.size.x)
		assert(share._progress.size.x >= share._creating.size.x + share._percent.size.x)
	maker.progress = 1.0
	share._process(0.01)
	assert(share._progress.value == 99)
	share.set_process(true)
	maker.finished.emit()
	assert(not share.is_processing() and not share._progress.visible)
	assert(not share._save_button.disabled and share._save_button.text == "Save replay")
	share.free()
	maker.free()
	print("Replay progress checks passed")
	quit()
