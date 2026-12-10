extends SceneTree
## Bakes the collision hull of every fruit model in the catalog into
## fruit/models/<fruit>_hull.tres, so the game never has to work one out during
## play (see FruitData.hull). Run after creating or changing a model:
##   Godot_console.exe --headless --path . -s res://fruit/models/bake_hulls.gd
##
## A fruit's data must point at its hull file once (its `hull` property);
## rebaking only rewrites the files.

func _init():
	var catalog: FruitCatalog = load("res://fruit/fruit_catalog.tres")
	for data in catalog.fruits:
		if data.mesh == null:
			continue
		var path := "res://fruit/models/%s_hull.tres" % data.fruit_name
		var hull := Fruit.make_hull(data.mesh)
		var err := ResourceSaver.save(hull, path)
		var linked := "" if data.hull and data.hull.resource_path == path else "  (not linked: set this fruit's hull to the file)"
		print("%s: %d points, %s%s" % [path, hull.points.size(), error_string(err), linked])
	quit()
