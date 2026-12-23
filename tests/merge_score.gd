extends SceneTree
## Run with Godot --headless -s res://tests/merge_score.gd

func _initialize():
	await process_frame
	change_scene_to_file("res://game/game.tscn")
	await scene_changed
	var cursor = current_scene.get_node("Cursor")
	var counter = current_scene.get_node("MergeCounter")
	var over = current_scene.get_node("GameOver")
	assert(GifMaker.caption(0) == "0 fruits merged!")
	assert(GifMaker.caption(1) == "1 fruits merged!")
	assert(counter._chain_panel.visible and counter._chain_label.get_parsed_text() == "0x")
	assert(counter._chain_clock._fraction == 0.0)
	assert(counter.power_charge == 0)
	cursor.spawn_fruit()
	assert(cursor.drop_count == 1 and counter.merges == 0)
	var source := get_first_node_in_group(Fruit.GROUP) as Fruit
	var result := Fruit.new()
	result.data = Fruit.CATALOG.fruits[1]
	source.merged.emit(result)
	assert(counter._chain_count == 1 and counter._chain_panel.visible)
	assert(counter._chain_label.get_parsed_text() == "1x" and counter._chain_clock._fraction == 1.0)
	assert(counter.power_charge == 1)
	result.data = Fruit.CATALOG.fruits[-1]
	source.merged.emit(result)
	assert(counter._chain_panel.visible and counter._chain_label.get_parsed_text() == "2x")
	assert(counter._chain_clock._fraction == 1.0)
	assert(counter.power_charge == 4)
	for i in 18:
		await process_frame
	assert(counter._chain_clock._fraction > 0.0 and counter._chain_clock._fraction < 0.5)
	source.merged.emit(null)
	assert(counter.merges == 3 and counter.watermelons == 1)
	assert(counter._count_label.get_parsed_text() == "3")
	assert(counter._chain_label.get_parsed_text() == "3x")
	assert(counter._chain_clock._fraction == 1.0)
	assert(counter.power_charge == 9)
	for i in 18:
		await process_frame
	assert(counter._chain_count == 3 and counter._chain_panel.visible)
	for i in 18:
		await process_frame
	assert(counter._chain_count == 0 and counter._chain_panel.visible)
	assert(counter._chain_label.get_parsed_text() == "0x" and counter._chain_clock._fraction == 0.0)
	assert(counter.power_charge == 9)
	source.merged.emit(null)
	assert(counter._chain_count == 1 and counter._chain_panel.visible)
	assert(counter._chain_label.get_parsed_text() == "1x" and counter._chain_clock._fraction == 1.0)
	assert(counter.power_charge == 10)
	current_scene.get_node("OverflowDetector").force_overflow()
	source.merged.emit(result)
	assert(counter._chain_count == 0 and counter._chain_panel.visible)
	assert(counter._chain_label.get_parsed_text() == "0x" and counter._chain_clock._fraction == 0.0)
	assert(counter.merges == 4 and counter.watermelons == 1)
	assert(counter.power_charge == 10)
	assert(over._score_label.get_parsed_text() == "4 fruits merged!")
	assert(over._photo_caption.get_parsed_text() == "4 fruits merged!")
	result.free()
	reload_current_scene()
	await scene_changed
	assert(current_scene.get_node("MergeCounter").merges == 0)
	counter = current_scene.get_node("MergeCounter")
	assert(counter._chain_panel.visible and counter._chain_label.get_parsed_text() == "0x")
	assert(counter._chain_clock._fraction == 0.0)
	assert(counter.power_charge == 0)
	for i in 7:
		counter._on_merged(null)
	assert(counter.power_charge == 49)
	counter._on_merged(null)
	assert(counter.power_charge == 50 and counter._power_bar._charge == 50)
	counter._on_merged(null)
	assert(counter.power_charge == 50)
	print("Merge score, chain, power charge, clear, overflow, recap and restart checks passed")
	quit()
