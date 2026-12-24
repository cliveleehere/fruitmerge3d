extends SceneTree
const Overlay = preload("res://game/ui/game_over.gd")
## Run with Godot --headless -s res://tests/merge_score.gd

func _initialize():
	preload("res://game/ui/game_over.gd")._high_score = preload("res://game/ui/high_score.gd").new("")
	await process_frame
	change_scene_to_file("res://game/game.tscn")
	await scene_changed
	var cursor = current_scene.get_node("Cursor")
	var counter = current_scene.get_node("MergeCounter")
	var over = current_scene.get_node("GameOver")
	assert(GifMaker.caption(0) == "0 fruits merged!")
	assert(GifMaker.caption(1) == "1 fruits merged!")
	cursor.spawn_fruit()
	assert(cursor.drop_count == 1 and counter.merges == 0)
	var source := get_first_node_in_group(Fruit.GROUP) as Fruit
	var result := Fruit.new()
	result.data = Fruit.CATALOG.fruits[1]
	source.merged.emit(result)
	result.data = Fruit.CATALOG.fruits[-1]
	source.merged.emit(result)
	source.merged.emit(null)
	assert(counter.merges == 3 and counter.watermelons == 1)
	assert(counter._count_label.get_parsed_text() == "3")
	current_scene.get_node("OverflowDetector").force_overflow()
	source.merged.emit(result)
	assert(counter.merges == 3 and counter.watermelons == 1)
	assert(over._photo_caption.get_parsed_text() == "3 fruits merged!")
	assert(over._record_label.text == "3 merged")
	assert(over._record_label.get_parent().get_child(1) is Overlay.RecordBadge)
	result.free()
	reload_current_scene()
	await scene_changed
	assert(current_scene.get_node("MergeCounter").merges == 0)
	current_scene.get_node("GameOver").recorder = null
	current_scene.get_node("OverflowDetector").force_overflow()
	var label = current_scene.get_node("GameOver")._record_label
	assert(label.text == "0 merged")
	assert(label.get_parent().get_child(1).text.ends_with("3 away from best"))
	reload_current_scene()
	await scene_changed
	var f5 := InputEventKey.new()
	f5.physical_keycode = KEY_F5
	f5.pressed = true
	current_scene.get_node("DebugTools")._input(f5)
	assert(current_scene.get_node("OverflowDetector").has_overflowed())
	assert(current_scene.get_node("MergeCounter").merges == 4)
	assert(current_scene.get_node("GameOver")._record_label.text == "4 merged")
	print("Merge score, clear, overflow, recap and restart checks passed")
	quit()
