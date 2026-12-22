@tool
extends EditorExportPlugin
const GhostMaterials = preload("res://fruit/ghost_materials.gd")
const WEB := "res://web/render/"
const ANDROID_TEST_PROBE := "res://addons/cartful_export/android_web_probe.gd"
const DESKTOP_SHADERS := [
	"res://cursor/cursor.gdshader", "res://cursor/drop_shadow.gdshader",
	"res://level/cart/cart_side.gdshader", "res://level/cart/cart_frame.gdshader",
	"res://level/cart/cart_floor.gdshader", "res://level/cart/cart_fade.gdshaderinc",
	"res://level/cart/cart_wire_shadows.gdshaderinc",
]

var _web := false
var _android_web_tests := false

func _get_name() -> String:
	return "CartfulRendering"

func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int):
	_web = features.has("web")
	_android_web_tests = _web and features.has("android_web_tests")

func _begin_customize_scenes(_platform: EditorExportPlatform, features: PackedStringArray) -> bool:
	return _web or features.has("pc")

func _begin_customize_resources(_platform: EditorExportPlatform, features: PackedStringArray) -> bool:
	return _web or features.has("pc")

func _get_customization_configuration_hash() -> int:
	# Godot caches customized scenes even when a builder's source changes.
	var inputs := "web" if _web else "desktop"
	if _android_web_tests:
		inputs += "android_web_tests" + FileAccess.get_md5(ANDROID_TEST_PROBE)
	for path in [get_script().resource_path, "res://level/cart/play_field.gd", "res://level/cart/level.tscn",
			"res://level/store/supermarket.gd", "res://level/store/shelf_shadows.gd", "res://game/ui/fruity_text.gd",
			"res://game/confetti.gd", "res://cursor/cursor.gd", "res://fruit/ghost_materials.gd"]:
		inputs += FileAccess.get_md5(path)
	# Shelf transforms depend on the baked fruit bounds, including their resting pose.
	for file in DirAccess.get_files_at("res://fruit/models"):
		if file.ends_with("_lowpoly.tres"):
			inputs += FileAccess.get_md5("res://fruit/models/" + file)
	return inputs.hash()

func _customize_scene(scene: Node, path: String) -> Node:
	if _web and path == "res://cursor/cursor.tscn":
		var shadow := ShaderMaterial.new()
		shadow.shader = load(WEB + "drop_shadow.gdshader")
		scene.set_meta(&"shadow_material", shadow)
		scene.set_meta(&"shadow_volume", _bake_shape(scene.get_script().shadow_volume(), {}))
		var line := scene.get_node("MeshInstance3D") as MeshInstance3D
		line.mesh = _bake_shape(line.mesh, {})
		var dashes := line.get_active_material(0).duplicate() as ShaderMaterial
		dashes.shader = load(WEB + "cursor.gdshader")
		line.mesh.surface_set_material(0, dashes)
		return scene
	if path == "res://level/cart/level.tscn":
		var field := scene as PlayField
		var texture: Texture2D
		if _web:
			var mask := _bake_mask(field)
			mask.generate_mipmaps()
			texture = ImageTexture.create_from_image(mask)
		field.bake_cart(texture)
		_batch_cart(field.get_node("Cart"), field)
		return field
	if path != "res://game/game.tscn":
		return null
	if _web:
		for node in scene.get_children():
			if node is DirectionalLight3D:
				node.free()
	var level := scene.get_node("level-scene") as PlayField
	var store := scene.get_node("Supermarket") as Node3D
	store.position = level.position + Vector3.UP * (level.floor_y - level.ground_clearance)
	store.build_store(_web, true, level.half_width)
	_pack_store(store, scene, {})
	if not _web:
		return scene
	var confetti := scene.get_node("Confetti")
	var particles: Dictionary = confetti.get_script().particle_resources()
	particles.card = _bake_shape(particles.card, {})
	confetti.set_meta(&"particles", particles)
	if _android_web_tests:
		var probe := Node.new()
		probe.name = "AndroidWebProbe"
		probe.set_script(load(ANDROID_TEST_PROBE))
		scene.add_child(probe)
		probe.owner = scene
	return scene

## Combine the tubes, joints and spokes in cart space. A separate draw per
## material preserves the individual wall, wire, rim, post and handle fades.
func _batch_cart(cart: Node3D, root: Node):
	var batches := {}
	for part: MeshInstance3D in cart.get_children():
		var material := part.get_active_material(0)
		if not batches.has(material):
			batches[material] = SurfaceTool.new()
		batches[material].append_from(part.mesh, 0, part.transform)
		part.free()
	for material in batches:
		var batch := MeshInstance3D.new()
		batch.mesh = batches[material].commit()
		batch.material_override = material
		if _web:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cart.add_child(batch, true)
		batch.owner = root

