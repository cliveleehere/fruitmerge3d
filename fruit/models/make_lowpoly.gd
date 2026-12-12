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
## Parts (fruit name -> surface indices) that get their own triangle budget
## instead of their share of TARGET_TRIANGLES. The pineapple's crown is many
## thin leaves: its share (12 triangles) left one spike.
const PART_TRIANGLES := {pineapple = {1: 160}}
## Parts (fruit name -> surface index -> factor) grown about the point where
## they meet the rest of the fruit, so they still show on the shelf.
const PART_GROW := {pineapple = {1: 1.4}}
## Parts (fruit name -> surface indices) rebuilt as a smooth barrel with faint
## spiral bands, filling the part's box. The pineapple's diamond fruitlets
## can't survive a few hundred vertices: what's left of their colours lands at
## random and reads as dirty blotches, and the leftover bumps shade unevenly.
## Bands need evenly spaced vertices, so the decimated part can't carry them.
const BANDED_PARTS := {pineapple = [0]}
## Banded barrels: segments around, rings along, and how many bands.
const BAND_SEGMENTS := 24
const BAND_RINGS := 14
const BANDS := 4
## How far the bands darken the body colour: faint, so they read as texture
## rather than stripes.
const BAND_STRENGTH := 0.22

func _initialize():
	for fruit: FruitData in Fruit.CATALOG.fruits:
		if fruit.mesh == null:
			continue
		var out := "res://fruit/models/%s_lowpoly.tres" % fruit.fruit_name
		var low := _simplify(fruit.mesh, fruit.fruit_name)
		var error := ResourceSaver.save(low, out)
		print("%s: %d -> %d triangles, %s" % [out, _triangles(fruit.mesh), _triangles(low), error_string(error)])
	quit()

func _simplify(model: Mesh, fruit_name: String) -> ArrayMesh:
	var budgets: Dictionary = PART_TRIANGLES.get(fruit_name, {})
	var grow: Dictionary = PART_GROW.get(fruit_name, {})
	var banded: Array = BANDED_PARTS.get(fruit_name, [])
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
		var want: int = budgets.get(s, maxi(MIN_PART_TRIANGLES, roundi(full.size() / 3.0 * share)))
		# The level of detail closest to the wanted size (the full mesh counts).
		var best := full
		for lod in importer.get_surface_lod_count(s):
			var indices := importer.get_surface_lod_indices(s, lod)
			if absi(indices.size() - want * 3) < absi(best.size() - want * 3):
				best = indices
		var part := _banded_barrel(arrays) if s in banded else _compact(arrays, best)
		if grow.has(s):
			_grow(part, grow[s])
		var material := importer.get_surface_material(s)
		# The supermarket draws every shelf part with its own one-sided
		# material, so parts meant to show both sides (thin leaves) carry a
		# back face of their own.
		if material is BaseMaterial3D and material.cull_mode == BaseMaterial3D.CULL_DISABLED:
			part = _double_sided(part)
		low.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
		low.surface_set_material(low.get_surface_count() - 1, material)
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

