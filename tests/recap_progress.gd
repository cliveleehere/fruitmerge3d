extends SceneTree

class WebShare extends RecapShare:
	func _ready():
		_build(true, true, true)
		_set_ready(false)

func _initialize():
	await process_frame
	for share: RecapShare in [RecapShare.new(), WebShare.new()]:
		await _check_share(share)
	_check_high_score()
	print("Replay progress, early sharing and high score checks passed")
	quit()

func _check_share(share: RecapShare):
	share.custom_minimum_size.x = 320
	root.add_child(share)
	var maker := GifMaker.new()
	assert(not share.is_processing())
	share.setup(maker, "test")
	assert(share.is_processing() and not share._save_button.disabled)
	assert(not share._buttons[0].disabled)
	share.set_process(false)
	await process_frame
	var share_position := share._buttons[0].position
	var save_position := share._save_button.position
	assert(share._progress.get_parent() != share._save_button)
	assert(is_equal_approx(share._progress.size.y, RecapShare.PROGRESS_HEIGHT))
	var track_rect := share._progress.get_global_rect()
	var action_rect: Rect2 = share._buttons[0].get_parent().get_global_rect()
	assert(is_equal_approx(track_rect.position.x, action_rect.position.x))
	assert(is_equal_approx(track_rect.size.x, action_rect.size.x))
	assert(share._encoding_labels.position.y + share._encoding_labels.size.y < share._progress.position.y)
	assert(share._encoding_labels.visible)
	assert(share._save_button.size.y < share._buttons[0].size.y)
	maker.progress = 0.42
	for count in [2, 3, 1]:
		share._process(0.5)
		await process_frame
		assert(share._creating.visible_characters == "Creating replay".length() + count)
		assert(share._progress.value == 42 and share._percent.text == "42%")
		assert(share._progress.size.x >= share._creating.size.x + share._percent.size.x)
	share._buttons[0].pressed.emit()
	assert(share._toast.visible and share._toast.get_child(0).text == "Almost finished!")
	share._toast.hide()
	share._save_button.pressed.emit()
	assert(share._toast.visible and share._progress.visible)
	maker.progress = 1.0
	share._process(0.01)
	assert(share._progress.value == 99)
	share.set_process(true)
	maker.gif = PackedByteArray([71, 73, 70])
	maker.finished.emit()
	await process_frame
	assert(not share.is_processing() and not share._progress.visible and not share._toast.visible)
	assert(not share._encoding_labels.visible)
	assert(not share._save_button.disabled and not share._buttons[0].disabled)
	assert(share._buttons[0].position == share_position and share._save_button.position == save_position)
	share.free()
	maker.free()

func _check_high_score():
	const HighScore = preload("res://game/ui/high_score.gd")
	var path := "res://.export/high-score-test-%d.cfg" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute("res://.export")
	var score := HighScore.new(path)
	assert(score.best == 0 and not score.record(0))
	assert(score.record(12) and score.best == 12)
	assert(not score.record(12) and not score.record(5))
	var another := HighScore.new(path)
	assert(another.best == 12 and another.record(13))
	assert(not score.record(12) and score.best == 13)
	assert(HighScore.new(path).best == 13)
	DirAccess.remove_absolute(path)
