extends SceneTree
## Run with --main-pack <pack> -s <absolute script path> --fixed-fps 60
## --disable-vsync --resolution 960x540 -- <absolute screenshot prefix>
## Fixed simulation steps keep the two captures at the same point in the fade.

func _initialize():
	await process_frame
	root.get_node("Music").stop()
	seed(12345)
	var start := Time.get_ticks_usec()
	var game := (load("res://game/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	print("Scene load and setup (us): ", Time.get_ticks_usec() - start,
		", cart meshes: ", game.get_node("level-scene/Cart").get_child_count())
	var args := OS.get_cmdline_user_args()
	for frame in 150:
		await RenderingServer.frame_post_draw
		if not args.is_empty() and frame in [25, 78, 145]:
			var file := "%s-%d.png" % [args[0], frame]
			var error := root.get_texture().get_image().save_png(file)
			assert(error == OK)
	var costs := []
	var draws := []
	var previous := Time.get_ticks_usec()
	for frame in 240:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		costs.append(now - previous)
		previous = now
		draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	costs.sort()
	draws.sort()
	print("Median draws: ", draws[120], ", wall time per frame (us) median: ", costs[120], ", p95: ", costs[228])
	quit()