## A smooth barrel filling the box of the part `arrays`, its axis along the
## box's longest side, painted the part's lighter colours with faint bands
## spiralling round it. Evenly spaced vertices keep the bands even, and the
## normals come from the smooth shape, so it shades cleanly.
func _banded_barrel(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	var base := _light_color(arrays[Mesh.ARRAY_COLOR])
	var long := box.get_longest_axis_index()
	var axis := Vector3.ZERO
	axis[long] = 1.0
	var u := Vector3.ZERO
	u[(long + 1) % 3] = 1.0
	var v := axis.cross(u)
	var center := box.get_center()
	var half_length := box.size[long] * 0.5
	var radius_u := absf(box.size.dot(u)) * 0.5
	var radius_v := absf(box.size.dot(v)) * 0.5
	var radius := (radius_u + radius_v) * 0.5
	var out_points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for ring in BAND_RINGS + 1:
		var phi := PI * ring / BAND_RINGS
		var s := maxf(sin(phi), 0.001)
		# Fuller than an ellipse (sin^0.6), like the fruit: a barrel with
		# rounded ends.
		var along := -cos(phi) * half_length
		var bulge := pow(s, 0.6)
		# Outward normal in the (along, out) plane: the profile's tangent
		# turned a quarter.
		var d_along := sin(phi) * half_length
		var d_out := radius * 0.6 * pow(s, -0.4) * cos(phi)
		var flat := Vector2(-d_out, d_along).normalized()
		for segment in BAND_SEGMENTS + 1:
			var theta := TAU * segment / BAND_SEGMENTS
			var round_dir := u * cos(theta) + v * sin(theta)
			out_points.append(center + axis * along + (u * cos(theta) * radius_u + v * sin(theta) * radius_v) * bulge)
			normals.append((axis * flat.x + round_dir * flat.y).normalized())
			# Bands at about 45 degrees: one turn of phase per circumference
			# travelled along the fruit.
			var phase := BANDS * (theta + along / radius)
			colors.append(base.darkened(BAND_STRENGTH * smoothstep(0.3, 1.0, cos(phase))))
	var indices := PackedInt32Array()
	var row := BAND_SEGMENTS + 1
	for ring in BAND_RINGS:
		for segment in BAND_SEGMENTS:
			var a := ring * row + segment
			for tri in [[a, a + row, a + 1], [a + 1, a + row, a + row + 1]]:
				# Front faces wind clockwise; flip any triangle facing inward.
				var face := (out_points[tri[2]] - out_points[tri[0]]).cross(out_points[tri[1]] - out_points[tri[0]])
				if face.dot(normals[tri[0]] + normals[tri[1]] + normals[tri[2]]) < 0.0:
					tri = [tri[0], tri[2], tri[1]]
				indices.append_array(tri)
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = out_points
	result[Mesh.ARRAY_NORMAL] = normals
	result[Mesh.ARRAY_COLOR] = colors
	result[Mesh.ARRAY_INDEX] = indices
	return result

## The average of the lighter half of `colors`: a plain average is muddied by
## the dark creases between a pattern's bright parts.
func _light_color(colors: PackedColorArray) -> Color:
	var average := Color(0, 0, 0, 0)
	for color in colors:
		average += color
	average /= colors.size()
	var light := Color(0, 0, 0, 0)
	var count := 0
	for color in colors:
		if color.get_luminance() >= average.get_luminance():
			light += color
			count += 1
	light /= maxi(1, count)
	light.a = 1.0
	return light

## Grows the part `arrays` by `factor` about the point of its box nearest the
## model's centre: where it joins the rest of the fruit, so it stays attached.
func _grow(arrays: Array, factor: float):
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	var anchor := Vector3.ZERO.clamp(box.position, box.end)
	for i in points.size():
		points[i] = anchor + (points[i] - anchor) * factor
	arrays[Mesh.ARRAY_VERTEX] = points

## The part `arrays` with every triangle also facing the other way: a copy of
## each vertex with its normal reversed, and the triangles wound backwards.
func _double_sided(arrays: Array) -> Array:
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	var out := arrays.duplicate()
	for type in Mesh.ARRAY_MAX:
		if out[type] == null or type == Mesh.ARRAY_INDEX:
			continue
		var data = out[type].duplicate()
		data.append_array(out[type])
		out[type] = data
	var normals: PackedVector3Array = out[Mesh.ARRAY_NORMAL]
	for i in range(count, normals.size()):
		normals[i] = -normals[i]
	out[Mesh.ARRAY_NORMAL] = normals
	# Tangents would follow the old normals; nothing here uses them.
	out[Mesh.ARRAY_TANGENT] = null
	var indices: PackedInt32Array = out[Mesh.ARRAY_INDEX].duplicate()
	var front := indices.size()
	for t in range(0, front, 3):
		indices.append_array([indices[t] + count, indices[t + 2] + count, indices[t + 1] + count])
	out[Mesh.ARRAY_INDEX] = indices
	return out

func _triangles(model: Mesh) -> int:
	var total := 0
	for s in model.get_surface_count():
		var arrays := model.surface_get_arrays(s)
		var indices = arrays[Mesh.ARRAY_INDEX]
		total += (indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return total
