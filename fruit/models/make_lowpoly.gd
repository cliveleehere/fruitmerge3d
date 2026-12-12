extends SceneTree
## Writes fruit/models/<name>_lowpoly.tres for every catalog fruit with a model:
## a copy cut down to about TARGET_TRIANGLES triangles, for the fruit on the
## supermarket's shelves (level/supermarket.gd). Seen small and far away, the
## full models (2,000-20,000 triangles each) would be wasted, dozens of times.
##
## Uses Godot's mesh LOD generator (an ImporterMesh), which merges vertices
## while keeping the outline, the vertex colours and the separate parts
## (stems, leaves, crowns). Making these at startup instead was slow and gave
## blobs, so they're made ahead of time like the models themselves.
##
## Regenerate after changing a model (or TARGET_TRIANGLES):
##   Godot_console.exe --headless --path . -s res://fruit/models/make_lowpoly.gd

## About how many triangles each low-poly fruit should have, all parts together.
const TARGET_TRIANGLES := 400
## The fewest triangles any one part keeps, so small parts don't vanish.
const MIN_PART_TRIANGLES := 12

func _initialize():
	for fruit: FruitData in Fruit.CATALOG.fruits:
		if fruit.mesh == null:
			continue
		var out := "res://fruit/models/%s_lowpoly.tres" % fruit.fruit_name
		var low := _simplify(fruit.mesh)
		var error := ResourceSaver.save(low, out)
		print("%s: %d -> %d triangles, %s" % [out, _triangles(fruit.mesh), _triangles(low), error_string(error)])
	quit()

func _simplify(model: Mesh) -> ArrayMesh:
	var importer := ImporterMesh.new()
	for s in model.get_surface_count():
		var arrays := model.surface_get_arrays(s)
		if arrays[Mesh.ARRAY_INDEX] == null:
			# Parts built without shared vertices (crisp facets, such as the
			# strawberry's seeds) need an index list to be simplified.
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			tool.index()
			arrays = tool.commit_to_arrays()
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, model.surface_get_material(s))
	# Merge normals across edges up to 60 degrees: keeps the shading smooth on
	# round fruit while sharp edges (stems, leaves) stay sharp.
	importer.generate_lods(60.0, 25.0, [])
	# Every part keeps the same share of its triangles, so the whole model
	# comes out at about TARGET_TRIANGLES.
	var share := minf(1.0, float(TARGET_TRIANGLES) / _triangles(model))
	var low := ArrayMesh.new()
	for s in importer.get_surface_count():
		var arrays := importer.get_surface_arrays(s)
		var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var want := maxi(MIN_PART_TRIANGLES, roundi(full.size() / 3.0 * share))
		# The level of detail closest to the wanted size (the full mesh counts).
		var best := full
		for lod in importer.get_surface_lod_count(s):
			var indices := importer.get_surface_lod_indices(s, lod)
			if absi(indices.size() - want * 3) < absi(best.size() - want * 3):
				best = indices
		low.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _compact(arrays, best))
		low.surface_set_material(low.get_surface_count() - 1, importer.get_surface_material(s))
	return low

## `arrays` with only the vertices that `indices` uses, renumbered: the LOD
## indices point into the full vertex list, which would otherwise all be kept
## (and processed for every shelf fruit).
func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var new_index_of := {}
	var kept := PackedInt32Array()
	var new_indices := PackedInt32Array()
	new_indices.resize(indices.size())
	for i in indices.size():
		var old := indices[i]
		if not new_index_of.has(old):
			new_index_of[old] = kept.size()
			kept.append(old)
		new_indices[i] = new_index_of[old]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	for type in Mesh.ARRAY_MAX:
		var data = arrays[type]
		if data == null or type == Mesh.ARRAY_INDEX:
			continue
		# Per-vertex arrays may hold several values per vertex (tangents: 4).
		var per_vertex: int = data.size() / count
		var picked = data.duplicate()
		picked.resize(kept.size() * per_vertex)
		for i in kept.size():
			for k in per_vertex:
				picked[i * per_vertex + k] = data[kept[i] * per_vertex + k]
		out[type] = picked
	out[Mesh.ARRAY_INDEX] = new_indices
	return out

func _triangles(model: Mesh) -> int:
	var total := 0
	for s in model.get_surface_count():
		var arrays := model.surface_get_arrays(s)
		var indices = arrays[Mesh.ARRAY_INDEX]
		total += (indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return total
