extends SceneTree
## Baked ahead of time so the game never has to work a hull out during play
## (see FruitData.hull). Run after creating or changing a model:
##   Godot_console.exe --headless --path . -s res://fruit/models/bake_hulls.gd
##
## A fruit's data must point at its hull file once (its `hull` property);
## rebaking only rewrites the files.

func _init():
	var catalog: FruitCatalog = load("res://fruit/data/fruit_catalog.tres")
	for data in catalog.fruits:
		if data.fruit_name != "peach":
			continue
		if data.mesh == null:
			continue
		var path := "res://fruit/models/%s_hull.tres" % data.fruit_name
		var hull := Fruit.make_hull(data.mesh)
		var err := ResourceSaver.save(hull, path)
		var linked := "" if data.hull and data.hull.resource_path == path else "  (not linked: set this fruit's hull to the file)"
		print("%s: %d points, %s%s" % [path, hull.points.size(), error_string(err), linked])
	quit()