func _pack_store(parent: Node, root: Node, shapes: Dictionary):
	for child in parent.get_children():
		if child is MeshInstance3D:
			child.mesh = _bake_shape(child.mesh, shapes)
		elif child is MultiMeshInstance3D:
			child.multimesh.mesh = _bake_shape(child.multimesh.mesh, shapes)
		child.owner = root
		_pack_store(child, root, shapes)

func _bake_shape(mesh: Mesh, cache: Dictionary) -> Mesh:
	if not mesh is PrimitiveMesh:
		return mesh
	if not cache.has(mesh):
		var baked := ArrayMesh.new()
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0))
		baked.surface_set_material(0, mesh.surface_get_material(0))
		cache[mesh] = baked
	return cache[mesh]

func _customize_resource(resource: Resource, path: String) -> Resource:
	if not resource is ArrayMesh or not path.begins_with("res://fruit/models/"):
		return null
	if not _web and path.ends_with("_lowpoly.tres"):
		return null
	var model := resource.duplicate() as ArrayMesh
	if not _web:
		model.set_meta(&"ghost_materials", GhostMaterials.build(model))
		return model
	var ghosts: Array[ShaderMaterial] = []
	for i in model.get_surface_count():
		var source := model.surface_get_material(i) as BaseMaterial3D
		var material := ShaderMaterial.new()
		var textured := source != null and source.albedo_texture != null
		material.shader = load(WEB + ("skin.gdshader" if textured else "solid.gdshader"))
		if textured:
			material.set_shader_parameter("skin", source.albedo_texture)
		if source:
			material.set_shader_parameter("gloss", 1.0 - source.roughness)
			material.set_shader_parameter("albedo", source.albedo_color)
		model.surface_set_material(i, material)
		if not path.ends_with("_lowpoly.tres"):
			var ghost := material.duplicate() as ShaderMaterial
			ghost.shader = load(WEB + ("skin_ghost.gdshader" if textured else "ghost.gdshader"))
			if textured:
				ghost.set_shader_parameter("skin", source.albedo_texture)
			ghost.render_priority = PlayField.WEB_OUTLINE_PRIORITY + 1 + i
			ghosts.append(ghost)
	if not ghosts.is_empty():
		model.set_meta(&"ghost_materials", ghosts)
	return model

func _export_file(path: String, _type: String, features: PackedStringArray):
	if path == ANDROID_TEST_PROBE and not _android_web_tests:
		skip()
		return
	# Only the finished icon and splash PNGs belong in the game.
	if path.begins_with("res://fruit/high_poly/") or path in [
			"res://fruit/icons/make_icons.gd", "res://game/splash/make_splash.gd"]:
		skip()
		return
	if features.has("web"):
		if path in DESKTOP_SHADERS:
			skip()
	elif path.begins_with(WEB):
		skip()

## R = plain side, G = side with a diagonal (mirrored for the other side),
## B = square floor. UV space keeps the grid aligned when the cart tapers.
func _bake_mask(field: PlayField) -> Image:
	const SIZE := 256
	var width := field.half_width + field.bottom_half_width
	var height := Vector2(field.height, field.half_width - field.bottom_half_width).length()
	var base := field.bottom_half_width * 2.0
	var across := width * height / Vector2(width, height).length()
	var mask := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		var v := (y + 0.5) / SIZE
		var row := _shadow(v, PlayField.GRID_ROWS, height)
		var floor_row := _shadow(v, PlayField.GRID_COLUMNS, base)
		for x in SIZE:
			var u := (x + 0.5) / SIZE
			var side := maxf(row, _shadow(u, PlayField.GRID_COLUMNS, width))
			var diagonal := _stripe(absf(u - v) * across, PlayField.TUBE)
			var floor_mask := maxf(floor_row, _shadow(u, PlayField.GRID_COLUMNS, base))
			var shadows := Vector3(side, maxf(side, diagonal), floor_mask)
			var tint := Vector3.ONE - shadows * PlayField.WIRE_SHADOW_STRENGTH
			mask.set_pixel(x, y, Color(tint.x, tint.y, tint.z))
	return mask

func _shadow(uv: float, lines: int, size: float) -> float:
	var cell := uv * (lines + 1)
	var distance := absf(cell - roundf(cell)) * size / (lines + 1)
	var width := PlayField.TUBE if roundi(cell) in [0, lines + 1] else PlayField.WIRE
	return _stripe(distance, width)

func _stripe(distance: float, width: float) -> float:
	return 1.0 - smoothstep(width * 0.625, width * 2.5, distance)
