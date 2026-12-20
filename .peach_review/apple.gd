extends SceneTree
func _initialize():
	for m in [preload("res://fruit/models/apple.tres"),preload("res://.peach_review/lower.gd").new().build()]:
		var hull = preload("res://fruit/models/apple_hull.tres") if m.resource_path else Fruit.make_hull(m)
		var body = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var top = -1.0
		for v in body:
			top = maxf(top,v.y)
		print("body top ",top)
		var arr = m.surface_get_arrays(1)
		var leaves = 0
		var stems = 0
		for p in hull.points:
			for j in arr[0].size():
				if p.distance_to(arr[0][j]) < 0.001:
					if m.resource_path: print("apple accessory ",p)
					if arr[3][j].g > arr[3][j].r:
						leaves += 1
					else:
						stems += 1
					break
		print("leaf ",leaves," stem ",stems," total ",hull.points.size())
	quit()

