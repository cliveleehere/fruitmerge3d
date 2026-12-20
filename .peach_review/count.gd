extends SceneTree
func _initialize():
	for m in [preload("res://fruit/models/peach.tres"),preload("res://fruit/models/peach_lowpoly.tres")]:
		var total := 0
		for i in m.get_surface_count():
			var count = maxi(m.surface_get_array_index_len(i),m.surface_get_array_len(i))/3
			print(i," ",count)
			total += count
		print("total ", total)
	quit()

