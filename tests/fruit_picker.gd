extends SceneTree
## Run with Godot --headless -s res://tests/fruit_picker.gd

const END_DROPS := [4, 8, 17, 33, 56, 86, 117, 149, 181]

func _initialize():
	await process_frame
	root.add_child(preload("res://level/cart/level.tscn").instantiate())
	for previews in [1, 3, 5]:
		var cursor = preload("res://cursor/cursor.tscn").instantiate()
		cursor.upcoming_count = previews
		root.add_child(cursor)
		var drops := 0
		for i in END_DROPS.size():
			var end_drop: int = END_DROPS[i]
			var stage := mini(i, FruitPicker.BAGS.size() - 1)
			var remaining: Array = FruitPicker.BAGS[stage].duplicate()
			while drops < end_drop:
				var tier := Fruit.CATALOG.index_of(cursor.next_fruit)
				if tier < 0 or tier >= remaining.size() or tier >= Fruit.CATALOG.fruits.size() - 1:
					push_error("Unexpected tier %d after drop %d" % [tier, drops])
					quit(1)
					return
				remaining[tier] -= 1
				var expected = cursor.upcoming.front()
				cursor._advance_queue(true)
				if cursor.next_fruit != expected or cursor.upcoming.size() != previews:
					push_error("Preview mismatch after drop %d" % drops)
					quit(1)
					return
				drops += 1
			if remaining.count(0) != remaining.size():
				push_error("Incorrect bag contents after drop %d" % drops)
				quit(1)
				return
		cursor.free()
	print("Checked all bags and the repeating final bag with 1, 3 and 5 previews.")
	quit()
