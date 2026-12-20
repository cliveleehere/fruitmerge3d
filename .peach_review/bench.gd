extends SceneTree
func _initialize():
	call_deferred("measure")
func measure():
	var old := preload("res://.peach_review/before.tres")
	var new_model := preload("res://fruit/models/peach.tres")
	var view := SubViewport.new()
	view.size = Vector2i(1280,720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	root.add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 9.0
	cam.position.z = 12
	view.add_child(cam)
	view.add_child(DirectionalLight3D.new())
	var models := []
	for i in 144:
		var m := MeshInstance3D.new()
		view.add_child(m)
		m.position = Vector3(i%16-7.5,i/16-4,0)
		m.rotation.y = i * 0.5
		models.append(m)
	var times := [[],[]]
	for k in [0,1,1,0,1,0,0,1]:
		for m in models:
			m.mesh = [old,new_model][k]
		for i in 24:
			await RenderingServer.frame_post_draw
		var t := Time.get_ticks_usec()
		for i in 96:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			times[k].append(now-t)
			t = now
		print(k," draws ",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," primitives ",view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	for row in times:
		row.sort()
		print("frame us median ",row[row.size()/2]," p95 ",row[int(row.size()*.95)])
	quit()
