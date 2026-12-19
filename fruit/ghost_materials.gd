@tool
extends RefCounted
## Keep desktop exports and editor previews on the same material recipe.

static func build(model: Mesh) -> Array:
	var copies := []
	for i in model.get_surface_count():
		var original := model.surface_get_material(i) as BaseMaterial3D
		var copy: BaseMaterial3D = original.duplicate() if original else StandardMaterial3D.new()
		make_see_through(copy)
		# StandardMaterial3D emission ignores vertex colors. Sample each
		# surface separately so leaves and seeds keep their own tint.
		if copy.albedo_texture:
			copy.emission_texture = copy.albedo_texture
		elif copy.vertex_color_use_as_albedo:
			var colors = model.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
			if colors != null and not colors.is_empty():
				var tint := Color(0, 0, 0, 0)
				var samples := mini(64, colors.size())
				for j in samples:
					tint += colors[floori(j * float(colors.size()) / samples)]
				copy.emission = copy.albedo_color * (tint / float(samples))
		# Draw the surfaces in order, body (surface 0) first, so details lying
		# on it (seeds, leaves) are drawn over it rather than under it.
		copy.render_priority = i
		copies.append(copy)
	return copies

static func make_see_through(material: BaseMaterial3D):
	# The depth pre-pass hides the fruit's own back and inner parts, so it fades
	# as one solid shape.
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	material.emission_enabled = true
	material.emission = material.albedo_color
	material.emission_energy_multiplier = 0.1
